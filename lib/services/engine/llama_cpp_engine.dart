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
import 'hilos.dart';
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
          gpu.memoria = model.memoria;
          _log.info('[MODEL] GPU: ${gpu.devices} · ${model.memoria}');
        } on LlamaException catch (e) {
          // No cabe nada útil, la GPU no puede con él o falla el driver sin
          // cerrar la app: a CPU.
          _log.warning('[MODEL] falló con GPU ($e); se reintenta en CPU');
          model = await LlamaModel.load(path, nCtx: ctx, nThreads: hilos);
          gpu.memoria = model.memoria;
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
    final paradas = [...allStopSequences, ...?options?.stop];
    final varias = options?.varias;
    if (varias != null && _variasALaVez) {
      try {
        final r = await model.generateMany(prompt, [
          for (final (i, t) in varias.temperaturas.indexed)
            samplingFor(options, temperatura: t, semilla: i)
        ], stops: paradas, alTrozo: (i, t) => onToken?.call(i == 0 ? t : ''));
        varias.respuestas = [for (final c in r) (texto: c.texto, cortada: c.cortada)];
        _contar(model, options);
        return r.firstOrNull?.texto ?? '';
      } on LlamaException catch (e) {
        _log.warning('[GEN] sin varias respuestas a la vez ($e): se genera una');
      }
    }
    final nativa = options?.nativa;
    final buf = StringBuffer();
    await for (final piece in model.generate(prompt,
        sampling: sampling,
        stops: paradas,
        chat: nativa == null ? null : LlamaChat(nativa.peticion, stops: options!.stop))) {
      _stats
        ..events += 1
        ..tokensDelivered += 1;
      buf.write(piece);
      onToken?.call(piece);
    }
    _log.info('[GEN] llama.cpp: ${model.lastReusedTokens} tokens del prompt '
        'reutilizados de la caché KV');
    nativa?.anotar(model.lastChat);
    if (nativa != null && model.lastChat == null) {
      _log.info('[GEN] sin formato propio de herramientas: ${model.lastChatError}');
    }
    _contar(model, options);
    return buf.toString();
  }

  /// Compiten a costa de memoria. En un móvil está sin probar: ahí, de una en una.
  static final _variasALaVez = !Platform.isAndroid;

  static void _contar(LlamaModel model, GenerationOptions? options) {
    final usage = options?.usage;
    if (usage != null) {
      usage
        ..completionTokens = model.lastGeneratedTokens
        ..promptTokens = model.lastPromptTokens
        ..truncated = model.lastTruncated;
    }
  }

  /// Muestreo efectivo: los valores por defecto de Intelligence ([_sampling])
  /// con lo que pida [options] encima. Público para tests y diagnóstico.
  static LlamaSampling samplingFor(GenerationOptions? options,
      {double? temperatura, int semilla = 0}) {
    if (options == null) return _sampling;
    return LlamaSampling(
      nPredict: options.maxTokens ?? _sampling.nPredict,
      temperature: temperatura ?? options.temperature ?? _sampling.temperature,
      topK: _sampling.topK,
      topP: options.topP ?? _sampling.topP,
      minP: _sampling.minP,
      repeatPenalty: options.repeatPenalty ?? _sampling.repeatPenalty,
      repeatLastN: _sampling.repeatLastN,
      seed: (options.seed ?? _sampling.seed) + semilla,
      gramatica: options.gramatica ?? '',
    );
  }

  /// Valores por defecto de muestreo (para el benchmark y la documentación).
  static LlamaSampling get defaultSampling => _sampling;

  @override
  Future<void> stop(double contextId) async => _models[contextId]?.stop();

  @override
  TokenBusStats get tokenBusStats => _stats;
}
