// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Varias respuestas a la vez con un GGUF real. Mismas variables que
// `llama_e2e_test.dart`; sin ellas se omite.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

const _codigo = '''
export function resumen(lista) {
  let total = 0;
  for (const x of lista) {
    total += x.precio * x.cantidad;
  }
  return { total, media: total / lista.length };
}

export function agrupa(lista, clave) {
  const grupos = {};
  for (const x of lista) {
    const k = x[clave];
    if (!grupos[k]) grupos[k] = [];
    grupos[k].push(x);
  }
  return grupos;
}
''';

const _prompt = '<|im_start|>system\nEres un programador. Responde solo con código.<|im_end|>\n'
    '<|im_start|>user\nReescribe este archivo entero para que `resumen` devuelva media 0 '
    'si la lista está vacía:\n```js\n$_codigo```<|im_end|>\n<|im_start|>assistant\n';

const _fin = ['<|im_end|>'];

void main() {
  final ruta = Platform.environment['VIERORDT_TEST_MODEL'];
  final skip = ruta == null || Platform.environment['VIERORDT_LLM_LIB'] == null
      ? 'define VIERORDT_LLM_LIB y VIERORDT_TEST_MODEL'
      : null;
  late LlamaModel m;

  setUpAll(() async {
    if (skip == null) m = await LlamaModel.load(ruta!, nCtx: 8192);
  });
  tearDownAll(() async {
    if (skip == null) await m.dispose();
  });

  LlamaSampling voraz([int n = 320]) =>
      LlamaSampling(temperature: 0, nPredict: n, repeatPenalty: 1);
  LlamaSampling libre(int i, [int n = 320]) => LlamaSampling(
      temperature: .5 + i * .15, nPredict: n, repeatPenalty: 1, seed: 100 + i);

  test('el primero, voraz, dice lo mismo que solo; los demás, otra cosa', () async {
    final uno = Stopwatch()..start();
    final solo = await m.generate(_prompt, sampling: voraz(), stops: _fin).join();
    uno.stop();
    final uTok = m.lastGeneratedTokens;
    final varios = Stopwatch()..start();
    final r = await m.generateMany(
        _prompt, [voraz(), for (var i = 0; i < 3; i++) libre(i)], stops: _fin);
    varios.stop();
    // ignore: avoid_print
    print('uno: $uTok tokens en ${uno.elapsedMilliseconds} ms · '
        '${r.length}: ${m.lastGeneratedTokens} tokens en ${varios.elapsedMilliseconds} ms · '
        'copiados ${m.lastAcceptedTokens}/${m.lastDraftedTokens} · distintos ${r.map((c) => c.texto).toSet().length}');
    expect(r, hasLength(4));
    expect(r.first.texto, solo);
    expect(r.every((c) => c.texto.contains('resumen') && !c.texto.contains('<|im_end|>')), isTrue);
    await m.generateMany(_prompt, [libre(4, 8), libre(5, 8)], stops: _fin);
    expect(m.lastReusedTokens, greaterThan(100),
        reason: 'los candidatos no ensucian el prompt ya leído');
  }, skip: skip, timeout: const Timeout(Duration(minutes: 5)));

  test('después, una petición normal da lo de siempre', () async {
    final antes = await m.generate(_prompt, sampling: voraz(60), stops: _fin).join();
    await m.generateMany(_prompt, [libre(0, 60), libre(1, 60)], stops: _fin);
    expect(await m.generate(_prompt, sampling: voraz(60), stops: _fin).join(), antes);
  }, skip: skip, timeout: const Timeout(Duration(minutes: 5)));

  test('todos cumplen la gramática', () async {
    final r = await m.generateMany(_prompt, [
      for (var i = 0; i < 3; i++)
        LlamaSampling(temperature: 1, seed: i, nPredict: 24, gramatica: 'root ::= "[" [0-9]+ "]"')
    ]);
    for (final c in r.where((c) => !c.cortada)) {
      expect(c.texto, matches(RegExp(r'^\[\d+\]$')));
    }
  }, skip: skip);

  test('sin sitio para todos se hacen menos, y el tope corta', () async {
    final vistos = <int>{};
    var trozos = 0;
    await m.generateMany(_prompt, [for (var i = 0; i < 4; i++) libre(i, 3500)], alTrozo: (i, _) {
      vistos.add(i);
      if (++trozos == 30) m.stop();
    });
    expect(vistos, {0, 1}, reason: 'en 8192 tokens caben dos respuestas de 3500');
    final c = await m.generateMany(_prompt, [voraz(5), libre(1, 5)], stops: _fin);
    expect(c.every((x) => x.cortada), isTrue);
    expect(m.lastTruncated, isTrue);
  }, skip: skip, timeout: const Timeout(Duration(minutes: 5)));

  test('parar corta a todos y el modelo sigue sirviendo', () async {
    final f = m.generateMany(_prompt, [for (var i = 0; i < 3; i++) libre(i)]);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    m.stop();
    await f;
    expect(m.isGenerating, isFalse);
    expect(await m.generate(_prompt, sampling: voraz(8)).join(), isNotEmpty);
  }, skip: skip);
}
