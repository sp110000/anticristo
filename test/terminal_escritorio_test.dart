// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

// La terminal ya compilada ejecuta las pruebas de un proyecto (CI: desktop-code.yml).
import 'dart:io';

import 'package:test/test.dart';

void main() {
  final cli = Platform.environment['LILI_CLI'];
  test('lili-code test: pasa, falla y no cambia el proyecto', () async {
    final dir = Directory.systemTemp.createTempSync('terminal-');
    try {
      Directory('${dir.path}/tests').createSync();
      final f = File('${dir.path}/suma.py')..writeAsStringSync('def suma(a, b):\n    return a + b\n');
      File('${dir.path}/tests/test_suma.py').writeAsStringSync(
          'import unittest\nfrom suma import suma\nclass T(unittest.TestCase):\n'
          '    def test_a(self):\n        self.assertEqual(suma(1, 2), 3)\n');
      Future<ProcessResult> corre(List<String> args) => Process.run(cli!, args, workingDirectory: dir.path);
      final bien = await corre(['test']);
      expect(bien.exitCode, 0, reason: '${bien.stdout}${bien.stderr}');
      f.writeAsStringSync('def suma(a, b):\n    return a - b\n');
      final mal = await corre(['test']);
      expect(mal.exitCode, 1, reason: '${mal.stdout}${mal.stderr}');
      expect('${mal.stdout}${mal.stderr}', contains('-1 != 3'));
      // La memoria del proyecto: en Windows no hay HOME.
      for (final a in [['memoria', 'decide', 'usar euros'], ['memoria'], ['memoria', 'borrar']]) {
        final m = await corre(a);
        expect(m.exitCode, 0, reason: '$a ${m.stdout}${m.stderr}');
        if (a.length == 1) expect('${m.stdout}${m.stderr}', contains('usar euros'));
      }
      expect(dir.listSync().map((e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last).toSet(), {'suma.py', 'tests'});
    } finally {
      dir.deleteSync(recursive: true);
    }
  }, skip: cli == null ? 'define LILI_CLI' : false, timeout: const Timeout(Duration(minutes: 2)));
}
