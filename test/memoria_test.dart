// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:flutter_test/flutter_test.dart';
import 'package:lili/services/memoria/memoria.dart';

void main() {
  test('detecta «Recuerda que …»', () {
    expect(Memoria.extraer('Recuerda que programo en Flutter.'),
        'Programo en Flutter');
    expect(Memoria.extraer('por favor, recuerda: mi perro se llama Toby'),
        'Mi perro se llama Toby');
    expect(Memoria.extraer('¿Recuerdas lo que te dije?'), isNull);
    expect(Memoria.extraer('hola'), isNull);
  });

  test('bloque para las instrucciones: vacío o con los recuerdos', () {
    expect(Memoria.bloqueDe(const []), isEmpty);
    final b = Memoria.bloqueDe(const ['Soy médico', 'Uso Windows']);
    expect(b, contains('- Soy médico'));
    expect(b, contains('- Uso Windows'));
  });

  test('si no caben, entran los más recientes', () {
    final viejos = List.generate(20, (i) => 'recuerdo viejo $i '.padRight(100));
    final b = Memoria.bloqueDe([...viejos, 'EL MÁS NUEVO']);
    expect(b, contains('EL MÁS NUEVO'));
    expect(b, isNot(contains('recuerdo viejo 0 ')));
    expect(b.length, lessThan(Memoria.maxChars + 200));
  });
}
