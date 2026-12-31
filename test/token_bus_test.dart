// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Pruebas del TokenBus y **reproducción** del fallo que motivó su existencia.
//
// El punto de estas pruebas no es el bus en abstracto: es demostrar, de forma
// determinista y sin dispositivo, que el patrón anterior (suscribirse y
// cancelar el `EventChannel` **por generación**) deja muda a la generación
// siguiente, que es lo que producía
//
//   TimeoutException after 0:02:00.000000: La generación superó el tiempo de
//   espera sin producir tokens.
//
// Dart puro: `dart test`.

import 'dart:async';

import 'package:test/test.dart';
import 'package:lili/services/token_bus.dart';

/// Modela la semántica **real** de `EventChannel.receiveBroadcastStream()` de
/// Flutter, que es la pieza que hace destructivo el solape:
///
///   - cada llamada devuelve un `Stream` NUEVO;
///   - su `onListen` instala el **único** manejador del canal, indexado por
///     nombre de canal (`binaryMessenger.setMessageHandler(name, …)`);
///   - su `onCancel` pone ese manejador a `null` **sin comprobar quién lo
///     instaló** y envía `cancel` al lado nativo (que hace `eventSink = null`,
///     `FllamaPlugin.kt:157-159`).
///
/// Consecuencia: el `cancel` tardío de una suscripción vieja desmonta la
/// suscripción nueva.
class FakeEventChannel {
  void Function(Map<Object?, dynamic> event)? _channelHandler;
  int listens = 0;
  int cancels = 0;

  Stream<Map<Object?, dynamic>> receiveBroadcastStream() {
    late StreamController<Map<Object?, dynamic>> controller;
    void handler(Map<Object?, dynamic> event) {
      if (!controller.isClosed) controller.add(event);
    }

    controller = StreamController<Map<Object?, dynamic>>.broadcast(
      onListen: () {
        listens++;
        _channelHandler = handler; // manejador global del canal
      },
      onCancel: () {
        cancels++;
        _channelHandler = null; // ← desmonta al que esté, sea quien sea
      },
    );
    return controller.stream;
  }

  /// Emite un evento del motor nativo. Si nadie tiene el manejador del canal,
  /// el evento **se pierde en silencio** (exactamente lo que ocurría).
  void emitToken(int contextId, String token) => _channelHandler?.call({
        'function': 'completion',
        // `LlamaContext.kt:22` transporta el id como String.
        'contextId': '$contextId',
        'result': {'token': token},
      });

  bool get hasHandler => _channelHandler != null;
}

Future<void> pump([int n = 2]) async {
  for (var i = 0; i < n; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('REPRODUCCIÓN · suscripción por generación (patrón anterior)', () {
    test(
        'el cancel tardío de la generación N deja MUDA a la generación N+1 '
        '(→ TimeoutException "sin producir tokens")', () async {
      final channel = FakeEventChannel();
      final recibidosGen1 = <String>[];
      final recibidosGen2 = <String>[];

      // Generación 1: se suscribe al empezar (como hacía `FllamaEngine`).
      final sub1 = channel
          .receiveBroadcastStream()
          .listen((e) => recibidosGen1.add('t'));
      await pump();

      // La generación 1 muere en el watchdog, pero su `completion` NATIVA sigue
      // viva, así que su `sub.cancel()` todavía no se ha ejecutado.
      // El usuario vuelve a preguntar → generación 2 se suscribe.
      final sub2 = channel
          .receiveBroadcastStream()
          .listen((e) => recibidosGen2.add('t'));
      await pump();
      expect(channel.hasHandler, isTrue);

      // Ahora sí termina la completion nativa de la generación 1 y ejecuta su
      // `finally { await sub.cancel(); }` — TARDE.
      await sub1.cancel();
      await pump();

      // El canal se ha quedado sin manejador: la generación 2 ya no puede
      // recibir NADA, aunque el motor nativo esté emitiendo tokens.
      expect(channel.hasHandler, isFalse,
          reason: 'el cancel tardío desmontó el manejador de la generación 2');

      channel.emitToken(111, 'Paciente');
      channel.emitToken(111, ' con');
      await pump();

      expect(recibidosGen2, isEmpty,
          reason:
              'cero tokens → el watchdog dispara con "sin producir tokens"');

      await sub2.cancel();
    });
  });

  group('TokenBus · el solape ya no es destructivo', () {
    test(
        'un desregistro tardío NO impide que la generación en curso reciba '
        'tokens', () async {
      final channel = FakeEventChannel();
      final bus = TokenBus(source: channel.receiveBroadcastStream);

      final gen1 = <String>[];
      final gen2 = <String>[];
      void sink1(String t) => gen1.add(t);
      void sink2(String t) => gen2.add(t);

      bus.register(111, sink1); // generación 1 (contexto 111)
      await pump();
      bus.register(222, sink2); // generación 2 (contexto 222) — solapada

      // Desregistro TARDÍO de la generación 1: pura contabilidad en Dart.
      bus.unregister(111, sink1);
      await pump();

      channel.emitToken(222, 'Paciente');
      channel.emitToken(222, ' estable');
      await pump();

      expect(gen2, ['Paciente', ' estable']);
      expect(gen1, isEmpty);
      // Nunca se tocó el canal de plataforma: un solo listen, cero cancels.
      expect(channel.listens, 1);
      expect(channel.cancels, 0);

      await bus.dispose();
    });

    test(
        'mismo contexto reutilizado: el desregistro tardío no mata al nuevo sink',
        () async {
      // Caso real: el contexto se reutiliza entre consultas, así que la
      // generación vieja y la nueva comparten `contextId`.
      final channel = FakeEventChannel();
      final bus = TokenBus(source: channel.receiveBroadcastStream);

      final viejo = <String>[];
      final nuevo = <String>[];
      void sinkViejo(String t) => viejo.add(t);
      void sinkNuevo(String t) => nuevo.add(t);

      bus.register(111, sinkViejo);
      bus.register(111, sinkNuevo); // la nueva generación toma el relevo
      bus.unregister(111, sinkViejo); // cancel tardío de la vieja

      channel.emitToken(111, 'ok');
      await pump();

      expect(nuevo, ['ok'], reason: 'el sink en curso sigue conectado');
      expect(viejo, isEmpty);

      await bus.dispose();
    });

    test('demultiplexa por contextId: cada modelo recibe lo suyo', () async {
      final channel = FakeEventChannel();
      final bus = TokenBus(source: channel.receiveBroadcastStream);

      final a = <String>[];
      final b = <String>[];
      bus.register(111, a.add);
      bus.register(222, b.add);

      channel.emitToken(111, 'A1');
      channel.emitToken(222, 'B1');
      channel.emitToken(111, 'A2');
      await pump();

      expect(a, ['A1', 'A2']);
      expect(b, ['B1']);
      expect(bus.stats.tokensDelivered, 3);
      expect(bus.stats.eventsWithoutSink, 0);

      await bus.dispose();
    });

    test(
        'eventos de un contexto sin sink se CUENTAN (evidencia de que el motor '
        'sí emite)', () async {
      final channel = FakeEventChannel();
      final bus = TokenBus(source: channel.receiveBroadcastStream);
      bus.register(111, (_) {});

      channel.emitToken(999, 'huérfano');
      await pump();

      expect(bus.stats.eventsWithoutSink, 1);
      expect(bus.stats.tokensDelivered, 0);

      await bus.dispose();
    });

    test('ignora eventos que no son de completion y los malformados', () async {
      final channel = FakeEventChannel();
      final bus = TokenBus(source: channel.receiveBroadcastStream);
      final recibidos = <String>[];
      bus.register(111, recibidos.add);
      await pump();

      // `loadProgress` usa el mismo canal (`LlamaContext.kt:43`).
      channel._channelHandler
          ?.call({'function': 'loadProgress', 'contextId': '', 'result': 42});
      channel._channelHandler?.call(
          {'function': 'completion', 'contextId': '111', 'result': 'no-map'});
      channel._channelHandler?.call({
        'function': 'completion',
        'contextId': '111',
        'result': {'token': ''} // token vacío
      });
      channel.emitToken(111, 'válido');
      await pump();

      expect(recibidos, ['válido']);
      expect(bus.stats.eventsIgnoredByFunction, 1);
      expect(bus.stats.malformedEvents, 2);

      await bus.dispose();
    });

    test('una sola suscripción a la fuente para muchas generaciones', () async {
      final channel = FakeEventChannel();
      final bus = TokenBus(source: channel.receiveBroadcastStream);

      for (var i = 0; i < 20; i++) {
        final recibidos = <String>[];
        bus.register(111, recibidos.add);
        channel.emitToken(111, 'tok$i');
        await pump();
        expect(recibidos, ['tok$i'],
            reason: 'la generación $i debe recibir su token');
        bus.unregister(
            111, recibidos.add); // sink distinto: no debe desconectar
      }

      expect(channel.listens, 1);
      expect(channel.cancels, 0);
      expect(bus.isAttached, isTrue);

      await bus.dispose();
    });

    test('fuente no disponible: no lanza y el streaming queda mudo con aviso',
        () async {
      final avisos = <String>[];
      final bus = TokenBus(
        source: () => null, // `Fllama.instance()` nulo
        onLog: (m, [e, s]) => avisos.add(m),
      );
      bus.register(111, (_) {});

      expect(bus.isAttached, isFalse);
      expect(avisos.single, contains('no está disponible'));
    });
  });
}
