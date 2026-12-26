// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// GPU con modelo real. Requiere VIERORDT_LLM_LIB (compilada con
// -DVLLM_VULKAN=ON), VIERORDT_TEST_MODEL y VIERORDT_TEST_GPU=1. Sin GPU real
// sirve lavapipe/llvmpipe de Mesa (Vulkan por software): prueba la ruta
// completa (carga del módulo, reparto de capas, generación), no la velocidad.
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

void main() {
  final model = Platform.environment['VIERORDT_TEST_MODEL'];
  final on = Platform.environment['VIERORDT_TEST_GPU'] == '1';
  final off = Platform.environment['VIERORDT_TEST_GPU'] == '0';
  final debil = Platform.environment['VIERORDT_TEST_GPU'] == 'debil';

  // Mismo prompt y muestreo voraz: GPU y CPU deben coincidir (salvo diferencias
  // numéricas mínimas, que en 12 tokens no cambian el texto).
  Future<String> capital(int capas) async {
    final m = await LlamaModel.load(model!, nCtx: 1024, nGpuLayers: capas);
    final out = await m
        .generate(
            '<|im_start|>system\nYou are a helpful assistant.<|im_end|>\n'
            '<|im_start|>user\nWhat is the capital of France? Answer in one word.'
            '<|im_end|>\n<|im_start|>assistant\n',
            sampling: const LlamaSampling(nPredict: 12, temperature: 0),
            stops: const ['<|im_end|>'])
        .join();
    await m.dispose();
    return out;
  }

  // Con la GPU NO permitida, el módulo Vulkan ni se abre (un driver defectuoso
  // no puede afectar al modo CPU) y el modelo carga y genera en CPU.
  test('sin permiso: no carga Vulkan y funciona en CPU', () async {
    llamaConfigure(allowGpu: false);
    expect(llamaGpuInfo(), isEmpty);
    expect(llamaCppBuild(), isNot(contains('vulkan')));
    final m = await LlamaModel.load(model!, nCtx: 512, nGpuLayers: -1);
    expect(await m.generate('Hola', sampling: const LlamaSampling(nPredict: 2)).join(),
        isNotEmpty);
    await m.dispose();
  }, skip: (model == null || !off) ? 'sin VIERORDT_TEST_GPU=0' : false);

  test('GPU: detecta el dispositivo y genera con todas las capas en GPU',
      () async {
    llamaConfigure(allowGpu: true);
    final gpus = llamaGpuInfo();
    // ignore: avoid_print
    print('gpus="$gpus" build=${llamaCppBuild()}');
    expect(gpus, isNotEmpty);
    final gpu = await capital(-1);
    final cpu = await capital(0);
    // ignore: avoid_print
    print('gpu="$gpu" cpu="$cpu"');
    expect(gpu, cpu);
    expect(gpu.toLowerCase(), contains('paris'));
  },
      skip: (model == null || !on) ? 'sin VIERORDT_TEST_GPU=1' : false,
      timeout: const Timeout(Duration(minutes: 5)));

  // La GPU virtual de los Mac de GitHub no multiplica matrices: llama.cpp deja en
  // ella la caché y en la CPU todos los pesos.
  test('GPU que no puede con el modelo: avisa, y forzada da lo mismo que la CPU', () async {
    llamaConfigure(allowGpu: true);
    expect(llamaGpuInfo(), isNotEmpty);
    await expectLater(LlamaModel.load(model!, nCtx: 1024, nGpuLayers: -1),
        throwsA(isA<LlamaException>().having((e) => '$e', 'motivo', contains('no puede'))));
    final gpu = await capital(99);
    expect(gpu, await capital(0));
    expect(gpu.toLowerCase(), contains('paris'));
  },
      skip: (model == null || !debil) ? 'sin VIERORDT_TEST_GPU=debil' : false,
      timeout: const Timeout(Duration(minutes: 5)));

  // VIERORDT_GPU_RESERVA_MB simula una GPU pequeña. Dart no puede cambiar su
  // propio entorno, pero la función de C sí, y el motor la lee en cada carga.
  test('GPU pequeña: reparte el modelo, y si no cabe nada avisa', () async {
    final setenv = DynamicLibrary.process().lookupFunction<
        Int32 Function(Pointer<Utf8>, Pointer<Utf8>, Int32),
        int Function(Pointer<Utf8>, Pointer<Utf8>, int)>('setenv');
    llamaConfigure(allowGpu: true);
    expect(llamaGpuInfo(), isNotEmpty);
    Future<LlamaModel?> con(int reserva) async {
      final k = 'VIERORDT_GPU_RESERVA_MB'.toNativeUtf8(), v = '$reserva'.toNativeUtf8();
      setenv(k, v, 1);
      calloc
        ..free(k)
        ..free(v);
      try {
        return await LlamaModel.load(model!, nCtx: 1024, nGpuLayers: -1);
      } on LlamaException catch (e) {
        expect('$e', anyOf(contains('no cabe'), contains('no puede')));
        return null;
      }
    }
    int mb(LlamaModel m, String sitio) => [
          for (final t in m.memoria.split(';'))
            if (t.startsWith(sitio)) int.parse(t.split('=').last)
        ].fold(0, (a, b) => a + b);

    final entero = (await con(256))!;
    final todo = mb(entero, 'GPU');
    // ignore: avoid_print
    print('entero: ${entero.memoria}');
    await entero.dispose();
    expect(todo, greaterThan(100));
    var cabe = 256, falta = 1 << 20;
    expect(await con(falta), isNull);
    LlamaModel? parcial;
    while (parcial == null && falta - cabe > 8) {
      final r = (cabe + falta) ~/ 2;
      final m = await con(r);
      if (m == null) {
        falta = r;
      } else if (mb(m, 'GPU') >= todo) {
        cabe = r;
        await m.dispose();
      } else {
        parcial = m;
      }
    }
    // ignore: avoid_print
    print('entero=$todo MB en GPU; parcial=${parcial?.memoria}');
    expect(mb(parcial!, 'GPU'), inExclusiveRange(20, todo));
    final r = await parcial.generate('The capital of France is',
        sampling: const LlamaSampling(nPredict: 6, temperature: 0)).join();
    // ignore: avoid_print
    print('respuesta=$r');
    expect(r, contains('Paris'));
    await parcial.dispose();
  },
      skip: (model == null || !on) ? 'sin VIERORDT_TEST_GPU=1' : false,
      timeout: const Timeout(Duration(minutes: 5)));
}
