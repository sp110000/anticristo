import 'package:test/test.dart';
import 'package:vierordt/services/code/accion_modelo.dart';
import 'package:vierordt/services/code/injerto.dart';

const clase = '''
const x = require('./x');

class Agenda {
  constructor() {
    this.c = [];
  }

  buscar(t) {
    return this.c.filter((c) => c.includes("}" + t));
  }

  listar() {
    return this.c;
  }
}

module.exports = { Agenda };
''';

void main() {
  String? js(String t) => Injerto.aplicar(clase, t, python: false);
  const cuerpo = 'function buscar(t) {\n  const n = t.trim();\n  return n;\n}';

  test('una función suelta ocupa el lugar del método', () {
    final r = js(cuerpo)!;
    expect(r, contains('  buscar(t) {\n    const n = t.trim();\n    return n;\n  }\n\n  listar()'));
    expect(r, contains('constructor() {'));
    expect(r, isNot(contains('function buscar')));
  });

  test('una clase a medias aporta solo sus métodos', () {
    final r = js("const x = require('./x');\nclass Agenda {\n  buscar(t) {\n    return 1;\n  }\n}\nmodule.exports = { Agenda };")!;
    expect(r, contains('    return 1;'));
    expect(r, contains('listar() {'));
  });

  test('con dudas no se toca nada', () {
    expect(js('function otra() {\n  return 1;\n}'), isNull);
    expect(js('borrarTodo();\n$cuerpo'), isNull);
    expect(js('hola'), isNull);
    expect(Injerto.aplicar('$cuerpo\n$cuerpo\n', cuerpo.replaceFirst('n;', '2;'), python: false), isNull);
  });

  test('Python por sangría', () {
    expect(
        Injerto.aplicar('class A:\n    def f(self):\n        return 1\n\n    def g(self):\n        return 2\n',
            'def f(self):\n    x = 3\n\n    return x', python: true),
        'class A:\n    def f(self):\n        x = 3\n\n        return x\n\n    def g(self):\n        return 2\n');
  });

  test('replace con un solo bloque no se come el de la acción siguiente', () {
    final a = AccionModelo.leerTodas('{"tool":"replace","file":"a.js"}\n```\nuno\n```\n'
        '{"tool":"write","file":"b.js"}\n```\ndos\n```\n');
    expect(a[0], {'tool': 'write', 'file': 'a.js', 'content': 'uno\n'});
    expect(a[1]['content'], 'dos\n');
  });
}
