// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:test/test.dart';
import 'package:lili/services/tools/herramientas.dart';

List<String> r(String s) =>
    Herramientas.ejecutar(s, ahora: DateTime(2026, 12, 1, 9, 5))
        .map((x) => x.resultado)
        .toList();

void main() {
  test('evaluador: precedencia, paréntesis, potencia y decimales', () {
    expect(Herramientas.evaluar('2+3*4'), 14);
    expect(Herramientas.evaluar('(2+3)*4'), 20);
    expect(Herramientas.evaluar('2^3^2'), 512);
    expect(Herramientas.evaluar('-3+5'), 2);
    expect(Herramientas.evaluar('7,5*2'), 15);
    expect(Herramientas.evaluar('10/4'), 2.5);
    expect(Herramientas.evaluar('2+'), isNull);
    expect(Herramientas.evaluar('1/0'), isNull);
  });

  test('detecta cálculos en la pregunta', () {
    expect(r('¿Cuánto es 1234*56?'), ['69104']);
    expect(r('calcula (3+4)/2 por favor'), ['3.5']);
    expect(r('el 15% de 80'), ['12']);
    expect(r('raíz cuadrada de 144'), ['12']);
  });

  test('no confunde fechas ni rangos con cálculos', () {
    expect(r('nos vemos el 1/12/2026'), isEmpty);
    expect(r('entre 10-20 personas'), isEmpty);
    expect(r('hola, ¿cómo estás?'), isEmpty);
  });

  test('conversiones de unidades y temperatura', () {
    expect(r('convierte 5 km a mi'), ['3.1069']);
    expect(r('150 lb en kg'), ['68.0389']);
    expect(r('500 mg a g'), ['0.5']);
    expect(r('100 °F a °C'), ['37.7778']);
    expect(r('37 c a f'), ['98.6']);
    expect(r('5 km a kg'), isEmpty); // magnitudes distintas
  });

  test('fecha y hora del dispositivo', () {
    expect(r('¿qué día es hoy?'), ['martes 1 de diciembre de 2026, 09:05']);
  });

  test('bloque para el prompt', () {
    final b = Herramientas.bloque(Herramientas.ejecutar('12*7'));
    expect(b, contains('RESULTADOS EXACTOS'));
    expect(b, contains('calculadora: 12*7 = 84'));
    expect(Herramientas.bloque(const []), isEmpty);
  });
}
