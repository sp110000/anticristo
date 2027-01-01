// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// El ejemplo del encargo en un proyecto de Python con pytest y el código en «src/»: se
// probaba como JavaScript y un arreglo bueno salía como malo (medido con hum-metrica).
import 'dart:io';

import 'package:lili/services/code/aislamiento.dart';
import 'package:lili/services/code/casos.dart';
import 'package:lili/services/code/ejemplo_persona.dart';
import 'package:lili/services/code/repository.dart';
import 'package:test/test.dart';

void main() {
  test('un ejemplo se cumple o no según el código, no según la herramienta', () async {
    final dir = Directory.systemTemp.createTempSync('ejemplo-');
    addTearDown(() => dir.deleteSync(recursive: true));
    void escribe(String n, String t) => (File('${dir.path}/$n')..parent.createSync(recursive: true)).writeAsStringSync(t);
    escribe('src/cosas/__init__.py', 'from cosas.numeros import doble\n');
    escribe('src/cosas/numeros.py', 'def doble(n):\n    return n + 2\n');
    escribe('tests/test_numeros.py', 'import cosas\n\n\ndef test_dos():\n    assert cosas.doble(2) == 4\n');
    final r = await LocalRepo.open(dir.path);
    final casos = Casos.delEncargo('doble(5) debe dar 10');
    final mal = await EjemploPersona.ejecutar(r, casos);
    expect(mal.ejecutado, isTrue);
    expect(mal.pasa, isFalse);
    expect(mal.detalle, contains('7 != 10'));
    r.files.updateCopy('src/cosas/numeros.py', 'def doble(n):\n    return n * 2\n', r.original('src/cosas/numeros.py'));
    final bien = await EjemploPersona.ejecutar(r, casos);
    expect(bien.pasa, isTrue, reason: bien.detalle);
    expect(bien.antesFallaba, isTrue);
  }, skip: Aislamiento.disponible ? false : 'requiere Bubblewrap');
}
