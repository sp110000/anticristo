// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Pruebas del GenerationCoordinator con un motor FALSO que modela el contrato
// nativo de fllama: complete() lanza "Context is busy" si el contexto ya está
// generando (FLlama.kt:243-244) y stop() aborta el bucle (LlamaContext
// .stopCompletion -> abortCompletion). Dart puro: `dart test`.

import 'dart:async';
import 'dart:typed_data';
import 'package:test/test.dart';
import 'package:vierordt/services/generation_coordinator.dart';
import 'package:vierordt/services/token_bus.dart';

/// Los tests del coordinador solo ejercitan `complete`/`stop`; el ciclo de vida
/// del modelo (`loadContext`/`releaseContext`) y el diagnóstico (`tokenBusStats`)
/// no los invoca el coordinador, así que los motores falsos los cubren con esta
/// implementación por defecto.
mixin _NoLifecycleEngine implements InferenceEngine {
  @override
  Future<String?> readChatTemplate(String path) async => null;

  @override
  Future<double?> loadContext(String path,
          {required int nCtx,
          required int nThreads,
          required bool useMlock}) async =>
      1.0;

  @override
  Future<double?> loadContextFromBytes(Uint8List bytes,
          {required int nCtx, required int nThreads}) async =>
      1.0;

  @override
  Future<void> releaseContext(double contextId) async {}

  @override
  TokenBusStats get tokenBusStats => TokenBusStats();
}

/// Motor falso fiel al contrato de llama.cpp/fllama.
class FakeEngine with _NoLifecycleEngine implements InferenceEngine {
  FakeEngine({this.streaming = false});

  /// Si es true, emite tokens incrementales por `onToken` (como el motor real
  /// con `emitRealtimeCompletion`).
  final bool streaming;

  final Map<double, bool> _predicting = {};
  final Map<double, bool> _abort = {};
  int busyErrors = 0;

  @override
  Future<String?> complete(double contextId, String prompt,
      {void Function(String token)? onToken,
      GenerationOptions? options}) async {
    if (_predicting[contextId] == true) {
      busyErrors++;
      throw Exception('Context is busy'); // contrato nativo
    }
    _predicting[contextId] = true;
    _abort[contextId] = false;
    var tokens = 0;
    for (var i = 0; i < 20; i++) {
      if (_abort[contextId] == true) break; // abortCompletion
      await Future<void>.delayed(Duration.zero); // 1 "token"
      tokens++;
      if (streaming) onToken?.call('t$i ');
    }
    _predicting[contextId] = false;
    return 'resp($prompt):$tokens';
  }

  @override
  Future<void> stop(double contextId) async {
    _abort[contextId] = true;
  }
}

/// Motor que **nunca resuelve** su `completion` (modela un modelo demasiado
/// pesado: la inferencia nativa queda paginando y jamás emite un token ni
/// retorna). `stop()` tampoco la desbloquea — como el `task.join()` nativo
/// sobre una completion colgada — para probar el peor caso.
class HangingEngine with _NoLifecycleEngine implements InferenceEngine {
  int stopCalls = 0;
  int completeCalls = 0;
  final Completer<String?> _never = Completer<String?>();

  @override
  Future<String?> complete(double contextId, String prompt,
      {void Function(String token)? onToken, GenerationOptions? options}) {
    completeCalls++;
    return _never.future; // no emite tokens, no retorna nunca
  }

  @override
  Future<void> stop(double contextId) async {
    stopCalls++;
  }
}

/// Motor que se cuelga hasta que `stop()` lo aborta: modela el comportamiento
/// nativo **correcto** (`abortCompletion` pone `is_interrupted` y el bucle de
/// `startCompletion` sale, con lo que la llamada retorna y el contexto queda
/// libre — `fllama.hpp:578`, `LlamaContext.kt:137-139`).
class AbortableHangingEngine
    with _NoLifecycleEngine
    implements InferenceEngine {
  int completeCalls = 0;
  int stopCalls = 0;
  Completer<String?>? _pending;

  @override
  Future<String?> complete(double contextId, String prompt,
      {void Function(String token)? onToken, GenerationOptions? options}) {
    completeCalls++;
    if (_pending != null) throw Exception('Context is busy'); // contrato nativo
    final c = Completer<String?>();
    _pending = c;
    return c.future;
  }

  @override
  Future<void> stop(double contextId) async {
    stopCalls++;
    final c = _pending;
    _pending = null;
    if (c != null && !c.isCompleted) c.complete(''); // el bucle nativo sale
  }
}

/// Motor que emite un primer token y luego se cuelga (deja de emitir sin
/// terminar). Sirve para comprobar que el watchdog se **reinicia** con la
/// actividad y solo dispara tras el silencio posterior.
class StallAfterFirstEngine with _NoLifecycleEngine implements InferenceEngine {
  final Completer<String?> _never = Completer<String?>();

  @override
  Future<String?> complete(double contextId, String prompt,
      {void Function(String token)? onToken, GenerationOptions? options}) {
    onToken?.call('primer ');
    return _never.future;
  }

  @override
  Future<void> stop(double contextId) async {}
}

Future<void> pump([int n = 1]) async {
  for (var i = 0; i < n; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('GenerationCoordinator (nunca "context is busy")', () {
    test('sanity: el motor falso SÍ modela el busy si se le llama en paralelo',
        () async {
      final fake = FakeEngine();
      final f1 = fake.complete(1, 'a'); // ocupa el contexto
      await pump(1);
      await expectLater(fake.complete(1, 'b'), throwsException); // busy
      await f1;
      expect(fake.busyErrors, 1);
    });

    test('consultas consecutivas en el mismo contexto: 0 busy', () async {
      final fake = FakeEngine();
      final coord = GenerationCoordinator(fake);
      for (var i = 0; i < 5; i++) {
        final r = await coord.generate(1, 'q$i').first;
        expect(r, contains('q$i'));
      }
      expect(fake.busyErrors, 0);
    });

    test('cancelar a mitad y volver a preguntar de inmediato: 0 busy',
        () async {
      final fake = FakeEngine();
      final coord = GenerationCoordinator(fake);
      final sub = coord.generate(1, 'q1').listen((_) {}, onError: (_) {});
      await pump(3); // deja correr unos tokens
      await sub.cancel(); // -> onCancel -> stop
      final r2 = await coord.generate(1, 'q2').first; // contexto libre
      expect(r2, contains('q2'));
      expect(fake.busyErrors, 0);
    });

    test('estrés: 10x (cancelar a mitad + re-preguntar): 0 busy', () async {
      final fake = FakeEngine();
      final coord = GenerationCoordinator(fake);
      for (var i = 0; i < 10; i++) {
        final sub = coord.generate(1, 'q$i').listen((_) {}, onError: (_) {});
        await pump(2);
        await sub.cancel();
      }
      final rf = await coord.generate(1, 'final').first;
      expect(rf, contains('final'));
      expect(fake.busyErrors, 0);
    });

    test('múltiples contextos (modelos) concurrentes: independientes, 0 busy',
        () async {
      final fake = FakeEngine();
      final coord = GenerationCoordinator(fake);
      final results = await Future.wait([
        coord.generate(1, 'modeloA').first,
        coord.generate(2, 'modeloB').first,
        coord.generate(3, 'modeloC').first,
      ]);
      expect(results.length, 3);
      expect(results.every((r) => r.contains('modelo')), isTrue);
      expect(fake.busyErrors, 0);
    });

    test('cambio de modelo: cancelar A y arrancar B: 0 busy', () async {
      final fake = FakeEngine();
      final coord = GenerationCoordinator(fake);
      final subA = coord.generate(1, 'A').listen((_) {}, onError: (_) {});
      await pump(2);
      await subA.cancel();
      final rB = await coord.generate(2, 'B').first; // otro contexto
      expect(rB, contains('B'));
      expect(fake.busyErrors, 0);
    });

    test('streaming: emite tokens incrementales (no un único bloque)',
        () async {
      final fake = FakeEngine(streaming: true);
      final coord = GenerationCoordinator(fake);
      final chunks = <String>[];
      await coord.generate(1, 'q').forEach(chunks.add);
      expect(chunks.length, greaterThan(1)); // varios tokens
      expect(chunks.join().trim(), isNotEmpty);
      expect(fake.busyErrors, 0);
    });

    test('cancelar durante streaming: sin busy y la siguiente responde',
        () async {
      final fake = FakeEngine(streaming: true);
      final coord = GenerationCoordinator(fake);
      final sub = coord.generate(1, 'q1').listen((_) {}, onError: (_) {});
      await pump(3);
      await sub.cancel();
      final chunks = <String>[];
      await coord.generate(1, 'q2').forEach(chunks.add);
      expect(chunks, isNotEmpty);
      expect(fake.busyErrors, 0);
    });

    test('onStateChange refleja inicio/fin de generación', () async {
      final fake = FakeEngine();
      final states = <bool>[];
      final coord = GenerationCoordinator(fake,
          onStateChange: (_, generating) => states.add(generating));
      await coord.generate(1, 'q').first;
      await pump(2);
      expect(states.first, isTrue); // arrancó
      expect(states.last, isFalse); // terminó
    });
  });

  group('GenerationCoordinator (watchdog: prefill vs inactividad)', () {
    test(
        'prefill agotado: TimeoutException que culpa al PROMPT, no al silencio',
        () async {
      final hang = HangingEngine();
      final coord = GenerationCoordinator(hang,
          firstTokenTimeout: const Duration(milliseconds: 50),
          interTokenTimeout: const Duration(milliseconds: 500));
      Object? error;
      var done = false;
      coord.generate(1, 'q').listen(
            (_) {},
            onError: (e) => error = e,
            onDone: () => done = true,
          );
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(error, isA<TimeoutException>()); // no cuelga: recupera la UI
      expect(done, isTrue); // el stream se cerró (isLoading vuelve a false)
      expect(hang.stopCalls, 1); // intentó abortar el contexto
      // El mensaje debe señalar la evaluación del prompt: es la información que
      // permite actuar (recortar contexto RAG / usar un modelo más ligero).
      final mensaje = (error as TimeoutException).message!;
      expect(mensaje, contains('primer token'));
      expect(mensaje, contains('prompt'));
    });

    test('silencio tras varios tokens: el mensaje dice CUÁNTOS tokens llegaron',
        () async {
      final stall = StallAfterFirstEngine();
      final coord = GenerationCoordinator(stall,
          firstTokenTimeout: const Duration(seconds: 10),
          interTokenTimeout: const Duration(milliseconds: 60));
      final chunks = <String>[];
      Object? error;
      coord.generate(1, 'q').listen(chunks.add, onError: (e) => error = e);

      await pump(2);
      expect(chunks, isNotEmpty); // recibió el primer token
      expect(error, isNull); // el presupuesto de prefill no aplica ya

      await Future<void>.delayed(const Duration(milliseconds: 140));
      expect(error, isA<TimeoutException>());
      final msg = (error as TimeoutException).message!;
      expect(msg, contains('1 token'));
      expect(msg, isNot(contains('primer token')),
          reason: 'hubo tokens: culpar al prefill sería un diagnóstico falso');
    });

    test('un prefill LENTO pero exitoso no dispara el watchdog de inactividad',
        () async {
      // El caso que la versión anterior confundía con un cuelgue: el primer
      // token tarda más que el presupuesto de inactividad, pero llega.
      final slow = _SlowPrefillEngine(
          prefill: const Duration(milliseconds: 120), tokens: 5);
      final coord = GenerationCoordinator(slow,
          firstTokenTimeout: const Duration(milliseconds: 400),
          interTokenTimeout: const Duration(milliseconds: 40));
      final chunks = <String>[];
      Object? error;
      await coord
          .generate(1, 'q')
          .listen(chunks.add, onError: (e) => error = e)
          .asFuture<void>()
          .catchError((_) {});
      expect(error, isNull, reason: 'prefill lento ≠ generación colgada');
      expect(chunks.length, 5);
    });

    test('generación sana normal: el watchdog NUNCA dispara', () async {
      final fake = FakeEngine(streaming: true);
      final coord = GenerationCoordinator(fake,
          firstTokenTimeout: const Duration(milliseconds: 200),
          interTokenTimeout: const Duration(milliseconds: 100));
      final chunks = <String>[];
      Object? error;
      await coord.generate(1, 'q').forEach(chunks.add).catchError((e) {
        error = e;
      });
      expect(error, isNull);
      expect(chunks, isNotEmpty);
    });
  });

  group('GenerationCoordinator (la reserva del contexto sigue a la nativa)',
      () {
    test(
        'el watchdog NO declara libre el contexto mientras la completion nativa '
        'sigue viva', () async {
      // Regresión: la versión anterior emitía onStateChange(false) al disparar
      // el watchdog. Eso permitía que `releaseAllContexts` (presión de memoria /
      // segundo plano) liberase un contexto de llama.cpp con una `completion`
      // en curso → fallo nativo.
      final hang = HangingEngine();
      final states = <bool>[];
      final coord = GenerationCoordinator(hang,
          firstTokenTimeout: const Duration(milliseconds: 40),
          contextReleaseTimeout: const Duration(seconds: 10),
          onStateChange: (_, g) => states.add(g));
      coord.generate(1, 'q').listen((_) {}, onError: (_) {});
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(states, [true],
          reason: 'la nativa sigue corriendo: el contexto NO está libre');
    });

    test(
        'tras un timeout, la consulta siguiente ESPERA a que la nativa aborte '
        '(0 "Context is busy")', () async {
      final engine = AbortableHangingEngine();
      final coord = GenerationCoordinator(engine,
          firstTokenTimeout: const Duration(milliseconds: 40),
          contextReleaseTimeout: const Duration(seconds: 5));

      // Consulta 1: se cuelga y muere en el watchdog.
      Object? error1;
      coord.generate(1, 'q1').listen((_) {}, onError: (e) => error1 = e);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(error1, isA<TimeoutException>());

      // Consulta 2: debe arrancar limpia sobre el mismo contexto. Este motor
      // vuelve a colgarse (así que también acabará en watchdog), pero lo que se
      // comprueba aquí es OTRA cosa: que la llamada nativa se hizo y que NO
      // rebotó con "Context is busy", que es lo que ocurría cuando el watchdog
      // declaraba el contexto libre antes de tiempo.
      Object? error2;
      final chunks = <String>[];
      coord.generate(1, 'q2').listen(chunks.add, onError: (e) => error2 = e);
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(engine.completeCalls, 2, reason: 'la segunda consulta sí arrancó');
      expect('$error2', isNot(contains('busy')));
      expect(error2, isA<TimeoutException>());
    });

    test(
        'si la nativa nunca suelta el contexto, la espera está ACOTADA (la UI no '
        'se cuelga)', () async {
      final hang = HangingEngine(); // `stop()` no desbloquea nunca
      final coord = GenerationCoordinator(hang,
          firstTokenTimeout: const Duration(milliseconds: 40),
          contextReleaseTimeout: const Duration(milliseconds: 80));

      coord.generate(1, 'q1').listen((_) {}, onError: (_) {});
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(hang.completeCalls, 1);

      final sw = Stopwatch()..start();
      coord.generate(1, 'q2').listen((_) {}, onError: (_) {});
      await Future<void>.delayed(const Duration(milliseconds: 200));
      sw.stop();

      // Arrancó la segunda pasada el tope, en vez de esperar indefinidamente.
      expect(hang.completeCalls, 2);
      expect(sw.elapsedMilliseconds, greaterThanOrEqualTo(80));
    });

    test('el contexto se declara libre cuando la nativa termina de verdad',
        () async {
      final engine = AbortableHangingEngine();
      final states = <bool>[];
      final coord = GenerationCoordinator(engine,
          firstTokenTimeout: const Duration(milliseconds: 40),
          onStateChange: (_, g) => states.add(g));
      coord.generate(1, 'q').listen((_) {}, onError: (_) {});
      await Future<void>.delayed(const Duration(milliseconds: 120));

      // stop() abortó la nativa → su `finally` liberó la reserva.
      expect(states, [true, false]);
      expect(engine.stopCalls, greaterThanOrEqualTo(1));
    });
  });
}

/// Motor con un **prefill** lento (silencio inicial largo) seguido de una
/// generación fluida. Modela el caso sano de gama baja: el primer token tarda,
/// los siguientes no.
class _SlowPrefillEngine with _NoLifecycleEngine implements InferenceEngine {
  _SlowPrefillEngine({required this.prefill, required this.tokens});

  final Duration prefill;
  final int tokens;

  @override
  Future<String?> complete(double contextId, String prompt,
      {void Function(String token)? onToken,
      GenerationOptions? options}) async {
    await Future<void>.delayed(prefill); // evaluación del prompt
    for (var i = 0; i < tokens; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      onToken?.call('t$i ');
    }
    return 'ok';
  }

  @override
  Future<void> stop(double contextId) async {}
}
