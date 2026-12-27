import 'package:test/test.dart';
import 'package:vierordt/services/code/contrato_code.dart';

void main() {
  test('preserva la interfaz pública también en módulos pequeños', () {
    const original = 'module.exports = (x, y) => x / y;';
    const nueva = 'function calcular(x,y) { return x * y; }';
    final cambio = ContratoCode.minimo('op.cjs', original, nueva, 'multiplica');
    expect(cambio, 'module.exports = (x, y) => x * y;');
    expect(ContratoCode.perdida('op.cjs', original, nueva, 'multiplica'), isNotEmpty);
    expect(ContratoCode.perdida('op.js', 'exports.x = 1;', 'exports.y = 2;', 'ajusta'), isNotEmpty);
    expect(ContratoCode.perdida('op.js', 'exports.x = 1;', 'module.exports = { x };', 'ajusta'), isEmpty);
    expect(ContratoCode.perdida('op.js', original, nueva, 'Migra a ESM'), isEmpty);
    expect(ContratoCode.minimo('op.js', original, 'function f(x,y){ return y-x; }', 'resta'),
        'function f(x,y){ return y-x; }');
  });

  test('diferencia un fallo de contrato de la aserción original', () {
    const pruebas = {'test/a.js', 'test/b.js'};
    const base = 'not ok - test/a.js: AssertionError: expected 5';
    expect(ContratoCode.regresion(base, base, pruebas), isFalse);
    expect(ContratoCode.regresion(base, 'not ok - test/a.js: TypeError: not a function', pruebas), isTrue);
    expect(ContratoCode.regresion(base, 'not ok - test/b.js: AssertionError: expected 0', pruebas), isTrue);
  });
}
