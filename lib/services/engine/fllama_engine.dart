// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/engine/fllama_engine.dart
//
// Adaptador NATIVO de la interfaz [InferenceEngine]: envuelve el plugin `fllama`
// (llama.cpp compilado como código nativo) para escritorio/móvil. Es la ÚNICA
// pieza de la app que importa `package:fllama`; el resto habla con la interfaz.
//
// Este archivo solo debe compilarse en plataformas nativas: lo selecciona
// `engine_factory_io.dart` mediante imports condicionales (ver
// `engine_factory.dart`). En web se usa `WebLlamaEngine` en su lugar, que no
// arrastra el binding nativo.

import 'dart:io';

import '../chat_template.dart';
import 'dart:typed_data';

import 'package:logging/logging.dart';
// Placeholder de la librería de llama.cpp: expone inicializar, generar y liberar.
import 'package:fllama/fllama.dart';

import '../generation_coordinator.dart';
import '../token_bus.dart';

/// Adaptador de `fllama` a la interfaz [InferenceEngine] del coordinador.
class FllamaEngine implements InferenceEngine {
  static final Logger _log = Logger('FllamaEngine');

  /// Tope de tokens por respuesta. 2048 hacía que TinyLlama generase respuestas
  /// larguísimas en el teléfono (la respuesta se muestra de una vez, así que el
  /// usuario esperaba toda la generación). Un tope de 512 —el *system prompt* ya
  /// pide respuestas concisas— reduce drásticamente la latencia sin recortar una
  /// respuesta normal.
  static const int _maxResponseTokens = 512;

  /// Fines de turno de **todas** las plantillas soportadas (ChatML, Llama 3,
  /// Gemma, Phi-3, Mistral): el motor no depende de la familia del modelo
  /// cargado. Incluye los marcadores de apertura de turno para cortar si el
  /// modelo intenta simular al usuario en vez de terminar.
  static const List<String> _stopSequences = allStopSequences;

  /// Temperatura baja para respuestas **factuales**: el default (0.8)
  /// producía texto con invenciones/divagaciones. 0.3 enfoca la generación.
  static const double _temperature = 0.3;

  /// Penalización por repetición. **Imprescindible con `_temperature` baja:** sin
  /// ella (`fllama` la deja en `1.0` = desactivada) el muestreo casi-avaro entra en
  /// **bucles de repetición** —observado en dispositivo: un token numérico que se
  /// repetía sin fin (`000000…`) y listas que no convergían y se truncaban al llegar
  /// a `_maxResponseTokens`—. `1.1` es el valor clásico de llama.cpp: corta la
  /// degeneración sin dañar la fluidez. Verificado que el nativo la aplica:
  /// `jni.cpp:296` → `sparams.penalty_repeat`.
  static const double _penaltyRepeat = 1.1;

  /// Ventana (nº de tokens recientes) sobre la que actúa la penalización. 256 cubre
  /// repeticiones **estructurales** (p. ej. una lista que se repite), más allá de las
  /// inmediatas que atraparían los 64 por defecto.
  static const int _penaltyLastN = 256;

  /// Bus **único** de tokens para todo el proceso, demultiplexado por
  /// `contextId`.
  ///
  /// ⚠️ No volver a suscribirse/desuscribirse del `EventChannel` por generación
  /// (lo que hacía la versión anterior): en Flutter el manejador de un
  /// `EventChannel` es **global por nombre de canal**, así que el `cancel`
  /// tardío de una generación anterior desmonta el de la generación en curso y
  /// anula el `eventSink` nativo (`FllamaPlugin.kt:157-159`). La consecuencia
  /// observable es exactamente el fallo que se estaba investigando: cero tokens
  /// y `TimeoutException` a los 120 s, de forma **permanente** hasta reiniciar.
  /// Ver `token_bus.dart` para el detalle y `test/token_bus_test.dart` para la
  /// prueba de regresión.
  static final TokenBus _tokens = TokenBus(
    source: () => Fllama.instance()?.onTokenStream,
    onLog: (String message, [Object? e, StackTrace? st]) =>
        _log.severe(message, e, st),
  );

  /// Contadores del bus (diagnóstico del enrutado de tokens).
  @override
  TokenBusStats get tokenBusStats => _tokens.stats;

  @override
  Future<double?> loadContext(String path,
      {required int nCtx,
      required int nThreads,
      required bool useMlock}) async {
    final context = await Fllama.instance()?.initContext(
      path,
      nCtx: nCtx,
      nThreads: nThreads > 0 ? nThreads : 4,
      useMlock: useMlock,
    );
    // fllama devuelve un mapa con la clave numérica `contextId`; el resto de la
    // app solo necesita ese identificador.
    final id = context?['contextId'];
    return (id as num?)?.toDouble();
  }

  @override
  Future<double?> loadContextFromBytes(Uint8List bytes,
      {required int nCtx, required int nThreads}) async {
    // El motor nativo carga desde una ruta de fichero (mmap), no desde bytes en
    // memoria: en escritorio/móvil el modelo se gestiona vía `ModelStore` (disco).
    throw UnsupportedError(
        'FllamaEngine carga modelos desde disco (ruta), no desde bytes en memoria.');
  }

  /// Lee la plantilla Jinja de la cabecera del GGUF. Los metadatos van al
  /// principio del fichero; 32 MB cubren vocabularios y *merges* grandes
  /// (p. ej. Llama 3, 128k tokens).
  @override
  Future<String?> readChatTemplate(String path) async {
    RandomAccessFile? raf;
    try {
      raf = await File(path).open();
      final len = await raf.length();
      final bytes = await raf.read(len < _headerBytes ? len : _headerBytes);
      return readGgufChatTemplate(bytes);
    } catch (e) {
      _log.warning('No se pudo leer la plantilla del GGUF: $e');
      return null;
    } finally {
      await raf?.close();
    }
  }

  static const int _headerBytes = 32 * 1024 * 1024;

  @override
  Future<void> releaseContext(double contextId) async {
    await Fllama.instance()?.releaseContext(contextId);
  }

  @override
  Future<String?> complete(double contextId, String prompt,
      {void Function(String token)? onToken,
      GenerationOptions? options}) async {
    TokenSink? sink;

    if (onToken != null) {
      sink = (String token) => onToken(token);
      _tokens.register(contextId, sink);
    }

    try {
      final result = await Fllama.instance()?.completion(
        contextId,
        prompt: prompt,
        nPredict: options?.maxTokens ?? _maxResponseTokens,
        temperature: options?.temperature ?? _temperature,
        penaltyRepeat:
            options?.repeatPenalty ?? _penaltyRepeat, // evita bucles de repetición (000…, listas)
        penaltyLastN: _penaltyLastN,
        stop: _stopSequences,
        emitRealtimeCompletion: onToken != null, // streaming token a token
      );
      return result?['text'] as String?;
    } finally {
      // Contabilidad en Dart: NO toca el canal de plataforma, así que un
      // desregistro tardío nunca puede dejar muda a la generación siguiente.
      if (sink != null) _tokens.unregister(contextId, sink);
    }
  }

  @override
  Future<void> stop(double contextId) async {
    await Fllama.instance()?.stopCompletion(contextId: contextId);
  }
}
