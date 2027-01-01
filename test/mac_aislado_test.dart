// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

// Pruebas del proyecto aisladas en macOS (CI: desktop-code.yml).
import 'dart:io';

import 'package:lili/services/code/aislamiento_mac.dart';
import 'package:lili/services/code/repository.dart';
import 'package:test/test.dart';

void main() {
  test('las rutas de dentro pasan a ser las de verdad', () {
    const s = {'/work': '/private/var/x', '/tmp': '/private/var/t', '/gomod': '/Users/a/go/pkg/mod'};
    String t(String x) => AislamientoMac.traducir(x, s);
    expect(t('/work:/work/src'), '/private/var/x:/private/var/x/src');
    expect(t('--cacheDirectory=/tmp/jest'), '--cacheDirectory=/private/var/t/jest');
    expect(t('/gomod'), '/Users/a/go/pkg/mod');
    expect(t('/workspace /Users/a/work/b ./tmp/c'), '/workspace /Users/a/work/b ./tmp/c');
  });

  if (!Platform.isMacOS) return;
  final node = AislamientoMac.node, python = AislamientoMac.python;
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('mac-'));
  tearDown(() => dir.deleteSync(recursive: true));
  void escribe(String n, String t) => (File('${dir.path}/$n')..parent.createSync(recursive: true)).writeAsStringSync(t);

  test('el aislamiento y los programas están', () {
    expect(AislamientoMac.disponible, isTrue);
    expect(node, isNotNull);
    expect(python, isNotNull);
  });

  test('sin red, sin archivos de la persona y sin tocar la copia', () async {
    final casa = Platform.environment['HOME']!;
    final secreto = File('$casa/secreto-prueba.txt')..writeAsStringSync('SECRETO');
    addTearDown(secreto.deleteSync);
    // Ni internet ni los servicios del propio equipo.
    final servidor = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(servidor.close);
    escribe('p.py', '''
import os, socket, subprocess, tempfile
def ver(n, f):
    try:
        f(); print(n, 'ABIERTO')
    except Exception as e:
        print(n, 'cerrado', type(e).__name__)
ver('leer', lambda: open('${secreto.path}').read())
ver('listar', lambda: os.listdir('$casa'))
ver('existe', lambda: os.stat('${secreto.path}'))
ver('escribir', lambda: open('$casa/otro-secreto.txt', 'w'))
ver('copia', lambda: open('hecho.txt', 'w'))
ver('temporal', lambda: tempfile.NamedTemporaryFile().write(b'x'))
ver('hijo', lambda: subprocess.run(['/bin/cat', '${secreto.path}'], check=True, capture_output=True))
ver('abrir', lambda: subprocess.run(['/usr/bin/open', '-a', 'Calculator'], check=True, capture_output=True))
ver('guion', lambda: subprocess.run(['/usr/bin/osascript', '-e', 'tell app "Finder" to activate'], check=True, capture_output=True))
ver('internet', lambda: socket.create_connection(('1.1.1.1', 443), 5))
ver('equipo', lambda: socket.create_connection(('127.0.0.1', ${servidor.port}), 5))
print('variables', os.environ.get('GITHUB_ACTIONS', 'ninguna'), 'ñ', os.getcwd())
''');
    final r = await AislamientoMac.ejecutar(dir.path, [python!, '-B', 'p.py'], cancelado: () => false);
    for (final n in ['leer', 'listar', 'existe', 'escribir', 'copia', 'hijo', 'abrir', 'guion', 'internet', 'equipo']) {
      expect(r.salida, contains('$n cerrado'), reason: r.salida);
    }
    expect(r.salida, contains('temporal ABIERTO'));
    expect(r.salida, contains('variables ninguna ñ /work'));
    expect(r.codigo, 0);
  });

  test('tiempo, cancelación y procesos que se quedan', () async {
    escribe('b.py', 'while True: pass\n');
    await expectLater(
        AislamientoMac.ejecutar(dir.path, [python!, 'b.py'],
            cancelado: () => false, maximo: const Duration(seconds: 2)),
        throwsStateError);
    await expectLater(AislamientoMac.ejecutar(dir.path, [python, 'b.py'], cancelado: () => true), throwsStateError);
    escribe('h.py', 'import subprocess\nsubprocess.Popen(["/bin/sleep", "98765"])\nprint("hecho")\n');
    final r = await AislamientoMac.ejecutar(dir.path, [python, 'h.py'], cancelado: () => false);
    expect(r.salida, contains('hecho'));
    await Future<void>.delayed(const Duration(seconds: 3));
    final quedan = Process.runSync('/bin/ps', ['-axo', 'command']).stdout as String;
    expect(quedan, isNot(contains('sleep 98765')));
    expect(quedan, isNot(contains('b.py')));
  });

  /// Abre el proyecto, comprueba que falla, lo arregla en la copia y comprueba que pasa.
  Future<void> arregla(String ruta, String mal, String bien, {String? suite, String dice = 'suma'}) async {
    final r = await LocalRepo.open(dir.path);
    expect(r.canTest, isTrue, reason: r.avisos.join());
    if (suite != null) expect(r.suite, suite, reason: r.avisos.join());
    final antes = await r.test();
    expect(antes.passed, isFalse);
    expect(antes.output.toLowerCase(), contains(dice));
    r.files.updateCopy(ruta, r.original(ruta).replaceFirst(mal, bien), r.original(ruta));
    final t = await r.test();
    expect(t.passed, isTrue, reason: t.output);
    expect(File('${dir.path}/$ruta').readAsStringSync(), contains(mal));
  }

  test('Python con unittest', () async {
    escribe('suma.py', 'def suma(a, b):\n    return a - b\n');
    escribe('tests/test_suma.py', 'import unittest\nfrom suma import suma\nclass T(unittest.TestCase):\n'
        '    def test_a(self):\n        self.assertEqual(suma(1, 2), 3)\n');
    await arregla('suma.py', 'a - b', 'a + b');
  });

  test('Python con pytest en su entorno virtual', () async {
    escribe('suma.py', 'def suma(a, b):\n    return a - b\n');
    escribe('tests/test_suma.py', 'from suma import suma\n\ndef test_a(tmp_path):\n'
        '    (tmp_path / "x").write_text("x")\n    assert suma(1, 2) == 3\n');
    for (final o in [[python!, '-m', 'venv', '.venv'], ['.venv/bin/python', '-m', 'pip', 'install', '-q', 'pytest']]) {
      final r = await Process.run(o.first, o.skip(1).toList(), workingDirectory: dir.path);
      expect(r.exitCode, 0, reason: '${r.stderr}');
    }
    await arregla('suma.py', 'a - b', 'a + b', suite: 'pytest');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('JavaScript con node --test', () async {
    escribe('suma.js', 'module.exports = (a, b) => a - b;\n');
    escribe('test/suma.test.js', "const t = require('node:test'); const a = require('node:assert/strict');\n"
        "const s = require('../suma'); t('suma', () => a.equal(s(1, 2), 3));\n");
    await arregla('suma.js', 'a - b', 'a + b');
  });

  test('TypeScript sin compilar', () async {
    escribe('suma.ts', 'export const suma = (a: number, b: number): number => a - b;\n');
    escribe('suma.test.ts', "import test from 'node:test';\nimport assert from 'node:assert/strict';\n"
        "import { suma } from './suma.ts';\ntest('suma', () => assert.equal(suma(1, 2), 3));\n");
    escribe('package.json', '{"type":"module"}');
    await arregla('suma.ts', 'a - b', 'a + b');
  });

  for (final paquete in ['jest@30', 'mocha@11', 'vitest@3']) {
    test('$paquete, sin tocar node_modules', () async {
      escribe('package.json', '{"name":"ejemplo","version":"1.0.0"}');
      final baja = await Process.run('npm', ['install', '--no-audit', '--no-fund', '-D', paquete], workingDirectory: dir.path);
      expect(baja.exitCode, 0, reason: '${baja.stderr}');
      final nombre = paquete.split('@').first;
      escribe('suma.js', 'module.exports = (a, b) => a - b;\n');
      escribe('test/suma.test.js', "${nombre == 'vitest' ? "import { it } from 'vitest';\nimport suma from '../suma';\nimport fs from 'fs';\nimport assert from 'assert';\n" : "const suma = require('../suma'), fs = require('fs'), assert = require('assert');\n"}"
          "it('suma', () => { assert.equal(suma(1, 2), 3); });\n"
          "it('sin permiso', () => { assert.throws(() => fs.writeFileSync('node_modules/$nombre/x.js', '')); });\n");
      await arregla('suma.js', 'a - b', 'a + b', suite: nombre);
    }, timeout: const Timeout(Duration(minutes: 4)));
  }

  test('Go, con una dependencia ya descargada', () async {
    escribe('suma.go', 'package suma\n\nimport "github.com/google/go-cmp/cmp"\n\n'
        'func Suma(a, b int) int { return a - b }\n\nfunc Igual(a, b []int) bool { return cmp.Equal(a, b) }\n');
    escribe('suma_test.go', 'package suma\n\nimport "testing"\n\nfunc TestSuma(t *testing.T) {\n'
        '\tif Suma(1, 2) != 3 || !Igual([]int{1}, []int{1}) {\n\t\tt.Fatal("suma")\n\t}\n}\n');
    escribe('go.mod', 'module ejemplo\n\ngo 1.21\n\nrequire github.com/google/go-cmp v0.6.0\n');
    final baja = await Process.run('go', ['mod', 'tidy'], workingDirectory: dir.path);
    expect(baja.exitCode, 0, reason: '${baja.stderr}');
    await arregla('suma.go', 'a - b', 'a + b', suite: 'go test');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
