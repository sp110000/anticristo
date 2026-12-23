import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/repository.dart';
import 'package:vierordt/services/code/repository_io.dart' as io;

void main() {
  if (!LocalRepo.supported) return;
  test('selección de carpeta de escritorio sin modificar fuentes', () async {
    final dir = await Directory.systemTemp.createTemp('project-test-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/a.py')..writeAsStringSync('a=1');
    final repo = await LocalRepo.open(dir.path);
    expect(repo.canTest, isFalse);
    expect(repo.files.contents('a.py'), 'a=1');
    await expectLater(repo.save(), throwsA(isA<UnsupportedError>()));
    expect(file.readAsStringSync(), 'a=1');
    if (Platform.isLinux) {
      addTearDown(repo.forget);
      for (var i = 0; i < 6; i++) {
        await repo.remember('tarea $i');
      }
      final other = await LocalRepo.open(dir.path);
      final rows = (await other.recall()).split('\n');
      expect(rows.length,5);
      expect(rows.first,'tarea 5');
      await other.forget();
      expect(await repo.recall(), isEmpty);
    }
  });

  if (!Platform.isLinux) return;
  test('proyecto Dart sin SDK en el PATH: se abre en modo copias', () async {
    final dir = await Directory.systemTemp.createTemp('sin-sdk-');
    addTearDown(() => dir.delete(recursive: true));
    File('${dir.path}/pubspec.yaml').writeAsStringSync('name: x');
    Directory('${dir.path}/test').createSync();
    Directory('${dir.path}/lib').createSync();
    File('${dir.path}/lib/a.dart').writeAsStringSync('const n = 1;');
    final repo = await io.open(dir.path,
        entorno: {'HOME': '/nonexistent', 'PATH': '/nonexistent'});
    expect(repo.files.names, contains('lib/a.dart'));
    expect(repo.canTest, isFalse);
    expect(repo.avisos.single, contains('SDK'));
    await expectLater(repo.save(), throwsUnsupportedError);
  });

  // Con Bubblewrap falla `rev-parse HEAD`; sin él, no arranca Git. En los dos
  // casos el proyecto se abre sin sesión de Git.
  test('repositorio Git sin commits: se abre sin Git y con aviso', () async {
    final dir = await Directory.systemTemp.createTemp('sin-commits-');
    addTearDown(() => dir.delete(recursive: true));
    await Process.run('git', ['init', dir.path]);
    File('${dir.path}/a.py').writeAsStringSync('a = 1');
    final repo = await LocalRepo.open(dir.path);
    expect(repo.git, isNull);
    expect(repo.files.names, ['a.py']);
    expect(repo.avisos.single, contains('Git no disponible'));
  });
}
