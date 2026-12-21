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

  @override
  Future<double?> loadContext(String path,
      {required int nCtx,
      required int nThreads,
      required bool useMlock}) async {
    try {
      // nThreads=0: la librería elige (mitad de núcleos: en móvil big.LITTLE
      // evita los núcleos lentos). En escritorio hay más RAM: el doble de
      // contexto. En móvil se respeta el tope de ModelManager (memoria del KV).
      final desktop =
          Platform.isLinux || Platform.isWindows || Platform.isMacOS;
      final ctx = desktop ? nCtx * 2 : nCtx;
      final gpu = GpuSettings.instance;
      LlamaModel model;
      if (gpu.useForThisRun) {
        await gpu.beginLoad();
        try {
          model = await LlamaModel.load(path,
              nCtx: ctx, nThreads: 0, nGpuLayers: -1);
          _log.info('[MODEL] GPU: ${gpu.devices}');
        } on LlamaException catch (e) {
          // Sin cierre pero con error (memoria de vídeo, driver): a CPU.
          _log.warning('[MODEL] falló con GPU ($e); se reintenta en CPU');
          model = await LlamaModel.load(path, nCtx: ctx, nThreads: 0);
        }
        await gpu.markLoaded();
      } else {
        model = await LlamaModel.load(path, nCtx: ctx, nThreads: 0);
      }
      final id = _nextId++;
      _models[id] = model;
      _templates[path] = model.chatTemplate;
      _log.info('[MODEL] llama.cpp ${llamaCppBuild()} nCtx=${model.nCtx}');
      return id;
    } on LlamaException catch (e) {
      _log.severe('No se pudo cargar $path: $e');
      return null;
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
      repeatPenalty: _sampling.repeatPenalty,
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
