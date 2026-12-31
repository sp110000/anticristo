// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:test/test.dart';
import 'package:lili/services/voz/texto_plano.dart';

void main() {
  test('quita el Markdown antes de leer', () {
    expect(textoPlano('**Hola** `x` [web](http://a.b)'), 'Hola x web');
    expect(textoPlano('a\n```dart\nvoid f(){}\n```\nb'),
        contains('(bloque de código)'));
  });

  test('elige una voz que no requiere red, en español si la hay', () {
    expect(
        elegirVozLocal([
          {'name': 'red', 'locale': 'es-ES', 'network_required': '1'},
          {'name': 'en', 'locale': 'en-US', 'network_required': '0'},
          {'name': 'es', 'locale': 'es-CO', 'network_required': '0'},
        ])!['name'],
        'es');
    expect(
        elegirVozLocal([
          {'name': 'en', 'locale': 'en-US'},
        ])!['name'],
        'en'); // Windows no informa de red: sus voces son locales
    expect(
        elegirVozLocal([
          {'name': 'red', 'locale': 'es-ES', 'network_required': '1'},
        ]),
        isNull);
  });
}
