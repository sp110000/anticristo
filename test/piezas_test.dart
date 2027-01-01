// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Partir un archivo largo, elegir qué enseñar y poner la pieza que devuelve el modelo.
import 'dart:convert';
import 'dart:io';

import 'package:lili/services/code/piezas.dart';
import 'package:lili/services/code/traza.dart';
import 'package:test/test.dart';

String _py([int relleno = 30]) => [
      '"""Un módulo."""',
      'import re',
      '',
      'TABLA = {',
      '    "a": 1,',
      '    "b": 2,',
      '}',
      '',
      for (var i = 0; i < relleno; i++) ...['def relleno_$i(x):', '    y = x + $i', '    return y', ''],
      '# Suma con la tabla.',
      '@decorada',
      'def busca(clave):',
      '    """Da el valor',
      'sin sangría aquí',
      '    de la tabla."""',
      '    return TABLA[clave]',
      '',
      'class Caja:',
      '    def __init__(self):',
      '        self.n = 0',
      '',
      '    def mete(self, tipo, n):',
      for (var i = 0; i < 20; i++) ...['        ${i == 0 ? 'if' : 'elif'} tipo == $i:', '            n += $i', '            self.n = n'],
      '        else:',
      '            self.n = -1',
      '        return self.n',
      '',
    ].join('\n');

void main() {
  void completa(String ruta, String s) {
    final p = Piezas.de(ruta, s);
    var u = 0;
    for (final x in p) {
      expect(x.desde, u, reason: '$ruta: hueco o solape');
      expect(x.hasta - x.desde, lessThanOrEqualTo(Piezas.tope));
      expect(Piezas.poner(x, x.texto), s, reason: 'poner lo mismo no cambia nada');
      u = x.hasta;
    }
    expect(u, s.split('\n').length);
  }

  test('cada línea está en una sola pieza, en todos los lenguajes', () {
    completa('a.py', _py());
    completa('vacio.py', '');
    completa('a.txt', 'x\n' * 200);
    for (final f in [
      'lib/services/code/tarea_code.dart',
      'web/wllama_glue.js',
      'tool/banco_code.py',
      'packages/lili_llm/src/lili_llm.cpp',
      'packages/lili_pdf/rust/src/lib.rs',
    ]) {
      completa(f, File(f).readAsStringSync());
    }
  });

  test('una función va entera y con sus comentarios; una rama larga, aparte', () {
    final p = Piezas.de('a.py', _py());
    final busca = p.singleWhere((x) => x.texto.contains('def busca'));
    expect(busca.texto, allOf(contains('# Suma con la tabla.'), contains('return TABLA[clave]')));
    final rama = p.singleWhere((x) => x.texto.contains('tipo == 13'));
    expect(rama.dentro.join(' '), allOf(contains('class Caja'), contains('def mete')));
    expect(rama.texto, isNot(contains('class Caja')));
  });

  group('elegir', () {
    test('lo que el encargo nombra va primero', () {
      expect(Piezas.ordenar('relleno_17 da mal la suma', {'a.py': _py()}).first.texto, contains('def relleno_17'));
      expect(Piezas.ordenar('Con tipo 13, mete() cuenta mal', {'a.py': _py()}).take(3).map((p) => p.texto).join(),
          contains('def mete'));
    });

    test('lo que se ejecuta pesa, y llega a las tablas que usa', () {
      final calor = {'a.py': {'return TABLA[clave]': 1.0}};
      final l = Piezas.ordenar('La letra zeta no funciona', {'a.py': _py()}, calor: calor);
      expect([for (final p in l.take(2)) p.texto].join(), allOf(contains('def busca'), contains('TABLA = {')));
    });
  });

  group('poner', () {
    const s = 'class A:\n    def f(self):\n        x = 1\n        return x\n\n    def g(self):\n        return 2\n';
    Pieza pieza(int a, int b) => Pieza('a.py', a, b, s, const []);

    test('sin sangría se la pone', () {
      expect(Piezas.poner(pieza(1, 4), 'def f(self):\n    x = 5\n    return x'),
          s.replaceFirst('x = 1', 'x = 5'));
    });
    test('si solo la ha perdido la primera línea, solo esa', () {
      expect(Piezas.poner(pieza(1, 4), 'def f(self):\n        x = 5\n        return x'),
          s.replaceFirst('x = 1', 'x = 5'));
    });
    test('las líneas de alrededor que copia de más no se repiten', () {
      expect(Piezas.poner(pieza(2, 4), '    def f(self):\n        x = 5\n        return x\n\n    def g(self):'),
          s.replaceFirst('x = 1', 'x = 5'));
    });
    test('los saltos entre funciones se conservan', () {
      expect(Piezas.poner(pieza(1, 5), '    def f(self):\n        return 9'),
          'class A:\n    def f(self):\n        return 9\n\n    def g(self):\n        return 2\n');
    });
    test('no se lleva la línea que abre un bloque que se queda', () {
      const t = 'x = f(a)\nif x:\n    g()\nfin()\n';
      expect(Piezas.poner(const Pieza('a.py', 0, 2, t, []), 'x = f(b)'), t.replaceFirst('f(a)', 'f(b)'));
      expect(Piezas.poner(const Pieza('a.py', 0, 2, t, []), 'if f(b):'), 'if f(b):\n    g()\nfin()\n');
      expect(Piezas.poner(const Pieza('a.py', 1, 3, t, []), ''), 'x = f(a)\nfin()\n');
    });
    test('el final que se deja sin copiar vuelve; el cierre de más se va', () {
      const t = 'func f() int {\n\tunidad := x[3]\n\n\tbase := g("{")\n\treturn base\n}\n';
      const p = Pieza('a.go', 1, 6, t, []);
      expect(Piezas.poner(p, '\tunidad := x[3]\n\n\tif unidad == "q" {\n\t\tm = 1\n\t}'),
          'func f() int {\n\tunidad := x[3]\n\n\tif unidad == "q" {\n\t\tm = 1\n\t}\n\n\tbase := g("{")\n\treturn base\n}\n');
      expect(Piezas.poner(const Pieza('a.go', 4, 5, t, []), '\treturn base + 1\n}'),
          t.replaceFirst('return base', 'return base + 1'));
    });
    test('vacía borra la pieza', () => expect(Piezas.poner(pieza(5, 8), ''), isNot(contains('def g'))));
  });

  test('las llamadas del encargo, solo con datos escritos', () {
    expect(Traza.llamadas("parse('{:ti}', '2023(a)') da 1 y f(x) no, ni g(h('a')), ni __import__('os').system('x')"),
        ["parse('{:ti}', '2023(a)')", "h('a')", "__import__('os')"]);
    expect(Traza.llamadas("suma(1, b=-2.5) y nada()"), ['suma(1, b=-2.5)']);
  });

  test('la ejecución señala la línea', () async {
    final d = Directory.systemTemp.createTempSync('traza');
    addTearDown(() => d.deleteSync(recursive: true));
    final codigo = {
      'src/caja.py': 'def suma(a, b):\n    c = a + b\n    return c\n\ndef resta(a, b):\n    c = a - b\n    return c\n',
      'tests/test_caja.py': 'import unittest\nfrom caja import suma, resta\n'
          'class T(unittest.TestCase):\n'
          '    def test_suma(self):\n        self.assertEqual(suma(1, 2), 3)\n'
          '    def test_resta(self):\n        self.assertEqual(resta(3, 2), 1)\n',
    };
    for (final e in {...codigo, 'g.py': Traza.guion('resta(5, 9) da 4 y debe dar -4')}.entries) {
      File('${d.path}/${e.key}')..createSync(recursive: true)..writeAsStringSync(e.value);
    }
    final r = await Process.run('python3', ['-B', 'g.py'], workingDirectory: d.path, stdoutEncoding: utf8);
    final t = Traza.leer('${r.stdout}', (n) => codigo[n])!, m = t.calor;
    expect(m['src/caja.py']!['c = a - b'], 1);
    expect(m['src/caja.py']!['c = a + b'] ?? 0, lessThan(1));
    expect(Traza.leer('sin nada', (_) => null), isNull);
    expect(t.dan, ['resta(5, 9) → -4']);
  }, skip: Process.runSync('sh', ['-c', 'command -v python3']).exitCode == 0 ? null : 'necesita Python');
}
