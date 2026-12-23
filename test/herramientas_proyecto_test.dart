import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:vierordt/services/code/filtro_fuentes.dart';
import 'package:vierordt/services/code/herramientas_proyecto.dart';
import 'package:vierordt/services/code/repository_io.dart' as repo;

/// Proyectos reales y pequeños por lenguaje: el correcto pasa, el roto falla y
/// la carpeta original no cambia.
void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('herr'));
  tearDown(() => dir.deleteSync(recursive: true));

  void escribe(Map<String, String> f) => f.forEach((n, t) =>
      File(p.join(dir.path, n))..createSync(recursive: true)..writeAsStringSync(t));
  List<String> arbol() => [
        for (final e in dir.listSync(recursive: true))
          '${p.relative(e.path, from: dir.path)}:${e is File ? e.readAsStringSync() : ''}'
      ]..sort();

  final aislado = Platform.environment['ANTICRISTO_BWRAP_TEST'] == '1';

  void lenguaje(String nombre, String fuente, String bien, String mal,
      Map<String, String> archivos) {
    test(nombre, () async {
      escribe(archivos);
      final h = HerramientasProyecto(dir.path)..detectar(archivos.keys);
      if (h.lista.isEmpty) return markTestSkipped('${h.faltan}');
      expect(h.lista.single.nombre, nombre);
      final antes = arbol();
      final ok = await (await repo.open(dir.path)).test();
      expect(ok.passed, isTrue, reason: ok.output);
      expect(arbol(), antes);
      escribe({fuente: archivos[fuente]!.replaceFirst(bien, mal)});
      final ko = await (await repo.open(dir.path)).test();
      expect(ko.passed, isFalse, reason: ko.output);
    },
        skip: aislado ? false : 'define ANTICRISTO_BWRAP_TEST=1',
        timeout: const Timeout(Duration(minutes: 4)));
  }

  lenguaje('pytest', 'suma.py', 'a + b', 'a - b', {
    'suma.py': 'def suma(a, b):\n    return a + b\n',
    'tests/test_suma.py':
        'from suma import suma\n\ndef test_suma():\n    assert suma(1, 2) == 3\n',
  });
  lenguaje('go test', 'suma.go', 'a + b', 'a - b', {
    'go.mod': 'module ej\n\ngo 1.21\n',
    'suma.go': 'package ej\n\nfunc Suma(a, b int) int { return a + b }\n',
    'suma_test.go': 'package ej\n\nimport "testing"\n\nfunc TestSuma(t *testing.T) {\n'
        '\tif Suma(1, 2) != 3 {\n\t\tt.Fatal("mal")\n\t}\n}\n',
  });
  lenguaje('cargo test', 'src/lib.rs', 'a + b', 'a - b', {
    'Cargo.toml': '[package]\nname = "ej"\nversion = "0.1.0"\nedition = "2021"\n',
    'src/lib.rs': 'pub fn suma(a: i32, b: i32) -> i32 { a + b }\n',
    'tests/suma.rs': '#[test]\nfn suma() { assert_eq!(ej::suma(1, 2), 3); }\n',
  });
  lenguaje('minitest', 'lib/suma.rb', 'a + b', 'a - b', {
    'lib/suma.rb': 'def suma(a, b) = a + b\n',
    'test/suma_test.rb': "require 'minitest/autorun'\nrequire 'suma'\n"
        'class SumaTest < Minitest::Test\n  def test_suma\n    assert_equal 3, suma(1, 2)\n  end\nend\n',
  });
  lenguaje('make test', 'dato.txt', 'tres', 'dos', {
    'dato.txt': 'tres\n',
    'main.c': 'int main(void) { return 0; }\n',
    'Makefile': 'test:\n\tgrep -q tres dato.txt\n',
  });

  test('no ejecuta el Python del proyecto ni monta enlaces', () {
    final testigo = p.join(dir.path, 'ejecutado');
    escribe({
      'test_x.py': 'def test_x():\n    assert True\n',
      '.venv/bin/python': '#!/bin/sh\ntouch $testigo\n',
      'package.json': '{"devDependencies":{"jest":"1"}}',
    });
    Process.runSync('chmod', ['+x', '${dir.path}/.venv/bin/python']);
    final fuera = Directory.systemTemp.createTempSync('fuera');
    addTearDown(() => fuera.deleteSync(recursive: true));
    File('${fuera.path}/jest/bin/jest.js').createSync(recursive: true);
    Link('${dir.path}/node_modules').createSync(fuera.path);
    final h = HerramientasProyecto(dir.path)..detectar(['test_x.py']);
    expect(File(testigo).existsSync(), isFalse);
    expect(h.lista.where((x) => x.nombre == 'jest'), isEmpty);
    expect(h.lista.expand((x) => x.montajes.keys).where((m) => m.contains('.venv')), isEmpty);
  });

  test('lo auxiliar nunca incluye credenciales', () {
    final f = FiltroFuentes();
    expect(f.auxiliar('datos/foto.png'), isTrue);
    for (final s in ['.env', '.env.local', '.npmrc', 'a/.netrc', 'id_rsa', 'x/clave.pem']) {
      expect(f.auxiliar(s), isFalse, reason: s);
    }
  });
}
