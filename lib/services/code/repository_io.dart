import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import '../platform/nombres_anteriores.dart';
import 'package:crypto/crypto.dart';


import 'aislamiento.dart';
import 'aislamiento_mac.dart';
import 'aislamiento_windows.dart';
import 'cambios.dart';
import 'code_agent.dart';
import 'comprobador.dart';
import 'filtro_fuentes.dart';
import 'herramientas_proyecto.dart';
import 'js_local.dart';
import 'repository.dart';
import 'sdk_workspace.dart';
import 'git_local.dart';
import 'memoria_proyecto.dart';
import 'zip_proyecto.dart';
import 'texto/fusion.dart';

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
    if (Aislamiento.instalado && !Aislamiento.disponible) {
      repo.avisos.add('Tu sistema no deja que Bubblewrap aísle programas: no se '
          'ejecutará nada del proyecto. En Ubuntu 24.04 suele ser AppArmor.');
    }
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
  // Una carpeta vacía es un proyecto por empezar; una de fotos, no.
  if (repo.files.names.isEmpty &&
      Directory(dir).listSync().any((e) => !p.basename(e.path).startsWith('.'))) {
    throw StateError('No hay fuentes compatibles');
  }
  return repo;
}

class DiskRepo implements LocalRepo {
  final String root;

  /// SDK del proyecto. En uno nuevo aparece cuando el agente crea el
  /// `pubspec.yaml`, y desaparece si se descarta.
  SdkWorkspace? get sdk => _sdk ?? _sdkDeNuevo();
  set sdk(SdkWorkspace? s) => _sdk = s;
  SdkWorkspace? _sdk, _sdkNuevo;
  String? _pubspecNuevo;
  SdkWorkspace? _sdkDeNuevo() {
    if (sinSdk || !Platform.isLinux || !files.created.contains('pubspec.yaml')) return null;
    final t = files.contents('pubspec.yaml');
    if (t == _pubspecNuevo) return _sdkNuevo;
    _pubspecNuevo = t;
    try {
      return _sdkNuevo = SdkWorkspace.buscar(root, t,
          standalone: !RegExp(r'^\s*(sdk: flutter|(dev_)?dependencies:)', multiLine: true).hasMatch(t));
    } on StateError catch (e) {
      final aviso = 'No se puede compilar ni probar aquí: ${e.message}.';
      if (!avisos.contains(aviso)) avisos.add(aviso);
      return _sdkNuevo = null;
    }
  }

  /// `package_config.json` y compañía por contenido de `pubspec.yaml`.
  final _resueltos = <String, Map<String, String>>{};

  /// Deja [tmp] con las dependencias resueltas, sin red. Lo que falte en la
  /// caché se dice por su nombre: descargarlo lo decide la persona.
  Future<void> _resolver(Directory tmp) async {
    const salen = ['.dart_tool/package_config.json', '.dart_tool/package_graph.json', 'pubspec.lock'];
    final s = sdk;
    if (s == null || s.standalone || File(p.join(tmp.path, salen.first)).existsSync()) return;
    final clave = await File(p.join(tmp.path, 'pubspec.yaml')).readAsString();
    final antes = _resueltos[clave];
    if (antes != null) {
      for (final e in antes.entries) {
        final f = File(p.join(tmp.path, e.key));
        await f.parent.create(recursive: true);
        await f.writeAsString(e.value);
      }
      return;
    }
    final r = await _lanzar(tmp.path, s.resolver);
    if (r.codigo != 0) {
      final faltan = {
        for (final m in RegExp(r'could not find package (\S+)|(\S+) (?:any|\^?[\d.]+[^ ]*) which (?:doesn.t exist|depends)').allMatches(r.salida))
          m[1] ?? m[2]!
      };
      throw StateError('No están descargadas las dependencias'
          '${faltan.isEmpty ? '' : ' (${faltan.join(', ')})'}. Con conexión, ejecuta en el proyecto '
          '«${s.flutter ? 'flutter' : 'dart'} pub get» y vuelve a intentarlo.');
    }
    _resueltos[clave] = {
      for (final n in salen)
        if (File(p.join(tmp.path, n)) case final f when f.existsSync()) n: await f.readAsString()
    };
  }

  /// Compila la app Flutter entera, como al publicarla. `null` si el proyecto
  /// no es de Flutter o no tiene `web/`.
  @override
  Future<TestResult?> compilar() async {
    final s = sdk;
    if (!_aislamiento || s == null || !s.flutter) return null;
    final contenidos = {for (final n in files.names) n: files.contents(n)};
    if (!contenidos.containsKey('web/index.html') && !File(p.join(root, 'web', 'index.html')).existsSync()) return null;
    _cancelled = false;
    final tmp = await copiar(contenidos, completa: true);
    try {
      final r = await _lanzar(tmp.path, s.compilarWeb());
      final hecho = File(p.join(tmp.path, 'build', 'web', 'main.dart.js')).existsSync();
      return (passed: r.codigo == 0 && hecho, output: r.salida);
    } finally {
      await tmp.delete(recursive: true);
    }
  }

  /// Proyecto Dart cuyo SDK no se encontró: solo copias, como en Windows.
  bool sinSdk = false;
  @override
  final List<String> avisos = [];
  @override
  GitLocal? git;
  DiskRepo(this.root) {
    files.origen = original;
  }
  @override
  String get nombre => p.basename(root);

  /// Bubblewrap y prlimit: sin ellos no se ejecuta código del proyecto fuera
  /// de la VM de JavaScript.
  static final bool _aislamiento = Aislamiento.disponible;
  static final bool _aislado = _aislamiento || AislamientoWindows.disponible || AislamientoMac.disponible;
  static final String? _exePython = AislamientoWindows.python ?? AislamientoMac.python ??
      (_aislamiento && File('/usr/bin/python3').existsSync() ? '/usr/bin/python3' : null);
  static final String? _exeNode = AislamientoWindows.node ?? AislamientoMac.node ??
      (_aislamiento && File('/usr/bin/node').existsSync() ? '/usr/bin/node' : null);
  bool get _python => _exePython != null;
  bool get _nodeReal => _exeNode != null;

  /// JavaScript sin Node instalado: VM QuickJS incluida en la app.
  bool get _quickjs => sdk == null && !_nodeReal && JsLocal.disponible;
  bool get python => files.names.any((n) => n.startsWith('tests/') &&
      p.basename(n).startsWith('test_') && n.endsWith('.py'));
  bool get node => files.names.any(_nodeTest.hasMatch);
  bool _usa(List<String> n) => _ejecutores.any((h) => n.contains(h.nombre));
  bool get _unittest => sdk == null && python && _python && !_usa(['pytest']);
  bool get _nodeTestPropio => sdk == null && node && !_usa(['jest', 'vitest', 'mocha']);

  @override
  bool get canTest => !sinSdk && ((sdk != null && _aislamiento && files.names.any(_pruebaDart.hasMatch)) ||
      _ejecutores.isNotEmpty ||
      (sdk == null && ((python && _python) ||
          (node && (_nodeReal || (_quickjs && files.names.any(JsLocal.esPrueba.hasMatch)))))));

  static final _pruebaDart = RegExp(r'^test/(.*_test|run)\.dart$');

  @override
  bool get puedeProbar => canTest || (!sinSdk && sdk != null && _aislamiento) || (!sinSdk && sdk == null && files.names.any((n) =>
      (n.endsWith('.py') && _python) ||
      (RegExp(r'\.c?js$').hasMatch(n) && (_nodeReal || _quickjs))) ||
      _aislado && herramientas.admitePruebas(files.names));

  Future<File> _memory() async {
    // En Windows no hay HOME.
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (home == null) throw StateError('No hay directorio personal');
    final dir = Platform.environment['XDG_DATA_HOME'] ?? p.join(home,'.local','share');
    if (!p.isAbsolute(dir)) throw StateError('Directorio de datos no válido');
    final key = sha256.convert(utf8.encode(root));
    final memoria = await carpetaPropia(
        await Directory(p.join(dir, 'lili')).create(recursive: true), 'code-memory',
        p.join('..', 'anticristo', 'code-memory'));
    return File(p.join(memoria.path, '$key.json'));
  }

  @override
  Future<String> recall() async =>
      MemoriaProyecto.leer(await leerMemoria()).tareas.take(5).join('\n');

  @override
  Future<void> remember(String summary) async =>
      escribirMemoria((MemoriaProyecto.leer(await leerMemoria())..hecho(summary)).json());

  @override
  Future<String?> leerMemoria() async {
    final file = await _memory();
    return await file.exists() ? file.readAsString() : null;
  }

  @override
  Future<void> escribirMemoria(String texto) async {
    final file = await _memory();
    await file.parent.create(recursive: true);
    final nuevo = File('${file.path}.tmp');
    await nuevo.writeAsString(texto, flush: true);
    if (!Platform.isWindows) await Process.run('chmod', ['600', nuevo.path]);
    await nuevo.rename(file.path);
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

  String? get _pubspecEnDisco {
    final f = File(p.join(root, 'pubspec.yaml'));
    return f.existsSync() ? f.readAsStringSync() : null;
  }

  /// Paquetes de dentro del proyecto (`packages/x`) con pruebas propias y algo
  /// distinto del original: las de la raíz no los prueban.
  List<String> _paquetes(Map<String, String> contenidos) => sdk == null ? const [] : [
        for (final n in contenidos.keys)
          if (n.endsWith('/pubspec.yaml'))
            if (n.substring(0, n.length - 13) case final d
                when contenidos.keys.any((x) => x.startsWith('$d/test/') && x.endsWith('_test.dart')) &&
                    files.cambios(original).any((c) => c.ruta.startsWith('$d/'))) d
      ];

  /// Pruebas de [paquete] en su carpeta. Sin sus dependencias en la caché no se
  /// pueden ejecutar, y se dice: no es que pasen ni que fallen.
  Future<TestResult> _probarPaquete(Directory tmp, String paquete) async {
    final s = sdk!;
    if (!s.standalone) {
      final r = await _lanzar(tmp.path, s.resolver, null, 6000, paquete);
      if (r.codigo != 0) {
        return (passed: true, output: 'Sin ejecutar las pruebas de $paquete: le faltan dependencias. '
            'Con conexión, ejecuta en esa carpeta «${s.flutter ? 'flutter' : 'dart'} pub get».');
      }
    }
    final flutter = SdkWorkspace.esFlutter(files.names.contains('$paquete/pubspec.yaml')
        ? files.contents('$paquete/pubspec.yaml') : '');
    final r = await _run(tmp.path, flutter ? s.command : [s.dart, 'test', '-r', 'expanded'], null, paquete);
    return (passed: r.passed, output: '$paquete:\n${r.output}');
  }

  static const _maxAuxiliares = 200 * 1024 * 1024;
  HerramientasProyecto? _herramientas;
  List<Herramienta> get _ejecutores =>
      _aislado && sdk == null ? _alDia()?.lista ?? const [] : const [];

  /// El agente puede crear el `go.mod` o la primera prueba: entonces hay que
  /// volver a mirar con qué se prueba.
  HerramientasProyecto? _alDia() {
    final ahora = files.created.join('\n');
    if (_herramientas != null && ahora != _creados) {
      _creados = ahora;
      _herramientas = _detectar();
    }
    return _herramientas;
  }

  String _creados = '';
  HerramientasProyecto _detectar() => HerramientasProyecto(
      root, null, (n) => files.names.contains(n) ? files.contents(n) : null)
    ..detectar(files.names);

  /// Con qué se prueban exactamente estos archivos, que pueden no ser los del
  /// proyecto (una prueba más, o el código de antes). En C, Java y TypeScript la
  /// orden lleva los nombres de las pruebas.
  List<Herramienta> _ejecutoresDe(Map<String, String> contenidos) {
    if (!_aislado || sdk != null) return const [];
    final n = files.names;
    if (contenidos.length == n.length && n.every(contenidos.containsKey)) return _ejecutores;
    return (HerramientasProyecto(root, null, (x) => contenidos[x])
          ..detectar(contenidos.keys)).lista;
  }

  @override
  String get suite => !canTest ? 'Copias locales' : [
    if (sdk != null) sdk!.label,
    ..._ejecutores.map((h) => h.nombre),
    if (_unittest) 'unittest',
    if (_nodeTestPropio) _nodeReal ? 'node --test' : 'QuickJS',
  ].join(' + ');

  @override
  bool editable(String name) => files.created.contains(name) ||
      (_baseline.containsKey(name) && (files.autorizados.contains(name) || !Proteccion.vedadoAlAgente(name) &&
      !_nodeTest.hasMatch(name)));

  @override
  bool editableAMano(String name) =>
      files.names.contains(name) && !Proteccion.esGenerado(name);

  @override
  String original(String name) => _baseline[name] ?? '';

  @override
  Iterable<String> get nombresRecursos => _auxiliares;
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
    int turno(String n) => sdk == null
        ? codigo(n) ? 0 : 1
        : RegExp(r'^(lib|test|bin)/.*\.dart$').hasMatch(n) ? 0
        : !n.contains('/') ? 1
        : n.endsWith('.dart') ? 2
        : codigo(n) ? 3 : 4;
    final turnos = {for (final n in rutas) n: turno(n)};
    rutas.sort((a, b) => turnos[a] == turnos[b] ? a.compareTo(b) : turnos[a]! - turnos[b]!);
    if (sdk != null) _sinAjenos(rutas);
    var omitidos = 0;
    var secretos = 0;
    for (final name in rutas) {
      final file = File(p.join(root, name));
      final size = await file.length();
      if (size > maxBytesArchivo || _bytes + size > maxBytesEscritorio ||
          files.names.length >= files.limit) {
        if (sdk == null) _auxiliares.add(name);
        omitidos++;
        continue;
      }
      final data = await file.readAsBytes();
      final text = ZipProyecto.decodificar(data);
      if (text == null) {
        if (sdk == null) _auxiliares.add(name);
        // Una imagen sin extensión conocida no es una fuente que falte.
        if (!data.contains(0)) omitidos++;
        continue;
      }
      if (FiltroFuentes.contieneSecreto(text)) {
        secretos++;
        _conSecretos[name] = FiltroFuentes.sinSecretos(text);
        continue;
      }
      _bytes += size;
      files.add(name, text);
      _baseline[name] = text;
    }
    if (sdk == null && _aislado) {
      final h = _herramientas = _detectar();
      if (!python && !node || h.lista.isNotEmpty) avisos.addAll(h.faltan);
    }
    if (omitidos > 0) avisos.add('$omitidos archivo(s) grandes o no legibles no se han indexado: el modelo no los verá.');
    if (secretos > 0) {
      avisos.add('$secretos archivo(s) con posibles credenciales no se han abierto.');
    }
  }

  /// Un paquete puede llevar dentro una biblioteca entera de C o de C++. No es lo
  /// que se programa aquí, y llenaría el índice y la búsqueda.
  void _sinAjenos(List<String> rutas) {
    String grupo(String n) => n.split('/').take(3).join('/');
    final cuenta = <String, int>{};
    bool dudoso(String n) => !n.endsWith('.dart') && n.split('/').length > 3;
    for (final n in rutas.where(dudoso)) {
      cuenta[grupo(n)] = (cuenta[grupo(n)] ?? 0) + 1;
    }
    cuenta.removeWhere((_, n) => n < 200);
    if (cuenta.isEmpty) return;
    rutas.removeWhere((n) => dudoso(n) && cuenta.containsKey(grupo(n)));
    avisos.add('No se ha indexado ${cuenta.keys.join(', ')}: parece código de terceros. '
        'Para trabajar en él, abre esa carpeta.');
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
      // Código de otros que viaja con el proyecto: se compila, no se edita.
      if (sdk != null && name == 'third_party') continue;
      if (entry is Directory) {
        // Lo que compila .NET: traería código generado y rutas del equipo.
        if (const {'bin', 'obj'}.contains(p.basename(name)) &&
            dir.listSync().any((e) => e.path.endsWith('.csproj'))) {
          continue;
        }
        if (_filtro.carpeta(name)) await _recorrer(entry, rutas);
      } else if (entry is File && _filtro.fichero(name)) {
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
    final ejecutores = _ejecutoresDe(contenidos);
    if (!canTest && ejecutores.isEmpty) {
      if (puedeProbar) {
        return (passed: false, output: 'Todavía no hay pruebas en el proyecto.');
      }
      throw UnsupportedError('Pruebas no disponibles');
    }
    final conNode = _nodeTestPropio && contenidos.keys.any(_nodeTest.hasMatch);
    // Lo que se prueba puede no ser el proyecto entero: un ejemplo suelto en unittest de
    // un proyecto que usa pytest.
    final conPython = sdk == null && _python && !ejecutores.any((h) => h.nombre == 'pytest') &&
        contenidos.keys.any(RegExp(r'^tests/(?:.*/)?test_[^/]*\.py$').hasMatch);
    if (sdk == null && !conPython && ejecutores.isEmpty && _quickjs && contenidos.keys.any(JsLocal.esPrueba.hasMatch)) {
      _cancelled = false;
      return JsLocal.probar(contenidos);
    }
    _cancelled = false;
    final tmp = await copiar(contenidos);
    try {
      final logs = <String>[];
      for (final h in ejecutores) {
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
        if (sdk == null && conPython) [_exePython!, '-B', '-m', 'unittest', 'discover', '-s', 'tests'],
        if (sdk == null && conNode && AislamientoWindows.node != null) AislamientoWindows.ordenNode(
          AislamientoWindows.pruebasNode(contenidos.keys.where(_nodeTest.hasMatch))) else if (sdk == null && conNode && _nodeReal) [_exeNode!, '--test', '--test-reporter=tap',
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
      for (final d in _paquetes(contenidos)) {
        if (_cancelled) throw StateError('Cancelado');
        final r = await _probarPaquete(tmp, d);
        logs.add(r.output);
        if (!r.passed) return (passed: false, output: logs.join('\n'));
      }
      if (conNode && _quickjs) {
        final result = await JsLocal.probar(contenidos);
        logs.add(result.output);
        if (!result.passed) return (passed: false, output: logs.join('\n'));
      }
      if (logs.isEmpty) return (passed: false, output: 'Todavía no hay pruebas en el proyecto.');
      return (passed: true, output: logs.join('\n'));
    } finally {
      await tmp.delete(recursive: true);
    }
  }

  @override
  Future<String?> guionPython(String guion, Map<String, String> contenidos) async {
    if (sinSdk || !_python) return null;
    _cancelled = false;
    final tmp = await copiar({...contenidos, _guion: guion});
    try {
      return (await _lanzar(tmp.path,
          [_exePython!, '-B', _guion], null, 200000)).salida;
    } finally {
      await tmp.delete(recursive: true);
    }
  }
  static const _guion = 'lili_testigo.py';

  /// Archivos que Code no abre por llevar credenciales, con ellas tapadas.
  final Map<String, String> _conSecretos = {};

  @override
  Future<Map<String, String>> paraRevisar() async {
    final flujos = Directory(p.join(root, '.github', 'workflows'));
    final rutas = [
      ..._auxiliares.where((n) => FiltroFuentes.paraRevisar(n)),
      if (flujos.existsSync())
        for (final f in flujos.listSync(followLinks: false))
          if (f is File && FiltroFuentes.paraRevisar('.github/workflows/${p.basename(f.path)}'))
            '.github/workflows/${p.basename(f.path)}',
    ];
    final out = {..._conSecretos};
    for (final n in rutas) {
      final f = File(p.join(root, n));
      if (await f.length() > maxBytesBloqueo) continue;
      final t = ZipProyecto.decodificar(await f.readAsBytes());
      if (t != null) out[n] = t;
    }
    return out;
  }

  /// `node_modules` del proyecto si en Windows hay que copiarla para Jest o Mocha.
  String? get _modulosWindows => !Platform.isWindows ? null : _ejecutores
      .expand((h) => h.montajes.entries)
      .where((m) => m.value == '/work/node_modules')
      .firstOrNull?.key;

  /// Copia desechable con [contenidos] y los archivos auxiliares del proyecto.
  /// [completa]: con lo que hace falta para compilar la app, no solo probarla.
  Future<Directory> copiar(Map<String, String> contenidos, {bool completa = false}) async {
    // En Windows, junto a la copia de node_modules: Node la encuentra al subir de carpeta.
    final base = _modulosWindows == null
        ? Directory.systemTemp
        : await Directory(p.join(herramientas.cache().path, 'copia')).create(recursive: true);
    final tmp = await base.createTemp('lili-');
    try {
      for (final entry in contenidos.entries) {
        if (_cancelled) throw StateError('Cancelado');
        final file = File(p.join(tmp.path, entry.key));
        await file.parent.create(recursive: true);
        await file.writeAsString(entry.value);
      }
      if (sdk != null) {
        await sdk!.prepare(tmp, completa: completa,
            indexados: {..._baseline.keys, ...contenidos.keys, ..._conSecretos.keys},
            cambiaPubspec: contenidos['pubspec.yaml'] != _pubspecEnDisco);
        await _resolver(tmp);
      }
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
      return tmp;
    } catch (_) {
      await tmp.delete(recursive: true);
      rethrow;
    }
  }

  static final _dart = RegExp(r'^\s*error\s+(-|•)', multiLine: true);

  @override
  bool get puedeComprobar => _aislamiento && !sinSdk && (sdk != null || _comprobaciones(files.names).isNotEmpty);

  HerramientasProyecto get herramientas => _herramientas ??= HerramientasProyecto(root);
  List<Comprobacion> _comprobaciones(Iterable<String> rutas) =>
      Comprobador.para(herramientas, rutas, files.names);

  @override
  Future<TestResult?> comprobar() async {
    if (!_aislamiento || sinSdk || !files.conCambios) return null;
    final ahora = {for (final n in files.names) n: files.contents(n)};
    _cancelled = false;
    final despues = await _comprobarCon(ahora);
    if (despues == null || despues.passed) return despues;
    // Un proyecto puede no compilar aquí por algo ajeno al cambio (falta una
    // dependencia): solo cuentan los errores que antes no estaban.
    final antes = await _comprobarCon({
      for (final n in files.names.followedBy(files.deleted))
        if (!files.created.contains(n)) n: original(n)
    });
    // Idéntico al de antes: no dice nada del cambio.
    if (antes?.output == despues.output) return null;
    final nuevos = Comprobador.nuevos(antes?.output ?? '', despues.output);
    return nuevos.isEmpty
        ? (passed: true, output: despues.output)
        : (passed: false, output: nuevos.take(30).join('\n'));
  }

  Future<TestResult?> _comprobarCon(Map<String, String> contenidos) async {
    final cambiados = files.modified.where(contenidos.containsKey).toList();
    final dart = sdk != null && cambiados.any((n) => n.endsWith('.dart'));
    final lista = sdk == null ? _comprobaciones(cambiados) : const <Comprobacion>[];
    if (!dart && lista.isEmpty) return null;
    final tmp = await copiar(contenidos);
    final salida = <String>[];
    var bien = true;
    try {
      if (dart) {
        final r = await _lanzar(tmp.path, [sdk!.dart, 'analyze', '--no-fatal-warnings',
          ...cambiados.where((n) => n.endsWith('.dart'))], null, 200000);
        final errores = r.salida.split('\n').where(_dart.hasMatch);
        if (errores.isNotEmpty) bien = false;
        salida.addAll(errores);
      }
      for (final c in lista) {
        for (final orden in c.ordenes) {
          final r = await _lanzar(tmp.path, orden, Herramienta(c.nombre, orden, RegExp(''),
              montajes: c.entorno.montajes, entorno: c.entorno.variables), 200000);
          if (r.codigo == 0 || Comprobacion.ajeno(r.salida)) continue;
          bien = false;
          final s = (c.nombre == 'cargo check' ? Comprobador.sinAvisos(r.salida) : r.salida).trim();
          salida.add(s.isEmpty ? '${c.nombre}: ${orden.last} no es válido' : s);
        }
      }
      return (passed: bien, output: salida.join('\n').replaceAll('/work/', ''));
    } finally {
      await tmp.delete(recursive: true);
    }
  }

  Future<TestResult> _run(String dir, List<String> command, [Herramienta? h, String carpeta = '']) async {
    final (codigo: code, salida: output, diagnostico: diagnostic) =
        await _lanzar(dir, command, h, 6000, carpeta);
    final count = RegExp(r'Ran (\d+) tests?').firstMatch(output);
    final skipped = RegExp(r'skipped=(\d+)').firstMatch(output);
    final ran = h != null ? h.exito.hasMatch(output)
        : sdk != null ? sdk!.passed(output) : command.contains('unittest')
        ? int.parse(count?.group(1) ?? '0') > int.parse(skipped?.group(1) ?? '0')
        : RegExp(r'# pass [1-9]').hasMatch(output);
    final passed = code == 0 && ran;
    return (
      passed: passed,
      output: 'exit=$code\n${passed ? output : resumirFallo(output, diagnostic)}'
    );
  }

  Future<({int codigo, String salida, String diagnostico})> _lanzar(String dir, List<String> command,
      [Herramienta? h, int maximo = 6000, String carpeta = '']) async {
    if (AislamientoWindows.disponible) {
      final modulos = h == null ? null : _modulosWindows;
      if (modulos != null) {
        await AislamientoWindows.copiarModulos(modulos, p.join(herramientas.cache().path, 'node_modules'));
      }
      final r = h == null
          ? await AislamientoWindows.ejecutar(dir, command, cancelado: () => _cancelled)
          : command.first == AislamientoWindows.go
              ? await AislamientoWindows.probarGo(dir, h.entorno, cancelado: () => _cancelled)
              : await AislamientoWindows.ejecutar(dir, command, cancelado: () => _cancelled,
                  maximo: Duration(seconds: modulos == null ? 40 : 420), variables: h.entorno);
      final s = r.salida;
      return (
        codigo: r.codigo,
        salida: s.length > maximo ? s.substring(s.length - maximo) : s,
        diagnostico: ''
      );
    }
    if (AislamientoMac.disponible) {
      final r = await AislamientoMac.ejecutar(dir, command, cancelado: () => _cancelled,
          montajes: h?.montajes ?? const {}, variables: h?.entorno ?? const {},
          cache: h == null ? null : herramientas.cache().path, escribir: h != null,
          maximo: Duration(seconds: h == null ? 40 : 420));
      final s = r.salida, i = s.indexOf('[E]');
      return (
        codigo: r.codigo,
        salida: s.length > maximo ? s.substring(s.length - maximo) : s,
        diagnostico: i < 0 ? '' : s.substring(s.lastIndexOf('\n', i) + 1)
      );
    }
    // bwrap necesita que el punto de montaje exista en la copia.
    for (final d in h?.montajes.values ?? const <String>[]) {
      if (p.isWithin('/work', d)) {
        await Directory(p.join(dir, p.relative(d, from: '/work'))).create(recursive: true);
      }
    }
    final compila = sdk != null || h != null;
    final proc = await Process.start('/usr/bin/prlimit', Aislamiento.argumentos(
        dir, command,
        limites: compila
            ? ['--cpu=400', '--nproc=768', '--fsize=536870912']
            : ['--cpu=25', '--nproc=256', '--fsize=8388608', '--as=2147483648'],
        escribir: h != null || sdk != null, carpeta: carpeta,
        extra: [
          if (sdk != null) ...sdk!.mounts(dir),
          if (h != null) ...[
            '--bind', herramientas.cache().path, '/cache',
            for (final m in h.montajes.entries) ...['--ro-bind', m.key, m.value],
          ],
        ]),
        includeParentEnvironment: false,
        environment: {...Aislamiento.entorno, ...?sdk?.environment, ...?h?.entorno});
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
      if (output.length > maximo) output = output.substring(output.length - maximo);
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
      if ((code == 127 && h == null) || output.contains('bwrap:') || output.contains('prlimit:')) {
        throw StateError(output);
      }
      if (sdk?.flutter ?? false) output = output.replaceAll(_ruidoFlutter, '');
      return (codigo: code, salida: output, diagnostico: diagnostic);
    } finally {
      timer.cancel();
      _active = null;
    }
  }

  /// Flutter avisa de que no puede escribir en su carpeta: está montada en solo
  /// lectura a propósito y no dice nada del proyecto.
  static final _ruidoFlutter = RegExp(
      r'^(The new artifact .*was downloaded, but Flutter failed.*|\s*Woah! You appear.*|\s*We strongly recommend.*|Wasm dry run.*|Use --no-wasm.*)\n', multiLine: true);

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
    final cambios = files.cambios(original);
    for (final c in cambios) {
      if (Proteccion.esGenerado(c.ruta)) throw StateError('Archivo protegido: ${c.ruta}');
      c.tipo == TipoCambio.nuevo ? _nuevo(c.ruta) : _check(c.ruta);
    }
    // Todo o nada: primero se escribe al lado, y si al ponerlo en su sitio falla
    // algo se vuelve a lo que había.
    final temporales = <Directory>[];
    final listos = <String, File>{};
    final hechos = <Cambio>[];
    try {
      for (final c in cambios) {
        if (c.despues == null) continue;
        final destino = File(p.join(root, c.ruta));
        destino.parent.createSync(recursive: true);
        final tmp = destino.parent.createTempSync('.lili-');
        temporales.add(tmp);
        final f = listos[c.ruta] = File(p.join(tmp.path, 'new'));
        if (c.antes != null) destino.copySync(f.path); // conserva los permisos
        f.writeAsStringSync(c.despues!, flush: true);
      }
      for (final c in cambios) {
        final destino = c.tipo == TipoCambio.nuevo ? _nuevo(c.ruta) : _check(c.ruta);
        c.despues == null ? destino.deleteSync() : listos[c.ruta]!.renameSync(destino.path);
        hechos.add(c);
      }
    } catch (e) {
      final quedan = <String>[];
      for (final c in hechos.reversed) {
        try {
          final f = File(p.join(root, c.ruta));
          c.antes == null ? f.deleteSync() : f.writeAsStringSync(c.antes!, flush: true);
        } catch (_) {
          quedan.add(c.ruta);
        }
      }
      throw StateError(quedan.isEmpty
          ? 'No se ha guardado nada. $e'
          : 'Han quedado a medias: ${quedan.join(', ')}. $e');
    } finally {
      for (final t in temporales) {
        try {
          t.deleteSync(recursive: true);
        } on FileSystemException {
          // Un antivirus la tiene abierta: lo guardado está bien y no se anula por esto.
        }
      }
    }
    for (final c in cambios) {
      c.despues == null ? _baseline.remove(c.ruta) : _baseline[c.ruta] = c.despues!;
      files.guardado(c.ruta);
    }
  }

  @override
  Future<List<String>> sincronizar() async {
    final suyos = {for (final c in files.cambios(original)) c.ruta: c.tipo};
    final traer = <String, (String?, String?)>{}; // ruta → (disco, copia)
    for (final n in _baseline.keys.toList()) {
      final f = File(p.join(root, n));
      final hay = f.existsSync();
      if (hay && f.resolveSymbolicLinksSync() != f.path) throw StateError('Fuera del proyecto: $n');
      final t = hay ? ZipProyecto.decodificar(await f.readAsBytes()) : null;
      if (hay && t == null || t == _baseline[n]) continue;
      if (t != null && FiltroFuentes.contieneSecreto(t)) {
        throw StateError('$n tiene ahora posibles credenciales. Vuelve a abrir el proyecto.');
      }
      if (!suyos.containsKey(n)) {
        traer[n] = (t, t);
        continue;
      }
      if (t == null || suyos[n] == TipoCambio.borrado) {
        throw StateError(t == null
            ? '$n ya no está en el proyecto y aquí lo has cambiado.'
            : '$n ha cambiado en el proyecto y aquí lo has borrado.');
      }
      final u = Fusion.unir(_baseline[n]!, files.contents(n), t);
      if (u.choques.isNotEmpty) {
        throw StateError('$n ha cambiado en el proyecto en lo mismo que aquí '
            '(línea ${u.choques.map((c) => c.linea).join(', ')}).');
      }
      traer[n] = (t, u.texto);
    }
    traer.forEach((n, v) {
      final (disco, copia) = v;
      disco == null ? _baseline.remove(n) : _baseline[n] = disco;
      suyos.containsKey(n) ? files.updateCopy(n, copia!, disco!) : files.refrescar(n, disco);
    });
    return traer.keys.toList();
  }
}
