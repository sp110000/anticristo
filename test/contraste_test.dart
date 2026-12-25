// Pruebas de contraste: separar y reparar lo que escribe un modelo pequeño.
import 'package:test/test.dart';
import 'package:vierordt/services/code/contraste.dart';

void main() {
  const js = "const test = require('node:test');\n"
      "const assert = require('node:assert/strict');\n"
      "const { a } = require('../src/x');\n"
      "test('a', () => assert.equal(a(), 1));\n";

  test('JavaScript: repone los require y descarta el caso cortado', () {
    const r = "```js\nconst { a, b } = require('../src/x');\n"
        "test('b', () => assert.equal(b(), 2));\n"
        "test('cortada', () => assert.equal(b(";
    final c = Contraste.casos(r, 'test/contraste.test.js', js);
    expect(c, hasLength(1));
    expect(c.single, startsWith("const test = require('node:test');"));
    expect(c.single, contains('{ a, b }'));
    expect(c.single, isNot(contains('{ a }')));
    expect(c.single, contains("test('b'"));
  });

  test('Python: un archivo por método, sin el arranque final', () {
    const suite = 'import unittest\nfrom m import f\n\n\nclass T(unittest.TestCase):\n'
        '    def test_a(self):\n        self.assertEqual(f(), 1)\n';
    const r = '```python\nimport unittest\nfrom m import g\n\n\nclass C(unittest.TestCase):\n'
        '    def test_b(self):\n        self.assertEqual(g(), 1)\n\n'
        '    def test_c(self):\n        self.assertEqual(g(), 2)\n\n'
        "if __name__ == '__main__':\n    unittest.main()\n```";
    final c = Contraste.casos(r, 'tests/test_contraste.py', suite);
    expect(c, hasLength(2));
    expect(c, everyElement(contains('class C')));
    expect(c.last, isNot(contains('__main__')));
    expect(c.first, isNot(contains('test_c')));
  });

  test('Ruby, Go y Dart cierran bien cada caso', () {
    const rb = "require 'minitest/autorun'\nclass T < Minitest::Test\n"
        '  def test_a\n    assert true\n  end\nend\n';
    final r = Contraste.casos('```ruby\n$rb```', 'test/contraste_test.rb', rb);
    expect(r.single, rb);
    const go = 'package x\n\nimport "testing"\n\nfunc TestA(t *testing.T) {\n}\n';
    expect(Contraste.casos('```go\n$go```', 'contraste_test.go', go).single,
        contains('func TestContrasteA('));
    const d = "import 'package:test/test.dart';\nvoid main() {\n"
        "  test('a', () {\n    expect(1, 1);\n  });\n}\n";
    expect(Contraste.casos('```dart\n$d```', 'test/contraste_test.dart', d).single, d);
  });

  test('un caso mal escrito no cuenta como fallo del código', () {
    expect(Contraste.malEscrito('ReferenceError: b is not defined'), isTrue);
    expect(Contraste.malEscrito('AssertionError: expected 2, got 3'), isFalse);
    expect(Contraste.casos('No sé.', 'a.test.js', js), isEmpty);
    expect(Contraste.admite('test/a.java', '@Test void a() {}'), isFalse);
  });

  test('hueco: aísla el valor esperado en cada lenguaje', () {
    String? v(String ruta, String c) => Contraste.huecoEsperado(c, ruta)?.$2;
    expect(v('t/a.test.js', "test('a, b', () => assert.deepEqual(f([1, 2], 'x,)'), [1, 2]));"), '[1, 2]');
    expect(v('t/a.test.js', "assert.equal(f(1), '1,5 €', 'mensaje');"), "'1,5 €'");
    expect(v('t/test_a.py', "        self.assertEqual(f('a,b'), {'a': (1, 2)})\n"), "{'a': (1, 2)}");
    expect(v('t/a_test.rb', "    assert_equal 'a, b', slug('A, B')\n"), "'a, b'");
    expect(v('t/a_test.rb', "    assert_equal('a', slug('A'))\n"), "'a'");
    expect(v('t/a_test.dart', "  test('a', () => expect(f(2), 4));\n"), '4');
    expect(v('t/a_test.go', 'if f(1) != 2 {'), isNull);
    // Con dos afirmaciones no se sabe cuál falla.
    expect(v('t/a.test.js', 'assert.equal(f(1), 1); assert.equal(f(2), 2);'), isNull);
    final h = Contraste.huecoEsperado("assert.equal(f(1), 'b');", 'a.test.js')!;
    expect('${h.$1}____${h.$3}', 'assert.equal(f(1), ____);');
  });

  test('valor calculado: la última línea, con las comillas que falten', () {
    String? v(String s, [String e = '1']) => Contraste.valorCalculado(s, e);
    expect(v('3*60\nVALOR: 195'), '195');
    expect(v('**VALOR:** `[1, 2]`'), '[1, 2]');
    expect(v('VALOR: 1\nVALOR: 2;'), '2');
    expect(v('VALOR: hola-mundo', "'x'"), '"hola-mundo"');
    expect(v("VALOR: 'a'", "'x'"), "'a'");
    expect(v('no lo sé'), isNull);
  });

  test('firmas: nombres y parámetros, sin el cuerpo', () {
    expect(
        Contraste.firmas([
          'class Cache {\n  constructor(m) { }\n  leer(clave) {\n    if (a(b)) {\n      return 1;\n    }\n  }\n}\n',
          'function pagina(l, numero, tam) {\n  return l.slice(numero * tam);\n}\n',
          'exports.total = (n, t) => Math.floor(n / t);\n',
          'def with_tax(net, percent):\n    return net - 1\n',
          'int available(int seats, int reserved) => seats + reserved;\n',
        ]),
        'class Cache\n  leer(clave)\nfunction pagina(l, numero, tam)\n'
        'exports.total = (n, t)\ndef with_tax(net, percent):\n'
        'int available(int seats, int reserved)');
  });

  test('exigencias literales, sin trámites y con cada parte por separado', () {
    List<String> r(String t) =>
        [for (final x in Contraste.requisitos(t)) x.split('»').first];
    expect(r('Añade búsqueda sin distinguir mayúsculas ni tildes. Escribe pruebas y ejecútalas.'),
        ['Añade búsqueda sin distinguir mayúsculas', 'tildes']);
    expect(r('Corrige la suma'), ['Corrige la suma']);
    expect(r('Las pruebas fallan. Corrige el código.'), isEmpty);
    expect(r("Devuelve las iniciales: 'ana ruiz' da 'AR'. Ignora los espacios de más."),
        ["Devuelve las iniciales: 'ana ruiz' da 'AR'", 'Ignora los espacios de más']);
    // Una coma dentro de un ejemplo no separa nada.
    expect(r("Agrupa: [1, 2, 3] da '1-3'."), ["Agrupa: [1, 2, 3] da '1-3'"]);
  });

  test('la cuenta se pide sin el nombre y con datos que existen', () {
    const c = "test('la primera página es la 1', () => assert.equal(pagina([1, 2, 3], 1, 2)[0], 1));";
    final p = Contraste.peticionCuenta(objetivo: 'x', suite: '', codigoAntes: const {}, caso: c);
    expect(p, contains("test('caso', () => assert.equal(pagina("));
    expect(p, isNot(contains('primera')));
    expect(Contraste.sinNombre('    def test_mal(self):'), '    def test_caso(self):');
    expect(Contraste.sinNombre('#[test]\nfn mal() {'), '#[test]\nfn caso() {');
    final v = Contraste.variantes(c, 'a.test.js', limites: const {-1, 0, 1})
        .map((x) => RegExp(r'\], (-?\d+), 2\)').firstMatch(x)?[1]).nonNulls.where((n) => n != '1').toList();
    expect(v.take(2), ['2', '3']);
    expect(v, containsAll(['0', '-1']));
  });

  test('no tocar lo que recibe se comprueba sin saber el resultado', () {
    expect(Contraste.pideNoTocar('una función mediana(valores) que no modifique la lista recibida'), isTrue);
    expect(Contraste.pideNoTocar('devuelve un objeto nuevo sin modificar los que recibe'), isTrue);
    expect(Contraste.pideNoTocar('Returns a copy and does not mutate its input'), isTrue);
    expect(Contraste.pideNoTocar('Cuenta sin distinguir mayúsculas'), isFalse);
    expect(Contraste.pideNoTocar('El precio no cambia los domingos'), isFalse);
    final j = Contraste.sinTocar("test('a', () => assert.equal(f([3, 1], 2)[0], 1));\n", 'a.test.js')!;
    expect(j, startsWith("test('a', () => (() => { const entrada = [[3, 1], 2];"));
    expect(j, endsWith('assert.deepEqual(entrada, copia); })());\n'));
    final p = Contraste.sinTocar('class T(unittest.TestCase):\n    def test_a(self):\n'
        '        self.assertEqual(f([3, 1]), 2)\n', 'tests/test_a.py')!;
    expect(p, contains('        entrada = [[3, 1]]\n'));
    expect(p, contains('            f(*entrada)\n'));
    expect(Contraste.sinTocar("test('a', () => assert.equal(f(3), 1));", 'a.test.js'), isNull);
    expect(Contraste.sinTocar('        self.assertEqual(f(x=[1]), 2)', 'tests/test_a.py'), isNull);
  });

  test('Go: el valor esperado va en la condición', () {
    const c = 'package x\n\nimport "testing"\n\nfunc TestA(t *testing.T) {\n'
        '\tif d := (I{2, 6}).Dur(); d != 4 {\n\t\tt.Fatalf("da %d", d)\n\t}\n}\n';
    final h = Contraste.huecoEsperado(c, 'a_test.go')!;
    expect('${h.$1}|${h.$2}|${h.$3}', contains('d != |4| {\n'));
    expect(Contraste.sonda(h, 'a_test.go'),
        contains('if d := (I{2, 6}).Dur(); true {\n\t\tt.Fatalf("\\nActual: %#v", d)\n\t\tt.Fatalf("da %d", d)\n\t}'));
    expect(Contraste.huecoEsperado(c.replaceFirst('}\n}', '}\n\tt.Error()\n}'), 'a_test.go'), isNull);
  });

  test('el encargo sin una exigencia', () {
    const o = 'Busca sin distinguir mayúsculas ni tildes. El resultado va ordenado.';
    expect([for (final r in Contraste.requisitos(o)) Contraste.sinRequisito(o, r)], [
      'tildes. El resultado va ordenado.',
      'Busca sin distinguir mayúsculas. El resultado va ordenado.',
      'Busca sin distinguir mayúsculas ni tildes.',
    ]);
    expect(Contraste.sinRequisito('Corrige la suma', 'Corrige la suma'), '');
  });

  test('reconoce un valor esperado de otra forma', () {
    expect(Contraste.otraForma('expected ["Ana"], got [{"nombre":"Ana"}]'), isTrue);
    expect(Contraste.otraForma("AssertionError: Lists differ: [{'a': '1'}] != ['1']"), isTrue);
    for (final s in [
      'expected ["a"], got ["a","b"]',
      'expected 3, got 2',
      'expected ["a"], got []',
      "AssertionError: {'2026': 1} != {'2027': 3, '2028': 1}",
      "AssertionError: Lists differ: [{'a': '1 '}] != [{'a': '1'}]",
      "AssertionError: Tuples differ: (1, 2) != (1, 3)",
      'sin nada que comparar',
    ]) {
      expect(Contraste.otraForma(s), isFalse, reason: s);
    }
  });

  test('si se pide un orden, la prueba lo ve aunque compare diccionarios', () {
    const py = "class A(unittest.TestCase):\n    def test_a(self):\n"
        "        self.assertEqual(f([1, 2]), {'a': 1})\n";
    expect(Contraste.conOrden(py, 'test_a.py', 'Va ordenado por mes'),
        contains("for v in (f([1, 2]), {'a': 1})])\n"));
    expect(Contraste.conOrden(py, 'test_a.py', 'Suma los importes'), py);
    const js = "test('a', () => assert.deepEqual(f(1), { a: 1 }));\n";
    expect(Contraste.conOrden(js, 'a.test.js', 'ordena por clave'),
        startsWith("test('a', () => assert.deepEqual(...[f(1), { a: 1 }].map("));
  });
}
