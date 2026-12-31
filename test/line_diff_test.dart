// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:test/test.dart';
import 'package:lili/services/code/line_diff.dart';

void main() {
  test('sin cambios: todo igual', () {
    final d = LineDiff.calcular('a\nb\n', 'a\nb\n');
    expect(d.every((l) => l.op == DiffOp.igual), isTrue);
    expect(LineDiff.resumen(d), (0, 0));
  });

  test('una línea cambiada en medio', () {
    final d = LineDiff.calcular('a\nb\nc\n', 'a\nB\nc\n');
    expect(d.map((l) => '$l'), [' a', '-b', '+B', ' c']);
  });

  test('añadir y quitar líneas', () {
    final d = LineDiff.calcular('uno\ndos\ntres', 'cero\nuno\ntres\ncuatro');
    expect(d.map((l) => '$l'), ['+cero', ' uno', '-dos', ' tres', '+cuatro']);
    expect(LineDiff.resumen(d), (2, 1));
  });

  test('fichero nuevo: todo añadido', () {
    final d = LineDiff.calcular('', 'x\ny');
    expect(d.map((l) => '$l'), ['+x', '+y']);
  });

  test('marca de archivo en la primera línea', () {
    expect(MarcaArchivo.ruta('// archivo: lib/main.dart\nvoid main(){}'),
        'lib/main.dart');
    expect(MarcaArchivo.ruta('# file: app/x.py\nprint(1)'), 'app/x.py');
    expect(MarcaArchivo.ruta('<!-- archivo: web/index.html -->\n<p>'),
        'web/index.html');
    expect(MarcaArchivo.ruta('void main() {}'), isNull);
    expect(MarcaArchivo.sinMarca('// archivo: a.dart\nlinea1\nlinea2'),
        'linea1\nlinea2');
  });

  test('la marca nunca permite salir del proyecto', () {
    expect(MarcaArchivo.ruta('// archivo: ../../etc/passwd'), isNull);
    expect(MarcaArchivo.ruta('// archivo: /etc/passwd'), isNull);
    expect(MarcaArchivo.ruta('// archivo: C:/Windows/x.ini'), isNull);
    expect(MarcaArchivo.ruta(r'// archivo: lib\..\..\x'), isNull);
  });
}
