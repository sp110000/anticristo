import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:crypto/crypto.dart';


import 'code_agent.dart';
import 'repository.dart';
import 'sdk_workspace.dart';
import 'git_local.dart';

bool get supported => Platform.isLinux || Platform.isWindows || Platform.isMacOS;

/// [entorno] solo lo pasan los tests (buscar el SDK con otro PATH).
Future<LocalRepo> open(String root, {Map<String, String>? entorno}) async {
  if (!supported) throw UnsupportedError('Requiere escritorio');
  final dir = await Directory(root).resolveSymbolicLinks();
  if (p.dirname(dir) == dir || dir == Platform.environment['HOME'] ||
      dir == Platform.environment['USERPROFILE']) {
    throw ArgumentError('Elige la carpeta del proyecto.');
  }
  final repo = DiskRepo(dir);
  if (Platform.isLinux) {
    // Ni el SDK ni Git son imprescindibles para leer y editar copias: si
    // faltan, el proyecto se abre igual y se dice qué no estará disponible.
    try {
      repo.sdk = await SdkWorkspace.detect(dir, entorno: entorno);
    } on StateError catch (e) {
      repo.sinSdk = true;
      repo.avisos.add('Sin pruebas de Dart ni guardado directo: ${e.message}');
    }
    try {
      repo.git = await GitLocal.detect(dir);
    } on StateError catch (e) {
      repo.avisos.add('Git no disponible (¿repositorio sin commits?): ${e.message}');
    } on ProcessException catch (e) {
      repo.avisos.add('Git no disponible, falta Bubblewrap: ${e.message}');
    }
  }
  await repo.scan(Directory(dir));
  if (repo.files.names.isEmpty) throw StateError('No hay fuentes compatibles');
  return repo;
}

class DiskRepo implements LocalRepo {
  final String root;
  SdkWorkspace? sdk;

  /// Proyecto Dart cuyo SDK no se encontró: solo copias, como en Windows.
  bool sinSdk = false;
  @override
  final List<String> avisos = [];
  @override
  GitLocal? git;
  DiskRepo(this.root);
  @override
  bool get canTest => Platform.isLinux && !sinSdk && (sdk != null || python || node);

  Future<File> _memory() async {
    final home = Platform.environment['HOME'];
    if (home == null) throw StateError('No hay directorio personal');
    final dir = Platform.environment['XDG_DATA_HOME'] ?? p.join(home,'.local','share');
    if (!p.isAbsolute(dir)) throw StateError('Directorio de datos no válido');
    final key = sha256.convert(utf8.encode(root));
    return File(p.join(dir, 'anticristo', 'code-memory', '$key.json'));
  }

  @override
  Future<String> recall() async {
    final file = await _memory();
    if (!await file.exists()) return '';
    final rows = (jsonDecode(await file.readAsString()) as List).cast<String>();
    return rows.take(5).join('\n');
  }

  @override
  Future<void> remember(String summary) async {
    final file = await _memory();
    final previous = await recall();
    final row = summary.replaceAll(RegExp(r'\s+'), ' ').trim();
    final rows = [row.length > 300 ? row.substring(0,300) : row,
      ...previous.split('\n').where((s) => s.isNotEmpty).take(4)];
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(rows), flush: true);
  }

  @override
  Future<void> forget() async {
    final file = await _memory();
    if (await file.exists()) await file.delete();
  }
  @override
  final files = CodeWorkspace(limit: 400);
  final _baseline = <String, String>{};
  bool python = false;
  bool node = false;
  int _bytes = 0;
  int _visited = 0;
  Process? _active;
  bool _cancelled = false;

  static final _nodeTest = RegExp(r'\.test\.(js|mjs|cjs)$');
  static const _source = {'.py', '.js', '.mjs', '.cjs'};

  @override
  String get suite => !canTest ? 'Copias locales' : [if (sdk != null) sdk!.label, if (python) 'unittest', if (node) 'node --test'].join(' + ');

  @override
  bool editable(String name) => _baseline.containsKey(name) &&
      (sdk == null ? _source.contains(p.extension(name)) :
        name.startsWith('lib/') && name.endsWith('.dart') &&
        !name.endsWith('.g.dart') && !name.endsWith('.freezed.dart')) &&
      !p.split(name).any((part) => {'test', 'tests', '__tests__'}.contains(part)) &&
      !p.basename(name).startsWith('test_') && !_nodeTest.hasMatch(name);

  @override
  String original(String name) => _baseline[name]!;

  Future<void> scan(Directory dir) async {
    await for (final entry in dir.list(followLinks: false)) {
      if (++_visited > 12000) throw StateError('Demasiadas entradas');
      final base = p.basename(entry.path);
      if (base.startsWith('.') ||
          {'node_modules', 'build', 'dist', 'venv', '__pycache__'}.contains(base)) {
        continue;
      }
      if (sdk != null && dir.path == root &&
          !{'lib', 'test'}.contains(base)) {
        continue;
      }
      if (entry is Directory) {
        await scan(entry);
      } else if (entry is File &&
          (sdk != null ? base.endsWith('.dart') && !base.endsWith('.g.dart') :
          _source.contains(p.extension(base)) || base == 'package.json' ||
          ((!Platform.isLinux || sinSdk) && base.endsWith('.dart') && !base.endsWith('.g.dart')))) {
        final name = p.relative(entry.path, from: root);
        final size = await entry.length();
        _bytes += size;
        if (size > 200000 || _bytes > 8000000) {
          throw StateError('Proyecto demasiado grande: $name');
        }
        final data = await entry.readAsBytes();
        final text = utf8.decode(data);
        if (utf8.encode(text).length != data.length) {
          throw StateError('UTF-8 con BOM: $name');
        }
        files.add(name, text);
        _baseline[name] = text;
        if (name.startsWith('tests/') && base.startsWith('test_') &&
            name.endsWith('.py')) {
          python = true;
        }
        if (_nodeTest.hasMatch(name)) node = true;
      }
    }
  }

  @override
  void cancel() {
    _cancelled = true;
    _active?.kill(ProcessSignal.sigkill);
  }

  @override
  Future<TestResult> test() async {
    if (!canTest) throw UnsupportedError('Pruebas no disponibles');
    _cancelled = false;
    final tmp = await Directory.systemTemp.createTemp('anticristo-');
    try {
      for (final name in files.names) {
        if (_cancelled) throw StateError('Cancelado');
        final file = File(p.join(tmp.path, name));
        await file.parent.create(recursive: true);
        await file.writeAsString(files.contents(name));
      }
      if (sdk != null) await sdk!.prepare(tmp);
      final logs = <String>[];
      for (final command in [
        if (sdk != null) sdk!.command,
        if (python) ['/usr/bin/python3', '-B', '-m', 'unittest', 'discover', '-s', 'tests'],
        if (node) ['/usr/bin/node', '--test',
          ...files.names.where(_nodeTest.hasMatch).map((n) => './$n')],
      ]) {
        if (_cancelled) throw StateError('Cancelado');
        final result = await _run(tmp.path, command);
        logs.add(result.output);
        if (!result.passed) return (passed: false, output: logs.join('\n'));
      }
      return (passed: true, output: logs.join('\n'));
    } finally {
      await tmp.delete(recursive: true);
    }
  }

  Future<TestResult> _run(String dir, List<String> command) async {
    final proc = await Process.start('/usr/bin/prlimit', [
      if (sdk == null) ...['--cpu=25', '--nproc=256', '--fsize=8388608', '--as=2147483648']
      else ...['--cpu=150', '--nproc=768', '--fsize=536870912'],
      '--', '/usr/bin/bwrap', '--unshare-all', '--die-with-parent',
      '--new-session', '--cap-drop', 'ALL', '--ro-bind', '/usr', '/usr',
      for (final path in ['/lib', '/lib64', '/bin'])
        if (Directory(path).existsSync()) ...['--ro-bind', path, path],
      '--proc', '/proc', '--dev', '/dev', '--tmpfs', '/tmp',
      if (sdk != null) ...sdk!.mounts(dir),
      if (sdk == null) ...['--ro-bind', dir, '/work'], '--chdir', '/work', '--', ...command,
    ], includeParentEnvironment: false, environment: {
      'PATH': '/usr/bin:/bin', 'HOME': '/tmp', 'LANG': 'C.UTF-8',
      ...?sdk?.environment,
    });
    _active = proc;
    if (_cancelled) cancel();
    unawaited(proc.stdin.close());
    var output = '';
    var diagnostic = '';
    void collect(String chunk) {
      output += chunk;
      if (diagnostic.isEmpty && output.contains('[E]')) {
        diagnostic = output.substring(output.indexOf('[E]'));
      } else if (diagnostic.isNotEmpty && diagnostic.length < 1800) {
        diagnostic += chunk;
      }
      if (diagnostic.length > 1800) diagnostic = diagnostic.substring(0, 1800);
      if (output.length > 6000) output = output.substring(output.length - 6000);
    }
    const decoder = Utf8Decoder(allowMalformed: true);
    final streams = Future.wait([
      proc.stdout.transform(decoder).forEach(collect),
      proc.stderr.transform(decoder).forEach(collect),
    ]);
    var timedOut = false;
    final timer = Timer(Duration(seconds: sdk == null ? 40 : 210), () {
      timedOut = true;
      proc.kill(ProcessSignal.sigkill);
    });
    try {
      final code = await proc.exitCode;
      await streams;
      if (_cancelled || timedOut) throw StateError('Cancelado o tiempo agotado');
      if (code == 127 || output.contains('bwrap:') || output.contains('prlimit:')) {
        throw StateError(output);
      }
      final count = RegExp(r'Ran (\d+) tests?').firstMatch(output);
      final skipped = RegExp(r'skipped=(\d+)').firstMatch(output);
      final ran = sdk != null ? sdk!.passed(output) : command.first.endsWith('python3')
          ? int.parse(count?.group(1) ?? '0') > int.parse(skipped?.group(1) ?? '0')
          : RegExp(r'# pass [1-9]').hasMatch(output);
      return (passed: code == 0 && ran, output: 'exit=$code\n$output\n$diagnostic');
    } finally {
      timer.cancel();
      _active = null;
    }
  }

  File _check(String name) {
    final file = File(p.join(root, name));
    if (file.resolveSymbolicLinksSync() != file.path ||
        file.readAsStringSync() != original(name) ||
        file.lengthSync() != utf8.encode(original(name)).length) {
      throw StateError('Conflicto externo en $name. Vuelve a abrir el proyecto.');
    }
    return file;
  }

  @override
  Future<void> save() async {
    if (!canTest) throw UnsupportedError('Solo copias locales');
    for (final name in _baseline.keys) {
      _check(name);
    }
    for (final name in files.modified) {
      if (!editable(name)) throw StateError('Archivo protegido: $name');
    }
    final written = <String>[];
    try {
      for (final name in files.modified) {
        final file = _check(name);
        final tmp = file.parent.createTempSync('.anticristo-');
        try {
          final staged = file.copySync(p.join(tmp.path, 'new'));
          staged.writeAsStringSync(files.contents(name), flush: true);
          _check(name);
          staged.renameSync(file.path);
          written.add(name);
        } finally {
          tmp.deleteSync(recursive: true);
        }
      }
    } catch (e) {
      throw StateError('Guardados: $written. Error: $e');
    }
    for (final name in written) {
      _baseline[name] = files.contents(name);
    }
    files.modified.clear();
  }
}
