import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:crypto/crypto.dart';


import 'code_agent.dart';
import 'filtro_fuentes.dart';
import 'herramientas_proyecto.dart';
import 'js_local.dart';
import 'repository.dart';
import 'sdk_workspace.dart';
import 'git_local.dart';
import 'zip_proyecto.dart';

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
  String get nombre => p.basename(root);

  /// Bubblewrap y prlimit: sin ellos no se ejecuta código del proyecto fuera
  /// de la VM de JavaScript.
  static final bool _aislamiento = Platform.isLinux &&
      File('/usr/bin/bwrap').existsSync() && File('/usr/bin/prlimit').existsSync();
  bool get _python => _aislamiento && File('/usr/bin/python3').existsSync();
  bool get _nodeReal => _aislamiento && File('/usr/bin/node').existsSync();

  /// JavaScript sin Node instalado: VM QuickJS incluida en la app.
  bool get _quickjs => sdk == null && !_nodeReal && JsLocal.disponible;
  bool get python => files.names.any((n) => n.startsWith('tests/') &&
      p.basename(n).startsWith('test_') && n.endsWith('.py'));
  bool get node => files.names.any(_nodeTest.hasMatch);
  bool _usa(List<String> n) => _ejecutores.any((h) => n.contains(h.nombre));
  bool get _unittest => sdk == null && python && _python && !_usa(['pytest']);
  bool get _nodeTestPropio => sdk == null && node && !_usa(['jest', 'vitest', 'mocha']);

  @override
  bool get canTest => !sinSdk && ((sdk != null && _aislamiento) ||
      _ejecutores.isNotEmpty ||
      (sdk == null && ((python && _python) ||
          (node && (_nodeReal || (_quickjs && files.names.any(JsLocal.esPrueba.hasMatch)))))));

  @override
  bool get puedeProbar => canTest || (!sinSdk && sdk == null && files.names.any((n) =>
      (n.endsWith('.py') && _python) ||
      (RegExp(r'\.c?js$').hasMatch(n) && (_nodeReal || _quickjs))));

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
  final files = CodeWorkspace(limit: maxArchivosEscritorio);
  final _baseline = <String, String>{};
  int _bytes = 0;
  int _visited = 0;
  Process? _active;
  bool _cancelled = false;

  static final _nodeTest = RegExp(r'\.test\.(js|mjs|cjs)$');
  final _filtro = FiltroFuentes();

  /// Archivos que no se indexan pero se copian para las pruebas.
  final _auxiliares = <String>[];

  /// Archivos de prueba que fallaron en la última ejecución (Dart y Flutter).
  List<String> _foco = const [];
  static final _archivoFallido = RegExp(
      r'(test/[\w/.\-]+_test\.dart)[^\n]*\[E\]');
  static final _progreso = RegExp(r'^\d\d:\d\d \+\d+.*$|^ok \d+ - .*$', multiLine: true);

  /// En una suite larga el error queda enterrado entre las pruebas que pasan, y
  /// quien lo lee (el modelo o la persona) solo ve el final. Primero el fallo.
  static String resumirFallo(String salida, String diagnostico) {
    String limpia(String t) => t
        .replaceAllMapped(_progreso, (m) => m[0]!.contains('[E]') ? m[0]! : '')
        .replaceAll(RegExp(r'\n{2,}'), '\n')
        .trim();
    final fallo = limpia(diagnostico);
    final resto = limpia(salida);
    if (fallo.isEmpty) return resto.isEmpty ? salida : resto;
    return fallo.length > 3000 ? fallo.substring(0, 3000) : fallo;
  }

  static const _maxAuxiliares = 200 * 1024 * 1024;
  HerramientasProyecto? _herramientas;
  List<Herramienta> get _ejecutores =>
      _aislamiento && sdk == null ? _herramientas?.lista ?? const [] : const [];

  @override
  String get suite => !canTest ? 'Copias locales' : [
    if (sdk != null) sdk!.label,
    ..._ejecutores.map((h) => h.nombre),
    if (_unittest) 'unittest',
    if (_nodeTestPropio) _nodeReal ? 'node --test' : 'QuickJS',
  ].join(' + ');

  @override
  bool editable(String name) => files.created.contains(name) ||
      (_baseline.containsKey(name) && !Proteccion.vedadoAlAgente(name) &&
      (sdk == null || ((name.startsWith('lib/') || name.startsWith('bin/')) &&
          name.endsWith('.dart'))) &&
      !_nodeTest.hasMatch(name));

  @override
  bool editableAMano(String name) =>
      files.names.contains(name) && !Proteccion.esGenerado(name);

  @override
  String original(String name) => _baseline[name] ?? '';

  @override
  Uint8List? recurso(String name) {
    if (!_auxiliares.contains(name)) return null;
    final f = File(p.join(root, name));
    return f.existsSync() && f.resolveSymbolicLinksSync() == f.path &&
        f.lengthSync() < 50000000 ? f.readAsBytesSync() : null;
  }

  Future<void> scan(Directory dir) async {
    final rutas = <String>[];
    await _recorrer(dir, rutas);
    // Primero el código que se puede probar: si el proyecto no cabe entero, lo
    // que se queda fuera es documentación o datos, nunca una fuente.
    bool codigo(String n) => !RegExp(r'\.(md|txt|csv|tsv|json|xml|svg|html?|ya?ml)$').hasMatch(n);
    rutas.sort((a, b) => codigo(a) == codigo(b) ? a.compareTo(b) : codigo(a) ? -1 : 1);
    var omitidos = 0;
    var secretos = 0;
    for (final name in rutas) {
      final file = File(p.join(root, name));
      final size = await file.length();
      if (size > maxBytesArchivo || _bytes + size > maxBytesEscritorio ||
          files.names.length >= files.limit) {
        if (sdk != null && codigo(name)) {
          throw StateError('Proyecto demasiado grande: $name');
        }
        _auxiliares.add(name);
        omitidos++;
        continue;
      }
      final data = await file.readAsBytes();
      final text = ZipProyecto.decodificar(data);
      if (text == null) {
        _auxiliares.add(name);
        // Una imagen sin extensión conocida no es una fuente que falte.
        if (!data.contains(0)) omitidos++;
        continue;
      }
      if (FiltroFuentes.contieneSecreto(text)) {
        secretos++;
        continue;
      }
      _bytes += size;
      files.add(name, text);
      _baseline[name] = text;
    }
    if (sdk == null && _aislamiento) {
      final h = _herramientas = HerramientasProyecto(root)..detectar(files.names);
      if (!python && !node || h.lista.isNotEmpty) avisos.addAll(h.faltan);
    }
    if (omitidos > 0) avisos.add('$omitidos archivo(s) grandes o no legibles no se han indexado: el modelo no los verá.');
    if (secretos > 0) {
      avisos.add('$secretos archivo(s) con posibles credenciales no se han abierto.');
    }
  }

  Future<void> _recorrer(Directory dir, List<String> rutas) async {
    String relativa(String ruta) =>
        p.posix.joinAll(p.split(p.relative(ruta, from: root)));
    final ignora = File(p.join(dir.path, '.gitignore'));
    if (FileSystemEntity.typeSync(ignora.path, followLinks: false) ==
            FileSystemEntityType.file &&
        ignora.lengthSync() < maxBytesArchivo) {
      _filtro.ignorar(dir.path == root ? '' : relativa(dir.path),
          utf8.decode(await ignora.readAsBytes(), allowMalformed: true));
    }
    await for (final entry in dir.list(followLinks: false)) {
      if (++_visited > 80000) {
        throw StateError('Demasiados archivos. Abre una subcarpeta del repositorio.');
      }
      final name = relativa(entry.path);
      if (sdk != null && dir.path == root &&
          !{'lib', 'test', 'bin'}.contains(name)) {
        continue;
      }
      if (entry is Directory) {
        if (_filtro.carpeta(name)) await _recorrer(entry, rutas);
      } else if (entry is File && _filtro.fichero(name) &&
          (sdk == null || name.endsWith('.dart'))) {
        rutas.add(name);
      } else if (entry is File && sdk == null && _filtro.auxiliar(name)) {
        _auxiliares.add(name);
      }
    }
  }

  @override
  void cancel() {
    _cancelled = true;
    JsLocal.detener();
    _active?.kill(ProcessSignal.sigkill);
  }

  @override
  Future<TestResult> test() =>
      probarCon({for (final n in files.names) n: files.contents(n)});

  @override
  Future<TestResult> probarCon(Map<String, String> contenidos) async {
    if (!canTest) {
      if (puedeProbar) {
        return (passed: false, output: 'Todavía no hay pruebas en el proyecto.');
      }
      throw UnsupportedError('Pruebas no disponibles');
    }
    final conNode = _nodeTestPropio && contenidos.keys.any(_nodeTest.hasMatch);
    final conPython = _unittest;
    if (sdk == null && !conPython && _ejecutores.isEmpty && _quickjs) {
      _cancelled = false;
      return JsLocal.probar(contenidos);
    }
    _cancelled = false;
    final tmp = await Directory.systemTemp.createTemp('anticristo-');
    try {
      for (final entry in contenidos.entries) {
        if (_cancelled) throw StateError('Cancelado');
        final file = File(p.join(tmp.path, entry.key));
        await file.parent.create(recursive: true);
        await file.writeAsString(entry.value);
      }
      if (sdk != null) await sdk!.prepare(tmp);
      var auxiliares = 0;
      for (final name in _auxiliares) {
        final origen = File(p.join(root, name));
        if (contenidos.containsKey(name) || !origen.existsSync()) continue;
        auxiliares += origen.lengthSync();
        if (auxiliares > _maxAuxiliares) {
          throw StateError('El proyecto es demasiado grande para probarlo en una copia.');
        }
        final destino = File(p.join(tmp.path, name));
        await destino.parent.create(recursive: true);
        await origen.copy(destino.path);
      }
      final logs = <String>[];
      for (final h in _ejecutores) {
        if (_cancelled) throw StateError('Cancelado');
        final r = await _run(tmp.path, h.comando, h);
        logs.add(r.output);
        if (!r.passed) return (passed: false, output: logs.join('\n'));
      }
      for (final command in [
        // Lo que falló la última vez va primero: el fallo se ve en segundos.
        // Si pasa, la suite completa decide igualmente.
        if (sdk != null && _foco.isNotEmpty) [...sdk!.command, ..._foco],
        if (sdk != null) sdk!.command,
        if (sdk == null && conPython) ['/usr/bin/python3', '-B', '-m', 'unittest', 'discover', '-s', 'tests'],
        if (sdk == null && conNode && _nodeReal) ['/usr/bin/node', '--test',
          ...contenidos.keys.where(_nodeTest.hasMatch).map((n) => './$n')],
      ]) {
        if (_cancelled) throw StateError('Cancelado');
        final result = await _run(tmp.path, command);
        logs.add(result.output);
        if (sdk != null && !sdk!.standalone) {
          final fallan = result.passed
              ? <String>{}
              : {
                  for (final m in _archivoFallido.allMatches(result.output))
                    if (contenidos.containsKey(m[1])) m[1]!
                };
          if (result.passed ? command.length == sdk!.command.length : true) {
            _foco = fallan.length > 6 ? const [] : fallan.toList();
          }
        }
        if (!result.passed) return (passed: false, output: logs.join('\n'));
      }
      if (conNode && _quickjs) {
        final result = await JsLocal.probar(contenidos);
        logs.add(result.output);
        if (!result.passed) return (passed: false, output: logs.join('\n'));
      }
      return (passed: true, output: logs.join('\n'));
    } finally {
      await tmp.delete(recursive: true);
    }
  }

  Future<TestResult> _run(String dir, List<String> command,
      [Herramienta? h]) async {
    // bwrap necesita que el punto de montaje exista en la copia.
    for (final d in h?.montajes.values ?? const <String>[]) {
      if (p.isWithin('/work', d)) {
        await Directory(p.join(dir, p.relative(d, from: '/work'))).create(recursive: true);
      }
    }
    final compila = sdk != null || h != null;
    final proc = await Process.start('/usr/bin/prlimit', [
      if (!compila) ...['--cpu=25', '--nproc=256', '--fsize=8388608', '--as=2147483648']
      else ...['--cpu=400', '--nproc=768', '--fsize=536870912'],
      '--', '/usr/bin/bwrap', '--unshare-all', '--die-with-parent',
      '--new-session', '--cap-drop', 'ALL', '--ro-bind', '/usr', '/usr',
      // /etc/alternatives: solo enlaces; en Debian, python3 puede ser uno.
      for (final path in ['/lib', '/lib64', '/bin', '/etc/alternatives'])
        if (Directory(path).existsSync()) ...['--ro-bind', path, path],
      '--proc', '/proc', '--dev', '/dev', '--tmpfs', '/tmp',
      if (sdk != null) ...sdk!.mounts(dir),
      if (sdk == null) ...[h == null ? '--ro-bind' : '--bind', dir, '/work'],
      if (h != null) ...[
        '--bind', _herramientas!.cache().path, '/cache',
        for (final m in h.montajes.entries) ...['--ro-bind', m.key, m.value],
      ],
      '--chdir', '/work', '--', ...command,
    ], includeParentEnvironment: false, environment: {
      'PATH': '/usr/bin:/bin', 'HOME': '/tmp', 'LANG': 'C.UTF-8',
      ...?sdk?.environment, ...?h?.entorno,
    });
    _active = proc;
    if (_cancelled) cancel();
    unawaited(proc.stdin.close());
    var output = '';
    var diagnostic = '';
    void collect(String chunk) {
      output += chunk;
      if (diagnostic.isEmpty && output.contains('[E]')) {
        // Desde el principio de la línea: ahí está el nombre de la prueba.
        diagnostic = output.substring(
            output.lastIndexOf('\n', output.indexOf('[E]')) + 1);
      } else if (diagnostic.isNotEmpty && diagnostic.length < 9000) {
        diagnostic += chunk;
      }
      if (output.length > 6000) output = output.substring(output.length - 6000);
    }
    const decoder = Utf8Decoder(allowMalformed: true);
    final streams = Future.wait([
      proc.stdout.transform(decoder).forEach(collect),
      proc.stderr.transform(decoder).forEach(collect),
    ]);
    var timedOut = false;
    final timer = Timer(Duration(seconds: compila ? 420 : 40), () {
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
      final ran = h != null ? h.exito.hasMatch(output)
          : sdk != null ? sdk!.passed(output) : command.first.endsWith('python3')
          ? int.parse(count?.group(1) ?? '0') > int.parse(skipped?.group(1) ?? '0')
          : RegExp(r'# pass [1-9]').hasMatch(output);
      final passed = code == 0 && ran;
      return (
        passed: passed,
        output: 'exit=$code\n${passed ? output : resumirFallo(output, diagnostic)}'
      );
    } finally {
      timer.cancel();
      _active = null;
    }
  }

  File _check(String name) {
    final file = File(p.join(root, name));
    if (file.resolveSymbolicLinksSync() != file.path ||
        ZipProyecto.decodificar(file.readAsBytesSync()) != original(name)) {
      throw StateError('Conflicto externo en $name. Vuelve a abrir el proyecto.');
    }
    return file;
  }

  /// Destino de un archivo nuevo: no puede existir ni salir por un enlace.
  File _nuevo(String name) {
    final file = File(p.join(root, name));
    if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw StateError('Ya existe $name. Vuelve a abrir el proyecto.');
    }
    var padre = file.parent;
    while (!padre.existsSync()) {
      padre = padre.parent;
    }
    final real = padre.resolveSymbolicLinksSync();
    if (real != root && !p.isWithin(root, real)) {
      throw StateError('Fuera del proyecto: $name');
    }
    return file;
  }

  @override
  Future<void> save({bool sinPruebas = false}) async {
    if (!canTest && !sinPruebas) throw UnsupportedError('Solo copias locales');
    for (final name in _baseline.keys) {
      _check(name);
    }
    for (final name in files.modified) {
      if (!editableAMano(name)) throw StateError('Archivo protegido: $name');
      if (!_baseline.containsKey(name)) _nuevo(name);
    }
    final written = <String>[];
    try {
      for (final name in files.modified) {
        final nuevo = !_baseline.containsKey(name);
        final file = nuevo ? _nuevo(name) : _check(name);
        if (nuevo) file.parent.createSync(recursive: true);
        final tmp = file.parent.createTempSync('.anticristo-');
        try {
          final staged = File(p.join(tmp.path, 'new'));
          if (!nuevo) file.copySync(staged.path);
          staged.writeAsStringSync(files.contents(name), flush: true);
          nuevo ? _nuevo(name) : _check(name);
          staged.renameSync(file.path);
          written.add(name);
        } finally {
          tmp.deleteSync(recursive: true);
        }
      }
    } catch (e) {
      throw StateError('Guardados: $written. Error: $e');
    } finally {
      for (final name in written) {
        _baseline[name] = files.contents(name);
        files.modified.remove(name);
        files.created.remove(name);
      }
    }
  }
}
