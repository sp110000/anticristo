// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/engine/llama_cpp_engine.dart
//
// Motor llama.cpp **actual** (Android, Linux, Windows) a través del paquete
// `vierordt_llm` (interfaz C estable + FFI + isolate de trabajo). Sustituye a
// `fllama` 0.0.1 (llama.cpp antiguo, sin `gemma3`), que queda solo para iOS.
import 'dart:io';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

import '../chat_template.dart';
import '../generation_coordinator.dart';
import '../gpu/gpu_settings.dart';
import '../token_bus.dart';
import 'sampling_defaults.dart';

class LlamaCppEngine implements InferenceEngine {
  static final Logger _log = Logger('LlamaCppEngine');

  /// Mismos valores que el motor móvil, para un comportamiento homogéneo.
  /// Definidos en `sampling_defaults.dart` (los usa también el benchmark).
  static const _sampling = appSampling;

  final Map<double, LlamaModel> _models = {};
  final Map<String, String?> _templates = {};
  final TokenBusStats _stats = TokenBusStats();
  double _nextId = 1;

  /// Hilos en automático. En escritorio Linux, los núcleos físicos: medido con
  /// Qwen2.5-Coder 3B en 4 núcleos, 4 hilos frente a 2 dan 1,7 veces más
  /// velocidad de lectura del prompt y 1,4 de generación. En el resto, 0: decide la librería
  /// (la mitad, que en un móvil evita los núcleos lentos).
  static int hilosRecomendados() {
    if (!Platform.isLinux) return 0;
    try {
      final fisicos = <String>{};
      String? zocalo;
      for (final l in File('/proc/cpuinfo').readAsLinesSync()) {
        if (l.startsWith('physical id')) zocalo = l.split(':').last.trim();
        if (l.startsWith('core id')) fisicos.add('$zocalo/${l.split(':').last.trim()}');
      }
      return fisicos.length.clamp(0, 16);
    } on FileSystemException {
      return 0;
    }
  }

  @override
  Future<double?> loadContext(String path,
      {required int nCtx,
      required int nThreads,
      required bool useMlock}) async {
    try {
      // 0 = automático: ver `hilosRecomendados`.
      final hilos = nThreads > 0 ? nThreads : hilosRecomendados();
      final ctx = nCtx;
      final gpu = GpuSettings.instance;
      LlamaModel model;
      if (gpu.useForThisRun) {
        await gpu.beginLoad();
        try {
          model = await LlamaModel.load(path,
              nCtx: ctx, nThreads: hilos, nGpuLayers: -1);
          _log.info('[MODEL] GPU: ${gpu.devices}');
        } on LlamaException catch (e) {
          // Sin cierre pero con error (memoria de vídeo, driver): a CPU.
          _log.warning('[MODEL] falló con GPU ($e); se reintenta en CPU');
          model = await LlamaModel.load(path, nCtx: ctx, nThreads: hilos);
        }
        await gpu.markLoaded();
      } else {
        model = await LlamaModel.load(path, nCtx: ctx, nThreads: hilos);
      }
      final id = _nextId++;
      _models[id] = model;
      _templates[path] = model.chatTemplate;
      _log.info('[MODEL] llama.cpp ${llamaCppBuild()} nCtx=${model.nCtx}');
      return id;
    } on LlamaException catch (e) {
      _log.severe('No se pudo cargar $path: $e');
      rethrow;
    }
  }

  @override
  Future<double?> loadContextFromBytes(Uint8List bytes,
          {required int nCtx, required int nThreads}) async =>
      throw UnsupportedError('llama.cpp carga modelos desde disco (ruta).');

  @override
  Future<String?> readChatTemplate(String path) async => _templates[path];

  @override
  Future<void> releaseContext(double contextId) async {
    await _models.remove(contextId)?.dispose();
  }

  @override
  Future<String?> complete(double contextId, String prompt,
      {void Function(String token)? onToken,
      GenerationOptions? options}) async {
    final model = _models[contextId];
    if (model == null) throw StateError('Contexto $contextId no cargado.');
    if (model.isGenerating) throw Exception('Context is busy');
    final sampling = samplingFor(options);
    final buf = StringBuffer();
    await for (final piece in model.generate(prompt,
        sampling: sampling, stops: [...allStopSequences, ...?options?.stop])) {
      _stats
        ..events += 1
        ..tokensDelivered += 1;
      buf.write(piece);
      onToken?.call(piece);
    }
    _log.info('[GEN] llama.cpp: ${model.lastReusedTokens} tokens del prompt '
        'reutilizados de la caché KV');
    final usage = options?.usage;
    if (usage != null) {
      usage
        ..completionTokens = model.lastGeneratedTokens
        ..truncated = model.lastGeneratedTokens >= sampling.nPredict;
    }
    return buf.toString();
  }

  /// Muestreo efectivo: los valores por defecto de Anticristo ([_sampling])
  /// con lo que pida [options] encima. Público para tests y diagnóstico.
  static LlamaSampling samplingFor(GenerationOptions? options) {
    if (options == null) return _sampling;
    return LlamaSampling(
      nPredict: options.maxTokens ?? _sampling.nPredict,
      temperature: options.temperature ?? _sampling.temperature,
      topK: _sampling.topK,
      topP: options.topP ?? _sampling.topP,
      minP: _sampling.minP,
      repeatPenalty: options.repeatPenalty ?? _sampling.repeatPenalty,
      repeatLastN: _sampling.repeatLastN,
      seed: options.seed ?? _sampling.seed,
    );
  }

  /// Valores por defecto de muestreo (para el benchmark y la documentación).
  static LlamaSampling get defaultSampling => _sampling;

  @override
  Future<void> stop(double contextId) async => _models[contextId]?.stop();

  @override
  TokenBusStats get tokenBusStats => _stats;
}
