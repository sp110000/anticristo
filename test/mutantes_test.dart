// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/code/contraste.dart';
import 'package:vierordt/services/code/mutantes.dart';

void main() {
  List<String> de(String ahora, [String antes = '', String ruta = 'a.js']) =>
      Mutantes.de(ahora, antes, ruta);

  test('cambia operadores, números y llamadas, uno cada vez', () {
    final m = de('return Math.ceil(n.trim() / t) - 1;');
    expect(m, contains('return Math.floor(n.trim() / t) - 1;'));
    expect(m, contains('return Math.ceil(n.trim() * t) - 1;'));
    expect(m, contains('return Math.ceil(n.trim() / t) + 1;'));
    expect(m, contains('return Math.ceil(n.trim() / t) - 2;'));
    expect(m, contains('return Math.ceil(n / t) - 1;'));
    expect(m, contains('return (n.trim() / t) - 1;'));
    expect(de('o = [...new Set(n)];'), ['o = [...(n)];']);
  });

  test('separa el principio del final', () {
    expect(de('t.strip.downcase', '', 'a.rb'), containsAll(['t.lstrip.downcase', 't.rstrip.downcase']));
    expect(de("x.replace(/^-+|-+\$/g, '')"),
        containsAll(["x.replace(/^-+/g, '')", "x.replace(/-+\$/g, '')"]));
  });

  test('anula condiciones en JavaScript y en Python', () {
    expect(de('  if (n < 0) throw e;'), contains('  if (false) throw e;'));
    expect(de('    if n < 0:', '', 'a.py'), contains('    if False:'));
  });

  test('no toca textos, comentarios ni líneas que ya estaban', () {
    expect(de("x('a - b'); // 1 + 1").join(), isNot(contains('a + b')));
    expect(de("x('a - b'); // 1 + 1").join(), isNot(contains('1 - 1')));
    expect(de('a + b;\nc + d;', 'a + b;'), everyElement(startsWith('a + b;')));
  });

  test('no pasa del máximo y reparte los cambios', () {
    final l = [for (var i = 0; i < 90; i++) 'v$i = a + b;'].join('\n');
    final m = Mutantes.de(l, '', 'a.js', max: 20);
    expect(m, hasLength(20));
    expect(m.last.split('\n').skip(80), isNot(everyElement(endsWith('= a + b;'))));
  });

  test('un método de Python suelto se coloca dentro de su clase', () {
    const suite = 'import unittest\nfrom h import m\n\n\nclass H(unittest.TestCase):\n'
        '    def test_a(self):\n        self.assertEqual(m(1), 1)\n';
    final c = Contraste.casos(
        '```python\ndef test_b(self):\n    self.assertEqual(m(2), 2)\n```',
        'tests/test_contraste_h.py', suite);
    expect(c.single, contains('\n    def test_b(self):\n        self.assertEqual(m(2), 2)'));
  });

  test('el ejemplo suelto del encargo no se pierde y su prueba debe usarlo', () {
    final r = Contraste.requisitos(
        "Agrupa los números en rangos. Dos números seguidos también forman un rango: '1-2'.");
    expect(r.last, "Dos números seguidos también forman un rango: '1-2'");
    expect(Contraste.ejemplos(r.last), ['1-2']);
    // Un formato o una clave no son un dato.
    expect(Contraste.ejemplos("Convierte 'h:mm' si 'anulada' es falso"), isEmpty);
  });

  test('dos casos con los mismos datos son el mismo aunque cambie el nombre', () {
    String d(String nombre, String n) => Contraste.datos(
        "const { f } = require('../src/f');\ntest('$nombre', () => assert.equal(f($n), 3));",
        'test/contraste_f.test.js');
    expect(d('uno', '[1, 2]'), d('otro', '[1,2]'));
    expect(d('uno', '[1, 2]'), isNot(d('uno', '[1, 3]')));
    expect(d('uno', "' a'"), isNot(d('uno', "'a '")));
  });

  test('las variantes cambian los datos y no lo que se espera', () {
    final v = Contraste.variantes(
        "const { f } = require('../src/f');\ntest('uno', () => assert.equal(f([1, 2]), '1-2'));",
        'test/contraste_f.test.js');
    expect(v, isNotEmpty);
    expect(v, everyElement(allOf(contains("'uno'"), contains("'1-2'"))));
    expect(v.join(), allOf(contains('f([2, 1])'), contains('f([])')));
  });

  test('encuentra los números que recibe cada función, no los de las listas', () {
    final n = Contraste.numeros(
        "const { f } = require('../src/f');\ntest('p 7', () => assert.deepEqual(f([1, 2], 3, 4), [5]));",
        'test/contraste_f.test.js');
    expect([for (final x in n) (x.sitio, x.valor)], [('f#1', '3'), ('f#2', '4')]);
    expect(n.first.otros.first, contains('f([1, 2], 4, 4), [5]'));
  });

  test('distingue el error que pide el encargo de cualquier otro', () {
    const pide = 'Lanza ValueError si falta una parte';
    expect(Contraste.daError(pide, 'ValueError: 5'), isTrue);
    expect(Contraste.daError(pide, 'IndexError: list index out of range'), isFalse);
    expect(Contraste.daError('Suma dos números', 'ValueError: 5'), isNull);
  });

  test('prueba los límites del programa, también dentro de un texto', () {
    final l = Mutantes.limites('  if h < 1 or m >= 60:', '');
    expect(l, {0, 1, 2, 59, 60, 61});
    final v = Contraste.variantes(
        'import unittest\nfrom h import f\n\n\nclass H(unittest.TestCase):\n'
        "    def test_a(self):\n        self.assertEqual(f('1:30'), 90)\n",
        'tests/test_contraste_h.py', limites: l).join();
    expect(v, allOf(contains("f('0:30')"), contains("f('1:59')"), contains("f('1:60')")));
    expect(de('n > 60'), containsAll(['n > 59', 'n > 61']));
  });

  test('un defecto quita o cambia; si trae algo nuevo, no es un defecto', () {
    const js = 'const t = x.trim().toLowerCase();\nreturn Math.ceil(n / t);';
    for (final d in [
      'const t = x.trim();\nreturn Math.ceil(n / t);',
      'const t = x.trim().toLowerCase();\nreturn Math.floor(n / t);',
      'const t = x.trim().toLowerCase();\nif (n) return 0;\nreturn Math.ceil(n + t);',
      "const t = x.trim().toLowerCase();\nreturn 'usa normalize() y .replace()';",
    ]) {
      expect(Mutantes.anade(js, d), isFalse, reason: d);
    }
    expect(Mutantes.anade(js, "const t = x.normalize('NFD').toLowerCase();"), isTrue);
    expect(Mutantes.anade('def f(x):\n    return sorted(x)', 'def f(x):\n    return list(x)'), isTrue);
  });
}
