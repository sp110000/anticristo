// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/ficheros_proyecto_io.dart';

void main() {
  late Directory raiz;
  setUp(() async => raiz = await Directory.systemTemp.createTemp('proy_'));
  tearDown(() => raiz.delete(recursive: true));

  test('actualiza un fichero y guarda copia .lili.bak', () async {
    final f = File('${raiz.path}/lib/a.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('viejo');
    await escribirFicheroProyecto(raiz.path, 'lib/a.dart', 'nuevo');
    expect(f.readAsStringSync(), 'nuevo');
    expect(File('${f.path}.lili.bak').readAsStringSync(), 'viejo');
  });

  test('crea un fichero nuevo con sus carpetas', () async {
    await escribirFicheroProyecto(raiz.path, 'src/nuevo/x.py', 'print(1)');
    expect(await leerFicheroProyecto(raiz.path, 'src/nuevo/x.py'), 'print(1)');
  });

  test('nunca escribe fuera del proyecto', () async {
    expect(() => escribirFicheroProyecto(raiz.path, '../fuera.txt', 'x'),
        throwsArgumentError);
    expect(File('${raiz.parent.path}/fuera.txt').existsSync(), isFalse);
  });
}
