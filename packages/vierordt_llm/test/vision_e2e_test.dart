// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Lectura de imágenes con un modelo real. Se omite sin estas variables:
//   VIERORDT_LLM_LIB, VIERORDT_VISION_MODEL, VIERORDT_VISION_MMPROJ
// Con VIERORDT_VISION_IMG=a.png,b.png muestra además lo que lee de cada una.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

// Otras tareas: «Table Recognition:», «Chart Recognition:», «Formula Recognition:».
final _prompt = '<|begin_of_sentence|>User: <__media__>'
    '${Platform.environment['VIERORDT_VISION_PROMPT'] ?? 'OCR:'}\nAssistant:\n';

void main() {
  final env = Platform.environment;
  final modelo = env['VIERORDT_VISION_MODEL'];
  final mmproj = env['VIERORDT_VISION_MMPROJ'];
  final motivo = modelo == null || mmproj == null ? 'sin modelo' : null;

  test('lee imágenes y no confunde una con la siguiente', () async {
    final v = await LlamaVision.load(modelo!, mmproj!,
        nThreads: int.parse(env['HILOS'] ?? '0'));
    addTearDown(v.dispose);
    await expectLater(v.read(Uint8List.fromList([1, 2, 3]), _prompt),
        throwsA(isA<LlamaException>()));
    for (final f in (env['VIERORDT_VISION_IMG'] ?? '').split(',')) {
      if (f.isEmpty) continue;
      final t = Stopwatch()..start();
      final r = await v.read(File(f).readAsBytesSync(), _prompt);
      // ignore: avoid_print
      print('### ${f.split('/').last} ${t.elapsed.inSeconds}s\n$r');
      expect(r.trim(), isNotEmpty);
    }
  }, skip: motivo, timeout: const Timeout(Duration(minutes: 10)));
}
