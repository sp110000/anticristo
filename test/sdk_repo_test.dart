import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/repository.dart';

void main() {
  if (Platform.environment['ANTICRISTO_BWRAP_TEST'] != '1') return;
  test('Flutter sobre el propio proyecto', () async {
    final repo = await LocalRepo.open(Directory.current.path);
    expect(repo.editable('lib/services/code/code_agent.dart'), isTrue);
    expect(repo.editable('test/local_repo_test.dart'), isFalse);
    final r = await repo.test();
    expect(r.passed, isTrue, reason: r.output);
    // Es la suite entera de la app: en una máquina lenta de la CI ya eran 4 min 55 s.
  }, timeout: const Timeout(Duration(minutes: 9)));

  test('Dart real y commit local, sin tocar otros archivos', () async {
    final dir = await Directory.systemTemp.createTemp('dart-git-');
    addTearDown(() => dir.delete(recursive: true));
    Future<String> git(List<String> args) async {
      final r = await Process.run('git', args, workingDirectory: dir.path);
      expect(r.exitCode, 0, reason: r.stderr.toString());
      return r.stdout.toString().trim();
    }
    await git(['init']);
    await git(['config', 'user.email', 'test@example.invalid']);
    await git(['config', 'user.name', 'Fixture']);
    File('${dir.path}/pubspec.yaml').writeAsStringSync('name: fixture\n');
    Directory('${dir.path}/lib').createSync();
    Directory('${dir.path}/test').createSync();
    File('${dir.path}/lib/a.dart').writeAsStringSync('const n = 1;');
    File('${dir.path}/test/run.dart').writeAsStringSync(
        "import '../lib/a.dart'; void main(){if(n!=2) throw 'bad'; print('TESTS_OK');}");
    await git(['add', '.']);
    await git(['commit', '-m', 'base']);
    final repo = await LocalRepo.open(dir.path);
    expect((await repo.test()).passed, isFalse);
    await repo.files.execute({'tool':'replace','file':'lib/a.dart','old':'1','new':'2'},
        (name, old, next) async => repo.editable(name));
    final r = await repo.test();
    expect(r.passed, isTrue, reason: r.output);
    await repo.save();
    final session = repo.git!;
    expect(await session.diff(['lib/a.dart']), contains('+const n = 2;'));
    expect(await session.inspect('diff'), contains('lib/a.dart'));
    expect(await session.inspect('log'), contains('base'));
    await expectLater(session.inspect('push'), throwsArgumentError);
    final antes = session.head;
    final hash = await session.commit({'lib/a.dart': 'const n = 2;'}, mensaje: 'Corrige n');
    expect(hash, isNot(antes));
    expect(await git(['status', '--porcelain']), isEmpty);
  });
}
