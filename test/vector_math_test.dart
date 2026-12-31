// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Tests de utilidades vectoriales (Dart puro).
// Ejecutar con: dart test test/vector_math_test.dart

import 'package:test/test.dart';
import 'package:lili/services/vector_math.dart';

void main() {
  group('VectorMath.cosineSimilarity', () {
    test('de un vector consigo mismo es 1', () {
      final v = [0.1, 0.2, 0.3, 0.4];
      expect(VectorMath.cosineSimilarity(v, v), closeTo(1.0, 1e-9));
    });

    test('de vectores ortogonales es 0', () {
      expect(VectorMath.cosineSimilarity([1, 0], [0, 1]), 0);
    });

    test('retorna 0 si las longitudes difieren', () {
      expect(VectorMath.cosineSimilarity([1, 2, 3], [1, 2]), 0);
    });

    test('retorna 0 si algún vector está vacío (chunk sin embedding ONNX)', () {
      expect(VectorMath.cosineSimilarity(const [], const []), 0);
      expect(VectorMath.cosineSimilarity(const [], [1, 2, 3]), 0);
    });

    test('valor intermedio para vectores parcialmente alineados', () {
      // [1,1] vs [1,0] -> cos = 1/sqrt(2)
      expect(VectorMath.cosineSimilarity([1, 1], [1, 0]),
          closeTo(0.70710678, 1e-6));
    });
  });
}
