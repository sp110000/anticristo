// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Prueba de extremo a extremo con un GGUF real. Requiere:
//   VIERORDT_LLM_LIB=/ruta/libvierordt_llm.so
//   VIERORDT_TEST_MODEL=/ruta/modelo.gguf   (p. ej. Qwen2.5 0.5B Instruct)
// Sin esas variables se omite.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

void main() {
  final model = Platform.environment['VIERORDT_TEST_MODEL'];
  final lib = Platform.environment['VIERORDT_LLM_LIB'];
  final skip = (model == null || lib == null)
      ? 'define VIERORDT_LLM_LIB y VIERORDT_TEST_MODEL'
      : null;

  const prompt = '<|im_start|>system\nEres un asistente conciso.<|im_end|>\n'
      '<|im_start|>user\n¿Cuál es la capital de Francia? Responde con una '
      'palabra.<|im_end|>\n<|im_start|>assistant\n';

  late LlamaModel m;

  setUpAll(() async {
    if (skip != null) return;
    m = await LlamaModel.load(model!, nCtx: 2048);
  });
  tearDownAll(() async {
    if (skip == null) await m.dispose();
  });

  test('versión de llama.cpp y plantilla del GGUF', () {
    expect(llamaCppBuild(), isNotEmpty);
    expect(m.chatTemplate, contains('<|im_start|>'));
    expect(m.nCtx, 2048);
  }, skip: skip);

  test('genera texto coherente en streaming', () async {
    final sw = Stopwatch()..start();
    final pieces = await m.generate(prompt,
        sampling: const LlamaSampling(temperature: 0, nPredict: 16),
        stops: const ['<|im_end|>']).toList();
    final text = pieces.join();
    // ignore: avoid_print
    print(
        'respuesta="$text" fragmentos=${pieces.length} ${sw.elapsedMilliseconds}ms');
    expect(pieces.length, greaterThan(0));
    expect(text.toLowerCase(), contains('par'));
    expect(text, isNot(contains('<|im_end|>')));
  }, skip: skip);

  test('cancelar la suscripción detiene la generación', () async {
    final got = <String>[];
    final sub = m
        .generate(
            prompt.replaceFirst(
                'Responde con una palabra.', 'Escribe un poema largo.'),
            sampling: const LlamaSampling(nPredict: 400))
        .listen(got.add);
    await Future.delayed(const Duration(milliseconds: 600));
    await sub.cancel();
    final n = got.length;
    await Future.delayed(const Duration(milliseconds: 600));
    while (m.isGenerating) {
      await Future.delayed(const Duration(milliseconds: 50));
    }
    expect(got.length - n, lessThanOrEqualTo(2));
    // El modelo vuelve a estar disponible.
    final again = await m
        .generate(prompt,
            sampling: const LlamaSampling(temperature: 0, nPredict: 8))
        .join();
    expect(again, isNotEmpty);
  }, skip: skip);

  test('cortar el bucle deja el modelo libre para la petición siguiente', () async {
    await for (final _ in m.generate(prompt,
        sampling: const LlamaSampling(nPredict: 400))) {
      break;
    }
    expect(m.isGenerating, isFalse);
    expect(
        await m.generate(prompt,
            sampling: const LlamaSampling(temperature: 0, nPredict: 8)).join(),
        isNotEmpty);
  }, skip: skip);

  test('reutiliza la caché KV del prefijo entre turnos', () async {
    const sys = '<|im_start|>system\nEres un asistente conciso.<|im_end|>\n';
    const t1 = '$sys<|im_start|>user\nMe llamo Ana.<|im_end|>\n'
        '<|im_start|>assistant\n';
    final r1 = await m.generate(t1,
        sampling: const LlamaSampling(temperature: 0, nPredict: 12),
        stops: const ['<|im_end|>']).join();
    final t2 = '$t1$r1<|im_end|>\n<|im_start|>user\n¿Cómo me llamo?'
        '<|im_end|>\n<|im_start|>assistant\n';
    final sw = Stopwatch()..start();
    final r2 = await m.generate(t2,
        sampling: const LlamaSampling(temperature: 0, nPredict: 8),
        stops: const ['<|im_end|>']).join();
    // ignore: avoid_print
    print(
        'turno2="$r2" reutilizados=${m.lastReusedTokens} ${sw.elapsedMilliseconds}ms');
    expect(m.lastReusedTokens, greaterThan(15)); // sistema + turno 1
    expect(r2.toLowerCase(), contains('ana'));

    // Un prompt totalmente distinto no reutiliza nada útil y sigue funcionando.
    final r3 = await m
        .generate(prompt,
            sampling: const LlamaSampling(temperature: 0, nPredict: 8))
        .join();
    expect(r3.toLowerCase(), contains('par'));
  }, skip: skip);
}
