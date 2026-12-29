// Git local de Intelligence Code: commits con archivos nuevos, mensaje y ramas.
import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/aislamiento.dart';
import 'package:vierordt/services/code/git_local.dart';

void main() {
  if (!Aislamiento.disponible) return;
  late Directory dir;
  Future<String> git(List<String> a) async {
    final r = await Process.run('git', a, workingDirectory: dir.path);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    return '${r.stdout}'.trim();
  }

  setUp(() async {
    final tmp = await Directory.systemTemp.createTemp('code-git-');
    dir = Directory(tmp.resolveSymbolicLinksSync());
    await git(['init', '-b', 'main']);
    await git(['config', 'user.email', 'test@example.invalid']);
    await git(['config', 'user.name', 'Fixture']);
    File('${dir.path}/a.txt').writeAsStringSync('uno\n');
    await git(['add', '.']);
    await git(['commit', '-m', 'base']);
  });
  tearDown(() => dir.delete(recursive: true));

  test('confirma archivos nuevos y modificados, y nada más', () async {
    final g = (await GitLocal.detect(dir.path))!;
    File('${dir.path}/a.txt').writeAsStringSync('dos\n');
    File('${dir.path}/nueva/b.txt')
      ..createSync(recursive: true)
      ..writeAsStringSync('b\n');
    File('${dir.path}/ajeno.txt').writeAsStringSync('no es de la tarea\n');
    final d = await g.diff(['a.txt', 'nueva/b.txt']);
    expect(d, contains('+dos'));
    expect(d, contains('+++ b/nueva/b.txt'));
    await g.commit({'a.txt': 'dos\n', 'nueva/b.txt': 'b\n'},
        mensaje: '--amend\nsegunda línea');
    expect(await git(['log', '--format=%s']), '--amend segunda línea\nbase');
    expect(await git(['show', '--name-only', '--format=', 'HEAD']),
        'a.txt\nnueva/b.txt');
    expect(await git(['status', '--porcelain']), '?? ajeno.txt');

    // Otro commit sin volver a abrir el proyecto.
    File('${dir.path}/a.txt').writeAsStringSync('tres\n');
    await g.commit({'a.txt': 'tres\n'}, mensaje: 'tercero');
    expect(await git(['log', '-1', '--format=%s']), 'tercero');
  });

  test('un commit que falla deja el índice como estaba', () async {
    final g = (await GitLocal.detect(dir.path))!;
    File('${dir.path}/.git/hooks/pre-commit')
      ..createSync(recursive: true)
      ..writeAsStringSync('#!/bin/sh\nexit 1\n');
    await Process.run('chmod', ['+x', '${dir.path}/.git/hooks/pre-commit']);
    File('${dir.path}/b.txt').writeAsStringSync('b\n');
    await expectLater(g.commit({'b.txt': 'b\n'}, mensaje: 'x'), throwsStateError);
    expect(await git(['status', '--porcelain']), '?? b.txt');
  });

  test('worktree aislado parte de HEAD y no altera la carpeta activa', () async {
    final g = (await GitLocal.detect(dir.path))!;
    for (final invalido in ['', '../otro', 'uno dos', 'a;rm', '-x']) {
      await expectLater(g.crearWorktree(invalido), throwsFormatException);
    }
    File('${dir.path}/a.txt').writeAsStringSync('sin confirmar');
    final ruta = await g.crearWorktree('prueba');
    expect(File('$ruta/a.txt').readAsStringSync(), 'uno\n');
    expect(await git(['-C', ruta, 'rev-parse', 'HEAD']), g.head);
    expect(await g.rama(), 'main');
    expect(File('${dir.path}/a.txt').readAsStringSync(), 'sin confirmar');
    expect(await g.inspect('worktree list'), contains('detached'));
    expect(await g.inspect('branches'), contains('main'));
  });

  test('crea ramas con nombre válido', () async {
    final g = (await GitLocal.detect(dir.path))!;
    expect(await g.rama(), 'main');
    await g.crearRama('tarea/búsqueda-1');
    expect(await g.rama(), 'tarea/búsqueda-1');
    for (final malo in ['-f', 'a b', 'a..b', '', 'main', 'x.lock', '@{1}']) {
      await expectLater(g.crearRama(malo), throwsA(anything), reason: malo);
    }
  });
}
