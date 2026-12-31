// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Cómo se guardan y se comparan los vectores de los fragmentos (Dart puro).

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:lili/services/documentos/indice_vectores.dart';
import 'package:lili/services/vector_math.dart';
import 'package:test/test.dart';

void main() {
  test('un vector vuelve igual, también desde una posición impar', () {
    final v = [0.5, -1.25, 3.0, 1e-8];
    final b = bytesDeVector(v);
    expect(b.length, 16);
    expect(vectorDeBytes(b), Float32List.fromList(v));
    final corrido = Uint8List.sublistView(Uint8List.fromList([9, ...b]), 1);
    expect(vectorDeBytes(corrido), Float32List.fromList(v));
    expect(vectorDeBytes(Uint8List(5)), isEmpty);
    expect(vectorDeBytes(Uint8List(0)), isEmpty);
  });

  test('lee el formato anterior y no se rompe con lo que no entiende', () {
    expect(vectorDeJson(jsonEncode([1, 0.5])), [1.0, 0.5]);
    for (final x in ['[]', '', 'nada', '{}', '["a"]']) {
      expect(vectorDeJson(x), isNull, reason: x);
    }
  });

  // 384 va de cuatro en cuatro; 5, de uno en uno.
  for (final d in [384, 5]) {
    test('los más parecidos son los mismos que comparándolos a mano ($d)', () {
      final azar = Random(7);
      List<double> uno() => [for (var i = 0; i < d; i++) azar.nextDouble() - .5];
      final todos = [for (var i = 0; i < 500; i++) uno()];
      final indice = IndiceVectores(d);
      for (final (i, v) in todos.indexed) {
        indice.poner('$i', i.isEven ? 'par' : 'impar', v);
      }
      final q = uno();
      double coseno(List<double> a) {
        var p = 0.0, x = 0.0, y = 0.0;
        for (var i = 0; i < d; i++) {
          p += a[i] * q[i];
          x += a[i] * a[i];
          y += q[i] * q[i];
        }
        return p / sqrt(x * y);
      }

      for (final docs in [null, {'impar'}]) {
        final bien = [
          for (final (i, v) in todos.indexed)
            if (docs == null || i.isOdd) (i, coseno(v))
        ]..sort((a, b) => b.$2.compareTo(a.$2));
        final r = indice.buscar(q, 20, documentos: docs);
        expect([for (final x in r) x.$1], [for (final x in bien.take(20)) '${x.$1}']);
        for (final (i, x) in r.indexed) {
          expect(x.$2, closeTo(bien[i].$2, 1e-5));
        }
      }
      expect(indice.buscar(q, 0), isEmpty);
      expect(indice.buscar(q, 9999), hasLength(500));
    });
  }
}
