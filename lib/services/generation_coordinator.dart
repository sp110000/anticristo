// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/generation_coordinator.dart
//
// Coordinación de generaciones de inferencia **por contexto**. Desacoplada del
// binding nativo (fllama) mediante la interfaz [InferenceEngine], por lo que es
// Dart puro y testeable con un motor falso.
//
// Motivación: cada contexto de llama.cpp admite **una sola** `completion` a la
// vez (el binding lanza "Context is busy" si ya está generando,
// `FLlama.kt:243-244`) y la generación nativa **no se cancela** al cerrar el
// stream Dart. Este coordinador garantiza una generación por contexto y una
// cancelación determinista vía `stop`.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'generation_trace.dart';
import 'token_bus.dart';

/// Motor de inferencia abstracto: el **único** punto por el que el resto de la
/// app habla con un backend de inferencia concreto. Cubre el ciclo completo
/// —cargar un modelo en memoria, generar, abortar y liberarlo—, de modo que el
/// `ModelManager` no dependa de ninguna librería nativa en particular.
///
/// Hoy hay dos implementaciones: `FllamaEngine` (llama.cpp nativo, GGUF) y
/// `WebLlamaEngine` (esqueleto para web); se seleccionan por plataforma en
/// `services/engine/engine_factory.dart`.
/// Una futura implementación para otra plataforma (p. ej. llama.cpp compilado a
/// WebAssembly para Flutter web) se conecta implementando esta misma interfaz,
/// sin tocar `ModelManager` ni `GenerationCoordinator`.
/// Parámetros de muestreo pedidos por quien llama (p. ej. la API local
/// compatible con OpenAI). Los `null` dejan el valor por defecto del motor.
///
/// [usage] es un objeto de SALIDA: el motor que sepa contarlo lo rellena al
/// terminar (tokens generados y motivo de fin). Un motor que no lo soporte lo
/// deja como está ([GenerationUsage.completionTokens] = `null`).
class GenerationOptions {
  final int? maxTokens;
  final double? temperature;
  final double? topP;
  final int? seed;

  /// Penalización por repetición. En código estorba: el código se repite.
  final double? repeatPenalty;

  /// Secuencias de parada ADICIONALES a las de la plantilla de chat.
  final List<String> stop;
  final GenerationUsage? usage;

  /// Gramática GBNF que tiene que cumplir la respuesta. La aplican llama.cpp y
  /// wllama; fllama (iOS) la ignora.
  final String? gramatica;

  /// Pide varias respuestas a la vez. Un motor que no sabe hacerlas lo ignora y da una.
  final VariasRespuestas? varias;

  /// La misma petición sin traducir, para el motor que sepa hablar con el modelo en su
  /// propio formato. Los demás usan el prompt.
  final ConversacionNativa? nativa;

  const GenerationOptions({
    this.maxTokens,
    this.temperature,
    this.topP,
    this.seed,
    this.repeatPenalty,
    this.stop = const [],
    this.usage,
    this.gramatica,
    this.varias,
    this.nativa,
  });
}

/// Una conversación con herramientas tal como la pidió el programa. Es también la
/// SALIDA: si el motor la usó, [llamadas] trae las que hizo el modelo, ya leídas.
class ConversacionNativa {
  final String peticion;
  List<({String nombre, String argumentos})>? llamadas;
  ConversacionNativa(this.peticion);

  /// Anota lo que devolvió el motor (JSON de `vllm_chat_result`).
  void anotar(String? resultado) {
    if (resultado == null) return;
    llamadas = [
      for (final l in ((jsonDecode(resultado) as Map)['tool_calls'] as List? ?? const []).cast<Map>())
        (nombre: l['name'] as String, argumentos: l['arguments'] as String)
    ];
  }
}

/// Varias respuestas al mismo prompt, una por temperatura. Es también la SALIDA: el
/// motor que las genera rellena [respuestas] en ese orden. Mientras, `onToken` recibe la
/// primera, y un trozo vacío cada vez que avanza otra.
class VariasRespuestas {
  final List<double> temperaturas;
  List<({String texto, bool cortada})> respuestas = const [];
  VariasRespuestas(this.temperaturas);
}

/// Resultado contable de una generación (lo rellena el motor).
class GenerationUsage {
  /// Tokens generados según el motor nativo, o `null` si no lo informa.
  int? completionTokens;

  /// Tokens que ocupaba el prompt, o `null` si el motor no lo informa.
  int? promptTokens;

  /// `true` si la generación terminó por agotar `maxTokens` o la ventana.
  bool truncated = false;
}

abstract class InferenceEngine {
  /// Carga el modelo de [path] en memoria y devuelve el **identificador de
  /// contexto** con el que luego se generará (o `null` si la carga falla).
  ///
  /// [nCtx] es el tamaño de contexto en tokens. [nThreads] y [useMlock] son
  /// ajustes de tipo llama.cpp (hilos de CPU y fijar los pesos en RAM); una
  /// implementación que no los soporte —p. ej. un backend WASM— puede ignorarlos.
  Future<double?> loadContext(String path,
      {required int nCtx, required int nThreads, required bool useMlock});

  /// Carga un modelo desde sus **bytes** en memoria (p. ej. un `.gguf` elegido
  /// por el usuario en web, donde no hay descarga a disco) y devuelve el
  /// identificador de contexto (o `null` si falla). No todas las plataformas lo
  /// soportan: el motor nativo carga desde ruta de disco y lanza
  /// [UnsupportedError].
  Future<double?> loadContextFromBytes(Uint8List bytes,
      {required int nCtx, required int nThreads});

  /// Plantilla de chat Jinja (`tokenizer.chat_template`) del modelo de [path],
  /// o `null` si no la trae o no se puede leer. Se consulta tras cargarlo.
  Future<String?> readChatTemplate(String path);

  /// Libera de memoria el contexto [contextId] cargado por [loadContext].
  Future<void> releaseContext(double contextId);

  /// Ejecuta una generación sobre [contextId] y devuelve el texto completo.
  ///
  /// Si el motor soporta streaming, invoca [onToken] con cada token incremental
  /// a medida que se genera. Puede lanzar si el contexto está ocupado (contrato
  /// de llama.cpp/fllama). [options] es opcional: un motor que no soporte
  /// algún parámetro lo ignora (hoy solo `LlamaCppEngine` los aplica todos).
  Future<String?> complete(double contextId, String prompt,
      {void Function(String token)? onToken, GenerationOptions? options});

  /// Solicita **abortar** la generación en curso de [contextId] (libera el
  /// contexto de forma determinista).
  Future<void> stop(double contextId);

  /// Contadores de diagnóstico del enrutado de tokens del motor. Un motor sin
  /// bus de tokens (p. ej. el esqueleto web) devuelve contadores en cero.
  TokenBusStats get tokenBusStats;
}

/// Serializa las generaciones **por `contextId`**: nunca lanza una nueva
/// `complete` sobre un contexto cuya generación anterior no haya terminado
/// (natural o abortada). Distintos contextos/modelos se coordinan de forma
/// independiente, por lo que escala a múltiples motores simultáneos.
class GenerationCoordinator {
  GenerationCoordinator(
    this._engine, {
    this.onStateChange,
    this.onStopError,
    this.traceFactory,
    Duration firstTokenTimeout = const Duration(seconds: 180),
    Duration interTokenTimeout = const Duration(seconds: 45),
    Duration contextReleaseTimeout = const Duration(seconds: 20),
  })  : _firstTokenTimeout = firstTokenTimeout,
        _interTokenTimeout = interTokenTimeout,
        _contextReleaseTimeout = contextReleaseTimeout;

  final InferenceEngine _engine;

  /// Presupuesto para el **primer token** (es decir, para el *prefill*).
  ///
  /// El prefill evalúa el prompt entero antes de que llama.cpp pueda muestrear
  /// nada: el primer `doCompletion()` arrastra todo el `llama_decode` del prompt
  /// (`fllama.hpp:363-385`). Con un prompt RAG de ~1,1k tokens, un modelo
  /// mapeado por `mmap` sin `mlock` y un SoC de gama media, ese primer tramo
  /// tarda **órdenes de magnitud más** que los tokens siguientes: es lento, pero
  /// es sano.
  ///
  /// ⚠️ Mezclar este presupuesto con el de inactividad —lo que hacía la versión
  /// anterior con un único watchdog de 120 s armado antes de la llamada nativa—
  /// convierte un prefill legítimo en un falso "el modelo es demasiado pesado".
  final Duration _firstTokenTimeout;

  /// Presupuesto de **silencio entre tokens**, una vez que la generación ya
  /// arrancó. Aquí sí: si el motor emitió tokens y luego calla durante este
  /// intervalo, la generación está realmente colgada. Se reinicia con cada
  /// token, así que una generación sana nunca lo dispara.
  final Duration _interTokenTimeout;

  /// Tope de espera a que el contexto nativo quede libre antes de arrancar una
  /// generación nueva sobre él. Si se agota, se asume que la `completion`
  /// anterior quedó colgada sin remedio, se suelta la reserva y se deja que el
  /// motor nativo reporte el error real ("Context is busy") en vez de que la UI
  /// se quede esperando en silencio.
  final Duration _contextReleaseTimeout;

  /// Notifica el cambio de estado `(contextId, generando)` para efectos externos
  /// (p. ej. el auto-unload por inactividad del `ModelManager`).
  ///
  /// **`false` solo se emite cuando la llamada nativa ha terminado de verdad**,
  /// no cuando se cierra el stream de cara al usuario: liberar el contexto de
  /// llama.cpp mientras la `completion` sigue viva es un fallo nativo seguro.
  final void Function(double contextId, bool generating)? onStateChange;

  /// Registro de errores no fatales (p. ej. fallo de `stop`). Inyectable para no
  /// acoplar el coordinador a un logger concreto.
  final void Function(Object error, StackTrace stack)? onStopError;

  /// Fábrica de trazas. Inyectable para tests; por defecto no instrumenta.
  final GenerationTrace Function()? traceFactory;

  final Map<double, _ActiveGeneration> _active = {};

  /// Inicia una generación sobre [contextId]. El stream emite el texto (o un
  /// error) y se cierra al terminar. Cancelar la suscripción **aborta** la
  /// generación nativa.
  ///
  /// [trace] permite continuar la traza que abrió la capa superior (RAG y
  /// construcción del prompt), de modo que una sola línea de tiempo cubra la
  /// petición entera. Si no se pasa, se abre una nueva con [traceFactory].
  Stream<String> generate(double contextId, String prompt,
      {GenerationTrace? trace, GenerationOptions? options}) {
    final controller = StreamController<String>();
    final gtrace = trace ?? traceFactory?.call() ?? GenerationTrace.disabled();

    controller.onListen = () async {
      // 1. Serialización: aborta y ESPERA a que el contexto nativo quede libre.
      await _awaitContextFree(contextId, gtrace);
      if (controller.isClosed) return; // cancelado mientras esperábamos

      final gen = _ActiveGeneration();
      _active[contextId] = gen;
      onStateChange?.call(contextId, true);

      final rate = GenerationRate();
      var streamClosed = false;
      Timer? watchdog;

      // Cierra el stream de cara al usuario **sin** liberar la reserva del
      // contexto: la llamada nativa puede seguir viva y solo su `finally` sabe
      // cuándo el contexto vuelve a estar disponible.
      void closeStream({Object? error, StackTrace? stack}) {
        if (streamClosed) return;
        streamClosed = true;
        watchdog?.cancel();
        if (!controller.isClosed) {
          if (error != null) controller.addError(error, stack);
          controller.close();
        }
      }

      // Libera la reserva del contexto. Lo llama SOLO el `finally` de la
      // llamada nativa: a partir de aquí otra generación puede usar el contexto.
      void releaseContext() {
        if (gen.released) return;
        gen.released = true;
        watchdog?.cancel();
        onStateChange?.call(contextId, false);
        if (identical(_active[contextId], gen)) _active.remove(contextId);
        if (!gen.done.isCompleted) gen.done.complete();
      }

      // (Re)arma el watchdog con el presupuesto que toca según la fase.
      void armWatchdog() {
        watchdog?.cancel();
        final waitingFirstToken = rate.tokens == 0;
        final budget =
            waitingFirstToken ? _firstTokenTimeout : _interTokenTimeout;
        watchdog = Timer(budget, () {
          if (streamClosed || gen.cancelled) return;
          gen.cancelled = true;
          gtrace.phase(
            waitingFirstToken ? 'timeout.prefill' : 'timeout.inactividad',
            data: {'budgetMs': budget.inMilliseconds, ...rate.toTraceData()},
          );
          closeStream(
            error: TimeoutException(
              waitingFirstToken
                  // Diagnóstico honesto: NO se recibió ningún token, así que lo
                  // que se agotó fue el prefill (evaluación del prompt).
                  ? 'El modelo no produjo el primer token en '
                      '${budget.inSeconds} s. La evaluación del prompt '
                      '(${prompt.length} caracteres) es demasiado lenta para '
                      'este dispositivo: reduce el contexto recuperado o usa un '
                      'modelo más ligero.'
                  // Aquí sí hubo tokens: el motor arrancó y se quedó mudo.
                  : 'La generación se detuvo tras ${rate.tokens} token(s) y '
                      'estuvo ${budget.inSeconds} s sin actividad.',
              budget,
            ),
          );
          // Aborta el contexto en segundo plano: `stop`/stopCompletion puede
          // bloquear (task.join espera a la completion nativa colgada); NO lo
          // esperamos para no re-colgar la recuperación de la UI. La reserva se
          // mantiene hasta que la llamada nativa termine de verdad.
          unawaited(_safeStop(contextId, gtrace));
        });
      }

      gtrace.phase('native.call',
          data: {'ctx': contextId.toInt(), 'promptChars': prompt.length});
      armWatchdog();
      try {
        final text = await _engine.complete(
          contextId,
          prompt,
          options: options,
          onToken: (tok) {
            // Streaming token a token: emite cada token en cuanto llega.
            if (streamClosed || gen.cancelled) return;
            if (tok.isEmpty) {
              armWatchdog(); // avanza otra de las respuestas
              return;
            }
            final isFirst = rate.tokens == 0;
            rate.onToken(gtrace.elapsedMs);
            if (isFirst) {
              gtrace
                  .phase('first-token', data: {'prefillMs': gtrace.elapsedMs});
            }
            armWatchdog(); // hay actividad → reinicia la cuenta atrás
            if (!controller.isClosed) controller.add(tok);
          },
        );
        // Fallback si el motor NO hizo streaming: emitir el texto completo.
        if (rate.tokens == 0 && !streamClosed && !gen.cancelled) {
          if (text != null && text.isNotEmpty) {
            gtrace
                .phase('sin-streaming.fallback', data: {'chars': text.length});
            if (!controller.isClosed) controller.add(text);
          } else {
            closeStream(
                error: Exception('Respuesta nula del motor de inferencia.'));
          }
        }
        gtrace.end('done', data: rate.toTraceData());
        closeStream();
      } catch (e, st) {
        gtrace.end('error',
            data: {'error': e.runtimeType, ...rate.toTraceData()});
        closeStream(error: e, stack: st);
      } finally {
        // La llamada nativa ha terminado (con éxito, error o abortada): ahora, y
        // solo ahora, el contexto vuelve a estar libre.
        releaseContext();
      }
    };

    controller.onCancel = () async {
      final gen = _active[contextId];
      if (gen != null && !gen.cancelled) {
        gen.cancelled = true;
        gtrace.phase('cancel');
        await _safeStop(contextId, gtrace);
      }
    };

    return controller.stream;
  }

  /// Aborta la generación activa de [contextId] (si la hay) y espera a que el
  /// contexto nativo quede realmente libre, con un tope de tiempo.
  Future<void> _awaitContextFree(
      double contextId, GenerationTrace gtrace) async {
    final active = _active[contextId];
    if (active == null) return;

    gtrace.phase('espera-contexto', data: {'ctx': contextId.toInt()});
    if (!active.cancelled) {
      active.cancelled = true;
      await _safeStop(contextId, gtrace);
    }
    try {
      await active.done.future.timeout(_contextReleaseTimeout);
      gtrace.phase('contexto-libre');
    } on TimeoutException {
      // La `completion` anterior no soltó el contexto dentro del tope. Se suelta
      // la reserva para no dejar la UI esperando: el motor nativo reportará el
      // estado real en el siguiente intento en vez de un silencio de minutos.
      gtrace.phase('contexto-no-liberado',
          data: {'topeMs': _contextReleaseTimeout.inMilliseconds});
      if (identical(_active[contextId], active)) _active.remove(contextId);
      onStateChange?.call(contextId, false);
    } catch (_) {
      /* la generación abortada ya quedó gestionada */
    }
  }

  Future<void> _safeStop(double contextId, GenerationTrace gtrace) async {
    try {
      gtrace.phase('stop.begin');
      await _engine.stop(contextId);
      gtrace.phase('stop.end');
    } catch (e, st) {
      gtrace.phase('stop.error', data: {'error': e.runtimeType});
      onStopError?.call(
          e, st); // best-effort: un fallo de stop no debe bloquear
    }
  }
}

/// Estado de una generación nativa en curso sobre un contexto concreto.
class _ActiveGeneration {
  /// Se completa cuando la llamada nativa ha terminado y el contexto de
  /// llama.cpp vuelve a estar libre (no cuando se cierra el stream Dart).
  final Completer<void> done = Completer<void>();
  bool cancelled = false;
  bool released = false;
}
