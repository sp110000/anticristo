// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Benchmark por sustrato del motor nativo (`vierordt_llm`, el que usan
// Android, Linux y Windows). Fase 0: «medir antes de afirmar».
//
//   VIERORDT_LLM_LIB=…/libvierordt_llm.so dart run tool/benchmark/bench.dart \
//     --model …/modelo.gguf [--model …] [--runs 3] [--n-predict 128] \
//     [--tokenize …/llama-tokenize] [--device "texto"] [--out res.json]
//
// Registra por (modelo, cuantización, backend, dispositivo):
//   - prefill: ms hasta el primer token (incluye el muestreo de ese token) y,
//     si se pasa --tokenize (llama-tokenize del MISMO commit de llama.cpp),
//     tok/s del prompt. La ABI de vierordt_llm no expone el nº de tokens del
//     prompt; no se estima;
//   - decode: tokens/s sin el prefill, con el nº de tokens que devuelve
//     vllm_generate;
//   - RAM: VmHWM (pico de RSS del proceso, Linux; incluye la VM de Dart);
//   - versión de llama.cpp (vllm_llama_build) y muestreo usado (el de la app,
//     `appSampling`);
//   - concordancia: texto voraz (T = 0) de cada prompt, para comparar entre
//     backends (`comparar.dart`).
// La caché KV se reutiliza entre peticiones: cada medida lleva un prefijo
// distinto tras el inicio común del prompt, y el prefill tok/s se calcula sobre
// los tokens realmente evaluados (prompt − `reused`).
import 'dart:convert';
import 'dart:io';

import 'package:vierordt/services/engine/sampling_defaults.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

/// Prompts fijos (formato ChatML: los modelos de prueba son Qwen/SmolLM2).
const prompts = [
  'Explica en cinco frases qué es el ciclo del agua.',
  'Escribe una lista de diez frutas y su color.',
  'Resume en un párrafo para qué sirve una cafetera de goteo.',
];

String chatml(String q, {String prefijo = ''}) =>
    '<|im_start|>system\n${prefijo}Responde en español.<|im_end|>\n'
    '<|im_start|>user\n$q<|im_end|>\n<|im_start|>assistant\n';

const stops = ['<|im_end|>', '<|im_start|>', '<|endoftext|>'];

int? vmHwmKb() {
  if (!Platform.isLinux) return null;
  final l = File('/proc/self/status')
      .readAsLinesSync()
      .firstWhere((l) => l.startsWith('VmHWM:'), orElse: () => '');
  return int.tryParse(RegExp(r'\d+').stringMatch(l) ?? '');
}

Future<int?> contarTokens(String? tokenize, String modelo, String p) async {
  if (tokenize == null) return null;
  final r = await Process.run(tokenize,
      ['-m', modelo, '-p', p, '--ids', '--log-disable', '--no-escape']);
  if (r.exitCode != 0) return null;
  final m = RegExp(r'\[([\d,\s]*)\]').firstMatch(r.stdout as String);
  if (m == null) return null;
  return m.group(1)!.split(',').where((s) => s.trim().isNotEmpty).length;
}

Future<void> main(List<String> args) async {
  final modelos = <String>[];
  var runs = 3, nPredict = 128;
  // --sin-penalizacion: la salida voraz sin penalización por repetición (1,0),
  // para aislar diferencias numéricas de diferencias de muestreador.
  var penVoraz = appSampling.repeatPenalty;
  String? tokenize, out, device;
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--model':
        modelos.add(args[++i]);
      case '--runs':
        runs = int.parse(args[++i]);
      case '--n-predict':
        nPredict = int.parse(args[++i]);
      case '--tokenize':
        tokenize = args[++i];
      case '--out':
        out = args[++i];
      case '--device':
        device = args[++i];
      case '--sin-penalizacion':
        penVoraz = 1.0;
    }
  }
  if (modelos.isEmpty) {
    stderr.writeln('Uso: dart run tool/benchmark/bench.dart --model x.gguf …');
    exit(64);
  }

  final resultados = <Map<String, dynamic>>[];
  for (final modelo in modelos) {
    final rssAntes = vmHwmKb();
    final t0 = DateTime.now();
    final m = await LlamaModel.load(modelo, nCtx: 4096, nThreads: 0);
    final cargaMs = DateTime.now().difference(t0).inMilliseconds;
    final medidas = <Map<String, dynamic>>[];
    final voraz = <String>[];

    for (var r = 0; r < runs; r++) {
      for (var i = 0; i < prompts.length; i++) {
        final p = chatml(prompts[i], prefijo: '[medida $r.$i] ');
        final s = LlamaSampling(
          nPredict: nPredict,
          temperature: appSampling.temperature,
          topK: appSampling.topK,
          topP: appSampling.topP,
          minP: appSampling.minP,
          repeatPenalty: appSampling.repeatPenalty,
          repeatLastN: appSampling.repeatLastN,
          seed: appSampling.seed,
        );
        final sw = Stopwatch()..start();
        int? primero;
        await for (final _ in m.generate(p, sampling: s, stops: stops)) {
          primero ??= sw.elapsedMicroseconds;
        }
        final total = sw.elapsedMicroseconds;
        final n = m.lastGeneratedTokens;
        final nPrompt = await contarTokens(tokenize, modelo, p);
        final prefillMs = (primero ?? total) / 1000;
        // Solo se evalúa lo que no estaba en la caché KV.
        final evaluados = nPrompt == null ? null : nPrompt - m.lastReusedTokens;
        medidas.add({
          'prompt': i,
          'promptTokens': nPrompt,
          'reused': m.lastReusedTokens,
          'evaluados': evaluados,
          'prefillMs': prefillMs,
          'prefillTokS':
              evaluados == null ? null : evaluados / (prefillMs / 1000),
          'decodeTokens': n,
          'decodeTokS': n > 1 && primero != null
              ? (n - 1) / ((total - primero) / 1e6)
              : null,
        });
      }
    }
    await m.dispose();

    // Concordancia: voraz (T = 0), con el modelo RECIÉN cargado para cada
    // prompt: sin caché KV de peticiones anteriores (reutilizarla cambia cómo
    // se agrupa el prefill y, con ello, el redondeo).
    for (final q in prompts) {
      final f = await LlamaModel.load(modelo, nCtx: 4096, nThreads: 0);
      final b = StringBuffer();
      await for (final t in f.generate(chatml(q),
          sampling: LlamaSampling(
              nPredict: 64,
              temperature: 0,
              repeatPenalty: penVoraz,
              repeatLastN: appSampling.repeatLastN),
          stops: stops)) {
        b.write(t);
      }
      voraz.add(b.toString());
      await f.dispose();
    }

    double? mediana(String k) {
      final v = medidas.map((x) => x[k]).whereType<num>().toList()..sort();
      return v.isEmpty ? null : v[v.length ~/ 2].toDouble();
    }

    final r = {
      'modelo': modelo.split(Platform.pathSeparator).last,
      'backend': 'vierordt_llm CPU',
      'libreria': Platform.environment['VIERORDT_LLM_LIB'],
      'dispositivo': device ?? Platform.operatingSystemVersion,
      'nucleos': Platform.numberOfProcessors,
      'llamaCpp': llamaCppBuild(),
      'gpu': llamaGpuInfo(),
      'muestreo': {
        'temperature': appSampling.temperature,
        'topK': appSampling.topK,
        'topP': appSampling.topP,
        'minP': appSampling.minP,
        'repeatPenalty': appSampling.repeatPenalty,
        'repeatLastN': appSampling.repeatLastN,
        'seed': appSampling.seed,
        'nPredictBench': nPredict,
        'repeatPenaltyVoraz': penVoraz,
      },
      'cargaMs': cargaMs,
      'rssAntesKb': rssAntes,
      'rssPicoKb': vmHwmKb(),
      'prefillMsMediana': mediana('prefillMs'),
      'prefillTokSMediana': mediana('prefillTokS'),
      'decodeTokSMediana': mediana('decodeTokS'),
      'medidas': medidas,
      'voraz': voraz,
    };
    resultados.add(r);
    stdout.writeln('${r['modelo']}: prefill ${r['prefillMsMediana']} ms '
        '(${r['prefillTokSMediana']} tok/s), decode ${r['decodeTokSMediana']} '
        'tok/s, RSS pico ${r['rssPicoKb']} kB, llama.cpp ${r['llamaCpp']}');
  }
  final json = const JsonEncoder.withIndent(' ').convert(resultados);
  if (out != null) {
    File(out).writeAsStringSync(json);
  } else {
    stdout.writeln(json);
  }
}
