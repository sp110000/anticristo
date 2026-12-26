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

  for (final (nombre, version) in [('jest', '29'), ('jest', '30'), ('mocha', '11')]) {
    test('$nombre $version, sin tocar node_modules', () async {
      void escribe(String n, String t) => (File('${dir.path}\\$n')..parent.createSync(recursive: true)).writeAsStringSync(t);
      escribe('package.json', '{"name":"ejemplo","version":"1.0.0"}');
      final baja = await Process.run('npm.cmd', ['install', '--no-audit', '--no-fund', '-D', '$nombre@$version'],
          workingDirectory: dir.path, runInShell: true);
      expect(baja.exitCode, 0, reason: '${baja.stderr}');
      escribe('suma.js', 'module.exports = (a, b) => a - b;\n');
      escribe('test/suma.test.js', "const suma = require('../suma');\nconst fs = require('fs'), path = require('path');\n"
          "it('suma', () => { require('assert').equal(suma(1, 2), 3); });\n"
          // La copia no se puede cambiar, ni la de la persona leer.
          "it('sin permiso', () => {\n"
          "  const m = path.dirname(require.resolve('$nombre/package.json'));\n"
          "  require('assert').throws(() => fs.writeFileSync(path.join(m, 'x.js'), ''));\n"
          "  require('assert').throws(() => fs.readFileSync(${_js('${dir.path}\\package.json')}));\n});\n"
          "it('otro programa', () => {\n"
          "  require('assert').throws(() => require('child_process').execSync('dir'), /otros programas/);\n});\n");
      final antes = (await Process.run('icacls', ['${dir.path}\\node_modules'])).stdout;
      final r = await LocalRepo.open(dir.path);
      expect(r.suite, nombre, reason: r.avisos.join());
      final mal = await r.test();
      expect(mal.passed, isFalse);
      expect(mal.output, contains('suma'));
      expect(mal.output, matches(RegExp('1 fail(ed|ing)')), reason: mal.output);
      r.files.updateCopy('suma.js', r.original('suma.js').replaceFirst('a - b', 'a + b'), r.original('suma.js'));
      final reloj = Stopwatch()..start();
      final bien = await r.test();
      expect(bien.passed, isTrue, reason: bien.output);
      printOnFailure('${reloj.elapsed}');
      expect((await Process.run('icacls', ['${dir.path}\\node_modules'])).stdout, antes);
    }, skip: node == null ? 'requiere Node en Archivos de programa' : false,
        timeout: const Timeout(Duration(minutes: 5)));
  }

  test('Go, con una dependencia ya descargada', () async {
    void escribe(String n, String t) => File('${dir.path}\\$n').writeAsStringSync(t);
    escribe('suma.go', 'package suma\n\nimport "github.com/google/go-cmp/cmp"\n\n'
        'func Suma(a, b int) int { return a - b }\n\n'
        'func Igual(a, b []int) bool { return cmp.Equal(a, b) }\n');
    escribe('suma_test.go', 'package suma\n\nimport "testing"\n\nfunc TestSuma(t *testing.T) {\n'
        '\tif Suma(1, 2) != 3 || !Igual([]int{1}, []int{1}) {\n\t\tt.Fatal("suma")\n\t}\n}\n');
    escribe('go.mod', 'module ejemplo\n\ngo 1.21\n\nrequire github.com/google/go-cmp v0.6.0\n');
    final baja = await Process.run(AislamientoWindows.go!, ['mod', 'tidy'], workingDirectory: dir.path);
    expect(baja.exitCode, 0, reason: '${baja.stderr}');
    final r = await LocalRepo.open(dir.path);
    expect(r.suite, 'go test');
    final mal = await r.test();
    expect(mal.passed, isFalse);
    expect(mal.output, contains('TestSuma'));
    r.files.updateCopy('suma.go', r.original('suma.go').replaceFirst('a - b', 'a + b'), r.original('suma.go'));
    final bien = await r.test();
    expect(bien.passed, isTrue, reason: bien.output);
  }, skip: AislamientoWindows.go == null ? 'requiere Go en Archivos de programa' : false,
      timeout: const Timeout(Duration(minutes: 8)));

  test('TypeScript sin compilar', () async {
    File('${dir.path}\\suma.ts').writeAsStringSync('export const suma = (a: number, b: number): number => a - b;\n');
    File('${dir.path}\\suma.test.ts').writeAsStringSync("import test from 'node:test';\n"
        "import assert from 'node:assert/strict';\nimport { suma } from './suma.ts';\n"
        "test('suma', () => assert.equal(suma(1, 2), 3));\n");
    File('${dir.path}\\package.json').writeAsStringSync('{"type":"module"}');
    final r = await LocalRepo.open(dir.path);
    expect(r.canTest, isTrue, reason: r.avisos.join());
    expect((await r.test()).passed, isFalse);
    r.files.updateCopy('suma.ts', r.original('suma.ts').replaceFirst('a - b', 'a + b'), r.original('suma.ts'));
    final bien = await r.test();
    expect(bien.passed, isTrue, reason: bien.output);
  }, skip: node == null ? 'requiere Node en Archivos de programa' : false);
}

String _js(String s) => "'${s.replaceAll(r'\', r'\\')}'";
