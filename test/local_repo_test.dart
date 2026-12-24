import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/aislamiento.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/repository.dart';

void main() {
  // Guardar en el proyecto exige poder probarlo antes.
  if (!LocalRepo.supported || Platform.isLinux && !Aislamiento.disponible) return;
  late Directory dir;
  late File source;
  late LocalRepo repo;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('repo-test-');
    source = File('${dir.path}/calc.py')..writeAsStringSync('answer = 41\n');
    Directory('${dir.path}/tests').createSync();
    File('${dir.path}/tests/test_calc.py').writeAsStringSync(
        'import unittest, calc\nclass T(unittest.TestCase):\n'
        '    def test_answer(self): self.assertEqual(calc.answer, 42)\n');
    Link('${dir.path}/escape.py').createSync(source.path);
    repo = await LocalRepo.open(dir.path);
  });
  tearDown(() => dir.delete(recursive: true));

  test('ignora enlaces y bloquea cambios externos y edición de tests', () async {
    expect(repo.files.names, isNot(contains('escape.py')));
    expect(repo.editable('tests/test_calc.py'), isFalse);
    await repo.files.execute({'tool':'replace', 'file':'calc.py',
      'old':'41','new':'42'}, (file, old, next) async => repo.editable(file));
    source.writeAsStringSync('answer = 43');
    await expectLater(repo.save(), throwsStateError);
    expect(source.readAsStringSync(), 'answer = 43');
  });

  test('unittest real, fallo, reparación, nueva ejecución y escritura', () async {
    var runs = 0;
    Future<TestResult> fixture() async {
      runs++;
      if (Platform.environment['ANTICRISTO_BWRAP_TEST'] == '1') {
        return repo.test();
      }
      // Only the hard-coded test fixture, never user projects.
      final tmp = await Directory.systemTemp.createTemp('trusted-fixture-');
      try {
        for (final name in repo.files.names) {
          final file = File('${tmp.path}/$name');
          file.parent.createSync(recursive: true);
          file.writeAsStringSync(repo.files.contents(name));
        }
        final r = await Process.run('/usr/bin/python3',
            ['-B', '-m', 'unittest', 'discover', '-s', 'tests'],
            workingDirectory: tmp.path);
        return (passed: r.exitCode == 0, output: r.stderr.toString());
      } finally {
        await tmp.delete(recursive: true);
      }
    }
    final agent = CodeAgent(repo.files, const ContextPolicy(4096), runTests: fixture);
    await agent.run('corrige', generate: (system, input) async {
      expect(input, contains('41 != 42'));
      return '{"tool":"replace","file":"calc.py","old":"41","new":"42"}';
    }, review: (name, old, next) async => repo.editable(name),
        log: (_) {}, cancelled: () => false);
    expect(runs, 2);
    expect(agent.verified, isTrue);
    expect(source.readAsStringSync(), 'answer = 41\n');
    await repo.save();
    expect(source.readAsStringSync(), 'answer = 42\n');
    expect(repo.files.modified, isEmpty);
  });

  test('no acepta un éxito inventado por el modelo', () async {
    final agent = CodeAgent(repo.files, const ContextPolicy(2048),
        runTests: () async => (passed: false, output: 'error'));
    await agent.run('corrige', generate: (_, input) async => '{"final":"OK"}',
        review: (name, old, next) async => false,
        log: (_) {}, cancelled: () => false);
    expect(agent.verified, isFalse);
  });
}
