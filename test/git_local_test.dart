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

  test('crea ramas con nombre válido', () async {
    final g = (await GitLocal.detect(dir.path))!;
    expect(await g.rama(), 'main');
    await g.crearRama('tarea/búsqueda-1');
    expect(await g.rama(), 'tarea/búsqueda-1');
    for (final malo in ['-f', 'a b', 'a..b', '', 'main', 'x.lock', '@{1}']) {
      await expectLater(g.crearRama(malo), throwsA(anything), reason: malo);
    }
  });

  test('un árbol de trabajo (git worktree) también confirma', () async {
    final arbol = Directory('${dir.path}-arbol');
    addTearDown(() => arbol.existsSync() ? arbol.deleteSync(recursive: true) : null);
    await git(['worktree', 'add', '-b', 'otra', arbol.path]);
    final g = (await GitLocal.detect(arbol.path))!;
    expect(await g.rama(), 'otra');
    File('${arbol.path}/a.txt').writeAsStringSync('desde el árbol\n');
    await g.commit({'a.txt': 'desde el árbol\n'}, mensaje: 'en el árbol');
    expect(await git(['log', '-1', '--format=%s', 'otra']), 'en el árbol');
    expect(await git(['log', '-1', '--format=%s', 'main']), 'base');

    // Un proyecto que apunta al Git de otro no llega a él.
    final ajeno = Directory('${dir.path}-ajeno')..createSync();
    addTearDown(() => ajeno.deleteSync(recursive: true));
    for (final t in ['gitdir: ${dir.path}/.git', File('${arbol.path}/.git').readAsStringSync(), 'gitdir: /no/existe']) {
      File('${ajeno.path}/.git').writeAsStringSync(t);
      expect(await GitLocal.detect(ajeno.path), isNull, reason: t);
    }
  });

  test('sin nombre ni correo, dice cómo ponerlos y no deja nada a medias', () async {
    await git(['config', 'user.email', '']);
    final g = (await GitLocal.detect(dir.path))!;
    File('${dir.path}/n.txt').writeAsStringSync('n\n');
    await expectLater(g.commit({'n.txt': 'n\n'}, mensaje: 'x'),
        throwsA(isA<StateError>().having((e) => e.message, 'mensaje', contains('git config --global'))));
    expect(await git(['status', '--porcelain']), '?? n.txt');
  });
}
