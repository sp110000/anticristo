// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Pruebas del núcleo de salida estructurada: generación de gramática GBNF y
// validación estricta con degradación elegante. Dart puro (`dart test`).
// El esquema de ejemplo es ESTRUCTURAL (sin valores clínicos).

import 'package:test/test.dart';
import 'package:lili/services/structured/json_schema.dart';
import 'package:lili/services/structured/structured_output.dart';

// Esquema de ejemplo (solo forma, sin datos médicos): un objeto con un string,
// un enum, un número y un objeto anidado.
const _schema = JsonObjectSchema([
  SchemaField.string('conclusion'),
  SchemaField.enumeration('nivel', ['BAJO', 'MODERADO', 'CRITICO']),
  SchemaField.nested(
      'detalle',
      JsonObjectSchema([
        SchemaField.number('valor'),
        SchemaField.boolean('revisado'),
      ])),
]);

void main() {
  group('buildGbnf', () {
    final grammar = buildGbnf(_schema);

    test('define root y las reglas base', () {
      expect(grammar, contains('root ::= obj'));
      expect(grammar, contains('string ::='));
      expect(grammar, contains('number ::='));
      expect(grammar, contains('boolean ::='));
    });

    test('fija las claves del esquema en la gramática', () {
      expect(grammar, contains(r'\"conclusion\"'));
      expect(grammar, contains(r'\"nivel\"'));
      expect(grammar, contains(r'\"detalle\"'));
    });

    test('codifica el enum como alternativas literales', () {
      expect(grammar, contains(r'\"BAJO\"'));
      expect(grammar, contains(r'\"MODERADO\"'));
      expect(grammar, contains(r'\"CRITICO\"'));
    });

    test('genera una regla separada para el objeto anidado', () {
      expect(grammar, contains('obj1 ::='));
      expect(grammar, contains(r'\"valor\"'));
      expect(grammar, contains(r'\"revisado\"'));
    });
  });

  group('extractFirstJsonObject', () {
    test('extrae el objeto aunque haya texto alrededor', () {
      const raw = 'Claro, aquí tienes:\n{"a": 1} \n¡Espero que ayude!';
      expect(extractFirstJsonObject(raw), '{"a": 1}');
    });

    test('respeta llaves dentro de strings', () {
      const raw = '{"a": "texto con } llave"}';
      expect(extractFirstJsonObject(raw), raw);
    });

    test('devuelve null si no hay objeto balanceado', () {
      expect(extractFirstJsonObject('sin json {incompleto'), isNull);
      expect(extractFirstJsonObject('nada de json'), isNull);
    });
  });

  group('validateStructuredOutput', () {
    test('acepta un JSON conforme y devuelve los datos', () {
      const out =
          '{"conclusion":"ok","nivel":"MODERADO","detalle":{"valor":3,"revisado":true}}';
      final r = validateStructuredOutput(out, _schema);
      expect(r.isValid, isTrue);
      expect(r.data!['conclusion'], 'ok');
      expect(r.data!['nivel'], 'MODERADO');
      expect((r.data!['detalle'] as Map)['valor'], 3);
      expect((r.data!['detalle'] as Map)['revisado'], isTrue);
    });

    test('tolera prólogo/epílogo del modelo', () {
      const out =
          'Respuesta: {"conclusion":"x","nivel":"BAJO","detalle":{"valor":1,"revisado":false}} fin';
      final r = validateStructuredOutput(out, _schema);
      expect(r.isValid, isTrue);
    });

    test('degrada strings ausentes a DATOS_INSUFICIENTES (no inventa)', () {
      const out =
          '{"nivel":"BAJO","detalle":{"valor":1,"revisado":false}}'; // falta conclusion
      final r = validateStructuredOutput(out, _schema);
      expect(r.data!['conclusion'], kInsufficientData);
      expect(r.errors, isEmpty); // string ausente NO es error, es degradación
    });

    test('rechaza un valor fuera del enum', () {
      const out =
          '{"conclusion":"x","nivel":"URGENTISIMO","detalle":{"valor":1,"revisado":true}}';
      final r = validateStructuredOutput(out, _schema);
      expect(r.isValid, isFalse);
      expect(r.errors.any((e) => e.contains('enum')), isTrue);
    });

    test('rechaza tipo numérico incorrecto', () {
      const out =
          '{"conclusion":"x","nivel":"BAJO","detalle":{"valor":"no-num","revisado":true}}';
      final r = validateStructuredOutput(out, _schema);
      expect(r.isValid, isFalse);
      expect(r.errors.any((e) => e.contains('número')), isTrue);
    });

    test('reporta salida no-JSON sin lanzar', () {
      final r =
          validateStructuredOutput('el paciente presenta fiebre', _schema);
      expect(r.data, isNull);
      expect(r.errors, isNotEmpty);
    });

    test('reporta JSON sintácticamente inválido', () {
      final r = validateStructuredOutput('{"conclusion": }', _schema);
      expect(r.data, isNull);
      expect(r.errors.any((e) => e.contains('JSON inválido')), isTrue);
    });
  });
}
