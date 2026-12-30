import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/repository.dart';
import 'package:vierordt/services/code/semantica.dart';
import 'package:vierordt/services/code/terminal_proyecto.dart';

void main() {
  if (Platform.environment['ANTICRISTO_BWRAP_TEST'] != '1') return;
  for (final ext in ['py', 'ts']) {
    test('Resolución local de $ext con homónimos, Unicode y copia sin guardar', () async {
      final dir = await Directory.systemTemp.createTemp('consulta-');
      addTearDown(() => dir.delete(recursive: true));
      final py = ext == 'py';
      final original = py ? 'def precio(): return 7\n' : 'export function precio() { return 7; }\n';
      final uso = py ? "print('🌎', a.precio(), b.precio())" : "console.log('🌎', a.precio(), b.precio());";
      final imports = py ? 'import a\nimport b' : "import * as a from './a';\nimport * as b from './b';";
      for (final nombre in ['a', 'b']) {
        await File('${dir.path}/$nombre.$ext').writeAsString(original);
      }
      await File('${dir.path}/uso.$ext').writeAsString('$imports\n$uso\n');
      final repo = await LocalRepo.open(dir.path);
      repo.files.updateCopy('a.$ext', '\n$original', original);
      final col = uso.indexOf('precio') + 1;
      final def = original.indexOf('precio') + 1;
      final r = await TerminalProyecto.consultar(repo, 'definition uso.$ext:3:$col');
      expect(r, contains('a.$ext:2:$def'), reason: r);
      expect(r, isNot(contains('b.$ext:')));
      final refs = await TerminalProyecto.consultar(repo, 'references a.$ext:2:$def');
      expect(refs, contains('uso.$ext:3:$col '), reason: refs);
      expect(refs, isNot(contains('uso.$ext:3:${uso.lastIndexOf("precio") + 1} ')));
      expect(await File('${dir.path}/a.$ext').readAsString(), original);
    });
  }

  test('Flutter sobre el propio proyecto', () async {
    final repo = await LocalRepo.open(Directory.current.path);
    expect(repo.editable('lib/services/code/code_agent.dart'), isTrue);
    expect(repo.editable('test/local_repo_test.dart'), isFalse);
    final r = await repo.test();
    expect(r.passed, isTrue, reason: r.output);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('Dart LSP resuelve homónimos, UTF-16 y código sin guardar en la copia', () async {
    final dir = await Directory.systemTemp.createTemp('intelligence-lsp-');
    addTearDown(() => dir.delete(recursive: true));
    await File('${dir.path}/pubspec.yaml').writeAsString('name: tienda\n');
    await Directory('${dir.path}/lib').create();
    await Directory('${dir.path}/test').create();
    await File('${dir.path}/test/run.dart').writeAsString('void main() {}');
    const original = 'int precio() => 7;\n';
    await File('${dir.path}/lib/a.dart').writeAsString(original);
    await File('${dir.path}/lib/b.dart').writeAsString('int precio() => 25;');
    const linea = "void main() { print('🌎'); print(a.precio()); print(b.precio()); }";
    await File('${dir.path}/lib/uso.dart').writeAsString(
        "import 'a.dart' as a;\nimport 'b.dart' as b;\n$linea\n");
    final repo = await LocalRepo.open(dir.path);
    final motor = repo as ProyectoSemantico;
    expect(motor.admiteLsp, isTrue);
    repo.files.updateCopy('lib/a.dart', '// copia local\n$original', original);
    final col = linea.indexOf('precio') + 1;
    final resultado = await TerminalProyecto.consultar(repo, 'definition lib/uso.dart:3:$col');
    expect(resultado, contains('lib/a.dart:2:5'), reason: resultado);
    final referencias = await motor.localizar(
        (ruta: 'lib/a.dart', linea: 2, columna: 5), referencias: true);
    expect(referencias, contains((ruta: 'lib/uso.dart', linea: 3, columna: col)));
    expect(referencias.where((u) => u.ruta == 'lib/b.dart'), isEmpty);
    expect(await File('${dir.path}/lib/a.dart').readAsString(), original);
    await expectLater(motor.localizar((ruta: '../otro.dart', linea: 1, columna: 1)),
        throwsFormatException);
  }, timeout: const Timeout(Duration(minutes: 2)));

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
