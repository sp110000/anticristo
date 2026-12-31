// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Pruebas de la traza de generación (Dart puro: `dart test`).
//
// Lo que se cubre no es el formato por gusto, es lo que hace útil la traza al
// diagnosticar: que el prefill NO contamine los tokens/s y que la traza jamás
// pueda tumbar la generación que observa.

import 'package:test/test.dart';
import 'package:lili/services/generation_trace.dart';

void main() {
  group('GenerationTrace', () {
    test('cada línea lleva el id de la generación y el tiempo transcurrido',
        () {
      final lineas = <String>[];
      GenerationTrace.resetIdsForTest();
      final trace = GenerationTrace.start(sink: lineas.add);
      trace.phase('rag.fin', data: {'chunks': 3});
      trace.end('done', data: {'tokens': 42});

      expect(lineas.first, startsWith('[GEN#1] start t='));
      expect(lineas[1], matches(r'^\[GEN#1\] rag\.fin t=\d+ms chunks=3$'));
      expect(lineas.last, matches(r'^\[GEN#1\] done t=\d+ms tokens=42$'));
    });

    test('los ids son correlativos: dos generaciones no se confunden', () {
      GenerationTrace.resetIdsForTest();
      final a = <String>[];
      final b = <String>[];
      GenerationTrace.start(sink: a.add);
      GenerationTrace.start(sink: b.add);
      expect(a.first, contains('[GEN#1]'));
      expect(b.first, contains('[GEN#2]'));
    });

    test('omite los campos nulos (no ensucia la línea)', () {
      final lineas = <String>[];
      GenerationTrace.start(sink: lineas.add)
          .phase('x', data: {'a': 1, 'b': null, 'c': 'z'});
      expect(lineas.last, endsWith('a=1 c=z'));
    });

    test('la traza inerte no emite nada ni consume ids', () {
      GenerationTrace.resetIdsForTest();
      final trace = GenerationTrace.disabled();
      trace.phase('x');
      trace.end('done');
      expect(trace.id, 0);
      expect(GenerationTrace.start(sink: (_) {}).id, 1);
    });

    test('un sumidero que lanza NO rompe la generación', () {
      final trace =
          GenerationTrace.start(sink: (_) => throw StateError('boom'));
      expect(() => trace.phase('x'), returnsNormally);
      expect(() => trace.end('done'), returnsNormally);
    });
  });

  group('GenerationRate', () {
    test('tokens/s se mide entre el primer y el último token, SIN el prefill',
        () {
      // Caso realista de gama baja: 40 s de prefill y luego 5 tokens en 1 s.
      // Incluir el prefill daría ~0,15 tok/s y haría parecer roto un motor sano.
      final rate = GenerationRate();
      rate.onToken(40000);
      rate.onToken(40250);
      rate.onToken(40500);
      rate.onToken(40750);
      rate.onToken(41000);

      expect(rate.tokens, 5);
      expect(rate.firstTokenMs, 40000);
      // 4 intervalos en 1000 ms → 4 tok/s.
      expect(rate.tokensPerSecond, closeTo(4.0, 1e-9));
    });

    test('sin datos suficientes no inventa una velocidad', () {
      final vacio = GenerationRate();
      expect(vacio.tokensPerSecond, isNull);
      expect(vacio.firstTokenMs, isNull);

      final uno = GenerationRate()..onToken(1200);
      expect(uno.tokensPerSecond, isNull);
      expect(uno.firstTokenMs, 1200);
    });

    test('toTraceData expone prefill y velocidad para la línea de cierre', () {
      final rate = GenerationRate()
        ..onToken(30000)
        ..onToken(30500);
      final data = rate.toTraceData();
      expect(data['tokens'], 2);
      expect(data['prefillMs'], 30000);
      expect(data['tokPerSec'], '2.00');
    });
  });

  group('estimarTokens', () {
    test('estima ~3,5 caracteres por token', () {
      expect(estimarTokens(''), 0);
      expect(estimarTokens('a' * 350), 100);
      expect(estimarTokens('a' * 3500), 1000);
    });
  });
}
