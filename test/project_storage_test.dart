import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/repository.dart';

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
}
