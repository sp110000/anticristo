import 'dart:io';
import 'repository.dart';

class GitLocal implements GitSession {
  final String root;
  GitLocal._(this.root);
  @override
  late final String head;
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
    final result = await Process.run('/usr/bin/bwrap', [
      '--unshare-all', '--die-with-parent', '--new-session', '--cap-drop', 'ALL',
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

  @override
  Future<String> diff(List<String> paths) =>
      _run(['diff', '--no-ext-diff', '--no-textconv', 'HEAD', '--', ...paths]);

  @override
  Future<String> commit(Map<String, String> expected) async {
    if (!clean || expected.isEmpty || await _run(['rev-parse', 'HEAD']) != head ||
        (await _run(['diff', '--cached', '--name-only'])).isNotEmpty) {
      throw StateError('Se requiere un índice limpio y el HEAD original.');
    }
    for (final entry in expected.entries) {
      final file = File('$root/${entry.key}');
      if (entry.key.split('/').contains('..') ||
          file.resolveSymbolicLinksSync() != file.path ||
          file.readAsStringSync() != entry.value) {
        throw StateError('Cambio externo en ${entry.key}');
      }
    }
    await _run(['ls-files', '--error-unmatch', '--', ...expected.keys]);
    await _run(['commit', '--only', '-m', 'Anticristo Code: reparación verificada',
      '--', ...expected.keys], write: true);
    return _run(['rev-parse', 'HEAD']);
  }
}
