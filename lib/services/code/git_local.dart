import 'dart:io';
import 'cambios.dart';
import 'parche.dart';
import 'repository.dart';
import 'zip_proyecto.dart';

class GitLocal implements GitSession {
  final String root;
  GitLocal._(this.root);
  @override
  late String head;
  late final bool clean;

  static Future<GitLocal?> detect(String root) async {
    if (FileSystemEntity.typeSync('$root/.git', followLinks: false) !=
        FileSystemEntityType.directory) {
      return null;
    }
    final git = GitLocal._(root);
    git.head = await git._run(['rev-parse', '--verify', 'HEAD']);
    git.clean = (await git.status()).isEmpty;
    return git;
  }

  Future<String> _run(List<String> args, {bool write = false}) async {
    // Sin `--die-with-parent`: mata al azar (ver `Aislamiento`), y si la app se cierra es
    // mejor que una escritura de Git termine.
    final result = await Process.run('/usr/bin/bwrap', [
      '--unshare-all', '--new-session', '--cap-drop', 'ALL',
      for (final path in ['/usr', '/lib', '/lib64', '/bin'])
        if (Directory(path).existsSync()) ...['--ro-bind', path, path],
      '--proc', '/proc', '--dev', '/dev', '--tmpfs', '/tmp',
      write ? '--bind' : '--ro-bind', root, '/repo', '--chdir', '/repo',
      '--', '/usr/bin/git', '--no-pager', '--literal-pathspecs',
      '-c', 'core.fsmonitor=false', ...args,
    ], includeParentEnvironment: false, environment: {
      'HOME': '/tmp', 'PATH': '/usr/bin:/bin', 'LANG': 'C.UTF-8',
      'GIT_OPTIONAL_LOCKS': '0', 'GIT_TERMINAL_PROMPT': '0',
    });
    if (result.exitCode != 0) throw StateError('Git: ${result.stderr}');
    return result.stdout.toString().trimRight();
  }

  @override
  Future<String> status() => _run(['status', '--porcelain=v1', '-uno']);

  @override
  Future<String> inspect(String command) async {
    // Fixed argv only. No input from the model is interpolated into a shell.
    final result = switch (command) {
      'status' => await _run(['status', '--short', '--branch', '-uno']),
      'log' => await _run(['log', '-8', '--no-show-signature', '--format=%h %s']),
      'diff' => await _run(['diff', '--no-ext-diff', '--no-textconv', '--stat', 'HEAD']),
      _ => throw ArgumentError('Comando no permitido'),
    };
    if (result.isEmpty) return 'Sin cambios rastreados en disco';
    return result.length > 4000 ? result.substring(0,4000) : result;
  }

  /// Archivos de [paths] que Git todavía no sigue.
  Future<List<String>> _nuevos(Iterable<String> paths) async {
    final seguidos = (await _run(['ls-files', '-z', '--', ...paths])).split('\x00').toSet();
    return [for (final p in paths) if (!seguidos.contains(p)) p];
  }

  @override
  Future<String> diff(List<String> paths) async {
    // `git diff HEAD` no enseña los archivos que aún no sigue.
    final nuevos = await _nuevos(paths);
    final viejos = paths.where((p) => !nuevos.contains(p));
    return [
      if (viejos.isNotEmpty)
        await _run(['diff', '--no-ext-diff', '--no-textconv', 'HEAD', '--', ...viejos]),
      if (nuevos.isNotEmpty)
        Parche.unificado({for (final n in nuevos) if (File('$root/$n').existsSync()) n: (null, File('$root/$n').readAsStringSync())}),
    ].join('\n');
  }

  @override
  Future<String> rama() => _run(['branch', '--show-current']);

  @override
  Future<void> crearRama(String nombre) async {
    if (nombre.isEmpty || nombre.startsWith('-') || nombre.length > 100) {
      throw const FormatException('Nombre de rama no válido');
    }
    await _run(['check-ref-format', '--branch', nombre]);
    // Solo crea y cambia: los archivos de la carpeta no se tocan.
    await _run(['switch', '--no-track', '-c', nombre], write: true);
  }

  @override
  Future<String> commit(Foto expected, {required String mensaje}) async {
    if (!clean || expected.isEmpty || await _run(['rev-parse', 'HEAD']) != head ||
        (await _run(['diff', '--cached', '--name-only'])).isNotEmpty) {
      throw StateError('Se requiere un índice limpio y el HEAD original.');
    }
    final texto = mensaje.replaceAll('\x00', '').trim();
    if (texto.isEmpty) throw const FormatException('Escribe el mensaje del commit');
    for (final entry in expected.entries) {
      final file = File('$root/${entry.key}');
      if (entry.value == null && !entry.key.split('/').contains('..')) {
        if (file.existsSync()) throw StateError('Cambio externo en ${entry.key}');
        continue;
      }
      if (entry.key.split('/').contains('..') ||
          file.resolveSymbolicLinksSync() != file.path ||
          ZipProyecto.decodificar(file.readAsBytesSync()) != entry.value) {
        throw StateError('Cambio externo en ${entry.key}');
      }
    }
    // Borrar algo que Git no seguía no deja nada que confirmar.
    final nuevos = await _nuevos(expected.keys);
    final rutas = [for (final n in expected.keys) if (expected[n] != null || !nuevos.contains(n)) n];
    nuevos.removeWhere((n) => expected[n] == null);
    if (rutas.isEmpty) throw StateError('No hay cambios que confirmar.');
    if (nuevos.isNotEmpty) await _run(['add', '--', ...nuevos], write: true);
    try {
      await _run(['commit', '--only', '--message=$texto', '--', ...rutas], write: true);
    } catch (_) {
      if (nuevos.isNotEmpty) await _run(['reset', '-q', '--', ...nuevos], write: true);
      rethrow;
    }
    return head = await _run(['rev-parse', 'HEAD']);
  }
}
