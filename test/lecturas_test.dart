// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'package:flutter_test/flutter_test.dart';
import 'package:lili/services/code/lecturas.dart';

void main() {
  String go(String c) => 'package e\n\ntype I struct {\n\tInicio, Fin int\n}\n\n'
      'func (a I) Solapa(b I) bool {\n\treturn $c\n}\n\n'
      'func (a I) Duracion() int {\n\treturn a.Fin - a.Inicio\n}\n';
  const antes = 'a.Inicio < b.Fin || b.Inicio < a.Fin';

  test('la mitad de una condición que ya no está', () {
    expect(Lecturas.perdidas(go(antes), go('a.Fin > b.Inicio'), 'i.go'),
        {'Solapa': ['a.Inicio', 'b.Fin']});
  });

  test('lo mismo escrito de otra forma no pierde nada', () {
    for (final c in [
      'a.Inicio < b.Fin && b.Inicio < a.Fin',
      '!(a.Fin <= b.Inicio || b.Fin <= a.Inicio)',
      'solapan(a, b)',
      'max(a.Inicio, b.Inicio) < min(a.Fin, b.Fin)',
    ]) {
      expect(Lecturas.perdidas(go(antes), go(c), 'i.go'), isEmpty, reason: c);
    }
  });

  test('en los demás lenguajes', () {
    expect(Lecturas.perdidas('function f(p) {\n  return p.base + p.iva;\n}\n',
        'function f(p) {\n  return p.base * 2;\n}\n', 'a.js'), {'f': ['p.iva']});
    expect(Lecturas.perdidas('def f(self, otro):\n    return self.a < otro.b\n',
        'def f(self, otro):\n    return self.a < 3\n', 'a.py'), {'f': ['otro.b']});
    expect(Lecturas.perdidas('int f(Par p) {\n  return p.x + p.y;\n}\n',
        'int f(Par p) {\n  return p.x;\n}\n', 'a.dart'), {'f': ['p.y']});
  });

  test('ante la duda no dice nada', () {
    const js = 'function f(p) {\n  return p.base + p.iva;\n}\n';
    for (final c in [
      'function f(p) {\n  const { base, iva } = p;\n  return base + iva;\n}\n', // desmontado
      'function f(q) {\n  return q.base;\n}\n', // otro nombre
      'function f(p) {\n  return total(p);\n}\n',
    ]) {
      expect(Lecturas.perdidas(js, c, 'a.js'), isEmpty, reason: c);
    }
    expect(Lecturas.perdidas('function f(l) {\n  return l.length;\n}\n',
        'function f(l) {\n  return l.reduce((a) => a + 1, 0);\n}\n', 'a.js'), isEmpty);
    // Un comentario o un texto no leen nada.
    expect(Lecturas.perdidas('function f(p) {\n  // p.iva\n  return p.base;\n}\n',
        'function f(p) {\n  return p.base + 1;\n}\n', 'a.js'), isEmpty);
  });
}
