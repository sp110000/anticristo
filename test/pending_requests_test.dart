// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Pruebas de PendingRequests: la correlación por id de las peticiones en vuelo
// hacia el worker isolate de embeddings. Dart puro (sin isolates ni ONNX):
// `dart test`. Es la parte delicada de la concurrencia (ids únicos, resolución
// individual, y fallo masivo cuando el worker muere) aislada para ser testeable.

import 'dart:async';
import 'package:test/test.dart';
import 'package:lili/services/pending_requests.dart';

void main() {
  group('PendingRequests', () {
    test('asigna ids monótonos y únicos', () {
      final reg = PendingRequests<int>();
      final id0 = reg.add(Completer<int>());
      final id1 = reg.add(Completer<int>());
      final id2 = reg.add(Completer<int>());
      expect([id0, id1, id2], [0, 1, 2]);
      expect(reg.length, 3);
    });

    test('complete resuelve SOLO la petición indicada', () async {
      final reg = PendingRequests<String>();
      final cA = Completer<String>();
      final cB = Completer<String>();
      final idA = reg.add(cA);
      reg.add(cB);

      reg.complete(idA, 'valorA');
      expect(await cA.future, 'valorA');
      expect(cB.isCompleted, isFalse); // la otra sigue pendiente
      expect(reg.length, 1);
    });

    test('fail falla SOLO la petición indicada', () async {
      final reg = PendingRequests<int>();
      final cA = Completer<int>();
      final cB = Completer<int>();
      final idA = reg.add(cA);
      reg.add(cB);

      reg.fail(idA, StateError('boom'));
      await expectLater(cA.future, throwsA(isA<StateError>()));
      expect(cB.isCompleted, isFalse);
    });

    test('complete/fail sobre un id inexistente es no-op (no lanza)', () {
      final reg = PendingRequests<int>();
      expect(() => reg.complete(999, 1), returnsNormally);
      expect(() => reg.fail(999, StateError('x')), returnsNormally);
    });

    test('failAll falla TODAS las pendientes y vacía el registro', () async {
      final reg = PendingRequests<int>();
      final completers = [Completer<int>(), Completer<int>(), Completer<int>()];
      for (final c in completers) {
        reg.add(c);
      }

      reg.failAll(StateError('worker murió'));
      for (final c in completers) {
        await expectLater(c.future, throwsA(isA<StateError>()));
      }
      expect(reg.isEmpty, isTrue);
    });

    test('failAll no re-falla una petición ya resuelta', () async {
      final reg = PendingRequests<int>();
      final c = Completer<int>();
      final id = reg.add(c);
      reg.complete(id, 42);
      expect(await c.future, 42);

      // No debe lanzar ni intentar completar de nuevo.
      expect(() => reg.failAll(StateError('tarde')), returnsNormally);
    });

    test('no reutiliza ids tras completar (evita colisiones de respuestas)',
        () {
      final reg = PendingRequests<int>();
      final id0 = reg.add(Completer<int>());
      reg.complete(id0, 1);
      final id1 = reg.add(Completer<int>());
      expect(id1, isNot(equals(id0))); // el contador no retrocede
    });
  });
}
