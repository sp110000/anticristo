// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Regresión de F9: el filtrado de eventos de `onTokenStream` por contexto.
//
// Contrato REAL de fllama 0.0.1 (verificado sobre su código fuente):
//   · `LlamaContext.kt:9`  → `private val id: Int`      (el id es un ENTERO)
//   · `LlamaContext.kt:22` → `event["contextId"] = id.toString()`  (viaja como STRING)
//
// Un intento de "mejorar" esto comparando numéricamente (`event['contextId'] as num?`)
// lanza `TypeError` sobre la String dentro del listener: no se emite ni un token y la
// generación muere en el watchdog con "sin producir tokens". Este test fija el
// contrato para que no vuelva a ocurrir. Dart puro: `dart test`.

import 'package:test/test.dart';
import 'package:lili/services/stream_event_util.dart';

void main() {
  group('eventMatchesContext', () {
    test('casa con el formato REAL del nativo: String de un id entero', () {
      // Tal cual lo envía fllama: id Int 1234567 -> "1234567".
      expect(eventMatchesContext('1234567', 1234567.0), isTrue);
    });

    test('NO lanza al recibir una String (regresión del cast a num)', () {
      // El bug consistía en castear la String a num: debe seguir siendo seguro.
      expect(() => eventMatchesContext('1234567', 1234567.0), returnsNormally);
      expect(() => eventMatchesContext('no-numerico', 1.0), returnsNormally);
    });

    test('descarta eventos de otro contexto', () {
      expect(eventMatchesContext('999', 1234567.0), isFalse);
    });

    test('tolera null y tipos inesperados sin lanzar', () {
      expect(eventMatchesContext(null, 1.0), isFalse);
      expect(eventMatchesContext(<String, Object>{}, 1.0), isFalse);
    });

    test('el contextId Dart llega como double y se compara como entero', () {
      // ModelManager maneja el contextId como double (1234567.0); el nativo lo
      // envía sin parte decimal, así que la comparación debe ignorarla.
      expect(eventMatchesContext('42', 42.0), isTrue);
      // Cadena con decimal: NO es el formato del nativo, no debe casar.
      expect(eventMatchesContext('42.0', 42.0), isFalse);
    });
  });
}
