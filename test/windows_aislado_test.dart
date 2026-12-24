// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

// Pruebas del proyecto aisladas en Windows (CI: desktop-code.yml).
import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/aislamiento_windows.dart';
import 'package:vierordt/services/code/repository.dart';

void main() {
  test('comillas de la línea de órdenes', () {
    expect(AislamientoWindows.linea(['a', 'b c', r'd"e', r'f g\', '']),
        r'a "b c" "d\"e" "f g\\" ""');
  });

  if (!Platform.isWindows) return;
  final node = AislamientoWindows.node, python = AislamientoWindows.python;
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('win-'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('sin red, sin archivos de la persona y sin procesos sueltos', () async {
    final secreto = File('${Platform.environment['USERPROFILE']}\\secreto-prueba.txt')
      ..writeAsStringSync('SECRETO');
    addTearDown(secreto.deleteSync);
    File('${dir.path}\\p.js').writeAsStringSync('''
const fs = require('fs');
const ver = (n, f) => { try { f(); console.log(n, 'ABIERTO'); } catch (e) { console.log(n, 'cerrado', e.code); } };
ver('leer', () => fs.readFileSync(${_js(secreto.path)}, 'utf8'));
ver('escribir', () => fs.writeFileSync(${_js('${secreto.path}2')}, 'x'));
ver('propio', () => fs.writeFileSync('hecho.txt', 'x'));
console.log('variables', process.env.GITHUB_ACTIONS || 'ninguna', 'ñ');
const s = require('net').connect(443, '1.1.1.1');
s.on('connect', () => { console.log('red ABIERTO'); process.exit(); });
s.on('error', (e) => { console.log('red cerrado', e.code); process.exit(3); });
''');
    final r = await AislamientoWindows.ejecutar(dir.path, AislamientoWindows.ordenNode(['p.js']), cancelado: () => false);
    expect(r.salida, contains('leer cerrado'));
    expect(r.salida, contains('escribir cerrado'));
    expect(r.salida, contains('propio ABIERTO'));
    expect(r.salida, contains('variables ninguna ñ'));
    expect(r.salida, contains('red cerrado'));
    expect(r.codigo, 3);
  }, skip: node == null ? 'requiere Node en Archivos de programa' : false);

  test('tiempo, cancelación y memoria', () async {
    File('${dir.path}\\b.js').writeAsStringSync('for(;;);');
    await expectLater(
        AislamientoWindows.ejecutar(dir.path, AislamientoWindows.ordenNode(['b.js']),
            cancelado: () => false, maximo: const Duration(seconds: 2)),
        throwsStateError);
    await expectLater(
        AislamientoWindows.ejecutar(dir.path, AislamientoWindows.ordenNode(['b.js']), cancelado: () => true),
        throwsStateError);
    File('${dir.path}\\m.js').writeAsStringSync('const a=[];for(let i=0;i<40;i++)a.push(Buffer.alloc(1<<26,1));console.log("SOBRA")');
    final r = await AislamientoWindows.ejecutar(dir.path, AislamientoWindows.ordenNode(['m.js']),
        cancelado: () => false, memoria: 512 << 20);
    expect(r.codigo, isNot(0));
    expect(r.salida, isNot(contains('SOBRA')));
  }, skip: node == null ? 'requiere Node en Archivos de programa' : false);

  test('un proyecto JavaScript se prueba en su copia', () async {
    Directory('${dir.path}\\test').createSync();
    File('${dir.path}\\suma.js').writeAsStringSync('module.exports = (a, b) => a - b;\n');
    File('${dir.path}\\test\\suma.test.js').writeAsStringSync(
        "const t = require('node:test'); const a = require('node:assert/strict');\n"
        "const s = require('../suma'); t('suma', () => a.equal(s(1, 2), 3));\n");
    final r = await LocalRepo.open(dir.path);
    expect(r.canTest, isTrue);
    final mal = await r.test();
    expect(mal.passed, isFalse);
    expect(mal.output, contains('suma'));
    r.files.updateCopy('suma.js', 'module.exports = (a, b) => a + b;\n', r.original('suma.js'));
    final bien = await r.test();
    expect(bien.passed, isTrue, reason: bien.output);
    expect(File('${dir.path}\\suma.js').readAsStringSync(), contains('a - b'));
  }, skip: node == null ? 'requiere Node en Archivos de programa' : false);

  test('un proyecto Python también', () async {
    Directory('${dir.path}\\tests').createSync();
    File('${dir.path}\\suma.py').writeAsStringSync('def suma(a, b):\n    return a + b\n');
    File('${dir.path}\\tests\\test_suma.py').writeAsStringSync(
        'import unittest\nfrom suma import suma\nclass T(unittest.TestCase):\n'
        '    def test_a(self):\n        self.assertEqual(suma(1, 2), 3)\n');
    final r = await LocalRepo.open(dir.path);
    final t = await r.test();
    expect(t.passed, isTrue, reason: t.output);
  }, skip: python == null ? 'requiere Python en Archivos de programa' : false);
}

String _js(String s) => "'${s.replaceAll(r'\', r'\\')}'";
