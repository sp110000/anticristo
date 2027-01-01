// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/herramientas_proyecto.dart
//
// Qué puede ejecutar las pruebas de un proyecto en este equipo. Los comandos
// son fijos y están escritos aquí: ni el modelo ni el proyecto los eligen
// (`scripts` de package.json, por ejemplo, no se ejecuta). Todo corre dentro de
// Bubblewrap, sin red y con las dependencias montadas en solo lectura.

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'aislamiento_mac.dart';
import 'aislamiento_windows.dart';
import 'guiones_prueba.dart';
import 'lenguajes.dart';
import 'repository.dart' show Proteccion;

class Herramienta {
  final String nombre;
  final List<String> comando;

  /// Carpetas del equipo visibles en solo lectura: origen → destino.
  final Map<String, String> montajes;
  final Map<String, String> entorno;

  /// Con código 0, ¿se ejecutó al menos una prueba?
  final RegExp exito;
  const Herramienta(this.nombre, this.comando, this.exito,
      {this.montajes = const {}, this.entorno = const {}});
}

/// Un ejecutable del equipo y lo que hay que montarle y definirle.
typedef Entorno = ({String exe, Map<String, String> montajes, Map<String, String> variables});

class HerramientasProyecto {
  final String root;
  final Map<String, String> env;

  /// Texto de la copia de trabajo: lo que el agente ha creado aún no está en
  /// el disco.
  final String? Function(String ruta)? copia;
  HerramientasProyecto(String root, [Map<String, String>? env, this.copia])
      : root = Directory(root).resolveSymbolicLinksSync(),
        env = env ?? Platform.environment;

  final List<Herramienta> lista = [];

  /// Lo que falta para probar el proyecto, en frases para la persona.
  final List<String> faltan = [];

  bool hay(String ruta) =>
      copia?.call(ruta) != null ||
      FileSystemEntity.typeSync(p.join(root, ruta)) !=
      FileSystemEntityType.notFound;

  /// Carpeta de dependencias real, dentro del proyecto. Un enlace simbólico
  /// podría montar en el aislamiento cualquier carpeta de la persona.
  bool carpeta(String ruta) {
    final d = Directory(p.join(root, ruta));
    return FileSystemEntity.typeSync(d.path, followLinks: false) ==
            FileSystemEntityType.directory &&
        p.isWithin(root, d.resolveSymbolicLinksSync());
  }

  String lee(String ruta) {
    if (copia?.call(ruta) case final t?) return t;
    final f = File(p.join(root, ruta));
    return f.existsSync() && f.lengthSync() < 500000 ? f.readAsStringSync() : '';
  }

  /// Ejecutable real de [nombre] en el PATH; nunca uno de dentro del proyecto.
  String? buscar(String nombre) {
    if (Platform.isWindows) {
      return switch (nombre) {
        'go' => AislamientoWindows.go,
        'node' => AislamientoWindows.node,
        _ => null,
      };
    }
    for (final d in {...(env['PATH'] ?? '').split(':'), if (Platform.isMacOS) ...AislamientoMac.rutas}) {
      if (!d.startsWith('/')) continue;
      final f = File('$d/$nombre');
      if (!f.existsSync()) continue;
      final real = Platform.isMacOS ? AislamientoMac.real(f.path) : f.resolveSymbolicLinksSync();
      if (real == null) continue;
      if (real == root || p.isWithin(root, real)) continue;
      // El driver de Swift decide qué hacer por el nombre con que se le llama.
      final mismo = p.join(p.dirname(real), nombre);
      if (nombre.startsWith('swift') && File(mismo).existsSync()) return mismo;
      return real;
    }
    return null;
  }

  /// Montaje de la instalación que contiene [ejecutable] (`<base>/bin/x`).
  Map<String, String>? _instalacion(String ejecutable) {
    if (Platform.isWindows) return const {}; // el aislamiento ya la ve
    final base = p.dirname(p.dirname(ejecutable));
    if (p.isWithin('/usr', ejecutable)) return const {};
    if (base == '/' || base == env['HOME'] || base.split('/').length < 3) {
      return null;
    }
    return {base: base};
  }

  void detectar(Iterable<String> archivos) {
    final n = archivos.toSet();
    bool alguno(RegExp r) => n.any(r.hasMatch);
    if (Platform.isWindows || Platform.isMacOS) {
      // Solo lo que se ha probado dentro del aislamiento de cada uno.
      final aqui = Platform.isWindows ? 'Windows' : 'macOS';
      if (hay('go.mod')) _go();
      if (!hay('package.json') || !_node()) _ts(n);
      if (Platform.isMacOS && alguno(RegExp(r'\.py$'))) _python(n);
      for (final (r, q) in [
        (RegExp(r'(^|/)Cargo\.toml$'), 'Rust'),
        (RegExp(r'\.php$'), 'PHP'),
        (RegExp(r'\.rb$'), 'Ruby'),
        (RegExp(r'\.(java|kt)$'), 'Java y Kotlin'),
        (RegExp(r'\.cs$'), 'C#'),
        (RegExp(r'\.(c|cc|cpp|cxx)$'), 'C y C++'),
      ]) {
        if (alguno(r)) {
          faltan.add('Las pruebas de $q no se ejecutan en $aqui: puedes editar y '
              'exportar; faltará compilar.');
        }
      }
      return;
    }
    if (hay('package.json')) _node();
    if (alguno(RegExp(r'\.py$'))) _python(n);
    if (hay('go.mod')) _go();
    if (hay('Cargo.toml')) _rust();
    if (alguno(RegExp(r'\.csproj$'))) _dotnet(n);
    if (hay('composer.json') || alguno(RegExp(r'\.php$'))) _php();
    if (alguno(RegExp(r'\.rb$'))) _ruby(n);
    if (lista.every((h) => !const {'jest', 'vitest', 'mocha'}.contains(h.nombre))) _ts(n);
    if (hay('pom.xml') || alguno(RegExp(r'^build\.gradle(\.kts)?$'))) {
      _jvm();
    } else if (alguno(RegExp(r'\.java$'))) {
      _java(n);
    }
    if (lista.isEmpty) _make();
    if (lista.isEmpty && alguno(RegExp(r'\.(c|cc|cpp|cxx)$'))) _c(n);
    if (lista.isEmpty && !alguno(_conSuite) && !alguno(_conJvm)) _sueltas(n);
    if (lista.isEmpty) {
      for (final (r, q) in [
        if (!alguno(RegExp(r'\.csproj$'))) (RegExp(r'\.cs$'), 'C# sin proyecto (.csproj)'),
      ]) {
        if (alguno(r)) {
          faltan.add('Las pruebas de $q no se ejecutan aquí: puedes editar y '
              'exportar; faltará compilar.');
        }
      }
    }
  }

  /// Jest, Vitest y Mocha instalados en el proyecto. `node --test` y QuickJS
  /// los lleva [DiskRepo]. Devuelve si el proyecto usa alguno de los tres.
  bool _node() {
    final Map deps;
    try {
      final j = jsonDecode(lee('package.json')) as Map;
      deps = {...?j['dependencies'] as Map?, ...?j['devDependencies'] as Map?};
    } catch (_) {
      return false;
    }
    for (final (paquete, ruta, args, exito) in [
      ('vitest', 'vitest/vitest.mjs', ['run'], RegExp(r'Tests\s+[1-9]\d* passed')),
      ('jest', 'jest/bin/jest.js', ['--ci', '--runInBand', '--watchman=false', '--cacheDirectory=/tmp/jest'],
          RegExp(r'Tests:.*[1-9]\d* passed')),
      ('mocha', 'mocha/bin/mocha.js', <String>[], RegExp(r'[1-9]\d* passing')),
    ]) {
      if (!deps.containsKey(paquete)) continue;
      final node = buscar('node');
      final base = node == null ? null : _instalacion(node);
      if (Platform.isWindows && paquete == 'vitest') {
        // Vite habla con esbuild por una tubería, y el aislamiento no deja abrirlas.
        faltan.add('Las pruebas de Vitest no se ejecutan en Windows: puedes editar y exportar.');
      } else if (Platform.isWindows && carpeta('node_modules/.pnpm')) {
        faltan.add('Las pruebas con pnpm no se ejecutan en Windows: puedes editar y exportar.');
      } else if (node == null || base == null) {
        faltan.add('Falta Node para ejecutar $paquete.');
      } else if (!carpeta('node_modules') || !hay('node_modules/$ruta')) {
        faltan.add('Faltan las dependencias: ejecuta «npm install» en el '
            'proyecto antes de desconectarte.');
      } else {
        lista.add(Herramienta(
            paquete,
            Platform.isWindows
                ? AislamientoWindows.ordenModulo(p.join(cache().path, 'node_modules'), ruta,
                    [for (final a in args) a.replaceFirst('/tmp/', '.tmp-lili/')])
                : [node, 'node_modules/$ruta', ...args],
            exito,
            montajes: {
              ...base,
              p.join(root, 'node_modules'): '/work/node_modules',
            },
            entorno: {'CI': 'true', 'NO_COLOR': '1', 'FORCE_COLOR': '0'}));
      }
      return true;
    }
    return false;
  }

  void _python(Set<String> n) {
    final pruebas = n.where((x) =>
        RegExp(r'(^|/)(test_[^/]*|[^/]*_test)\.py$').hasMatch(x)).toList();
    if (pruebas.isEmpty) return;
    // Un proyecto de unittest en tests/ ya lo lleva DiskRepo.
    final unittest = pruebas.every((x) =>
        x.startsWith('tests/') && lee(x).contains('unittest'));
    if (unittest) return;
    for (final venv in ['.venv', 'venv', '']) {
      if (venv.isNotEmpty && !carpeta(venv)) continue;
      final exe = venv.isEmpty ? buscar('python3') : p.join(root, venv, 'bin', 'python');
      if (exe == null || !File(exe).existsSync()) continue;
      final real = File(exe).resolveSymbolicLinksSync();
      final base = p.isWithin(root, real) ? null : _instalacion(real);
      if (base == null) continue;
      if (venv.isNotEmpty) {
        // Solo se mira el disco: arrancar este Python fuera del aislamiento
        // ejecutaría los .pth del proyecto.
        final lib = Directory(p.join(root, venv, 'lib'));
        if (!lib.existsSync() || !lib.listSync().any((d) =>
            File('${d.path}/site-packages/pytest/__init__.py').existsSync())) {
          continue;
        }
      } else {
        final r = Process.runSync(exe, ['-I', '-c', 'import pytest'],
            workingDirectory: '/', environment: const {},
            includeParentEnvironment: false);
        if (r.exitCode != 0) continue;
      }
      final dir = p.join(root, venv);
      lista.add(Herramienta(
          'pytest',
          [exe, '-B', '-m', 'pytest', '-q', '-p', 'no:cacheprovider'],
          RegExp(r'[1-9]\d* passed'),
          montajes: {...base, if (venv.isNotEmpty) dir: dir},
          entorno: {'PYTHONPATH': n.any((x) => x.startsWith('src/')) ? '/work:/work/src' : '/work'}));
      return;
    }
    faltan.add('Falta pytest para ejecutar las pruebas de Python.');
  }

  void _go() {
    final e = entorno('go');
    if (e == null) {
      faltan.add('Falta Go para compilar y probar.');
      return;
    }
    lista.add(Herramienta('go test', [e.exe, 'test', './...'],
        RegExp(r'^ok\s', multiLine: true), montajes: e.montajes, entorno: e.variables));
  }

  /// Ejecutable del equipo para [nombre] con lo que necesita dentro del
  /// aislamiento: su instalación y sus cachés en solo lectura.
  Entorno? entorno(String nombre) => _entornos[nombre] ??= switch (nombre) {
        'go' => _entornoGo(),
        'cargo' || 'rustc' => _entornoRust(nombre),
        'ruby' => _entornoRuby(),
        'python3' => _entornoPython(),
        'dotnet' => _entornoDotnet(),
        'pwsh' => _entornoPwsh(),
        'cc1obj' => _entornoObjC(),
        _ => _entornoSimple(nombre),
      };
  final _entornos = <String, Entorno?>{};

  /// gcc está casi siempre; su parte de Objective-C, casi nunca.
  Entorno? _entornoObjC() {
    for (final base in ['/usr/libexec/gcc', '/usr/lib/gcc']) {
      final d = Directory(base);
      if (!d.existsSync()) continue;
      for (final f in d.listSync(recursive: true, followLinks: false)) {
        if (p.basename(f.path) == 'cc1obj') return (exe: f.path, montajes: const {}, variables: const {});
      }
    }
    return null;
  }

  Entorno? _entornoSimple(String nombre) {
    final exe = buscar(nombre);
    final base = exe == null ? null : _instalacion(exe);
    if (exe == null || base == null) return null;
    if (Platform.isWindows) return (exe: exe, montajes: const {}, variables: const {});
    // Un compilador reparte sus programas en la misma carpeta (gcc, as, ld).
    // En Debian, la configuración de Java y PHP vive en /etc.
    final etc = {
      for (final d in Directory('/etc').listSync(followLinks: false))
        if (d is Directory &&
            (nombre.startsWith('java') && p.basename(d.path).startsWith('java') ||
                nombre == 'php' && p.basename(d.path) == 'php'))
          d.path: d.path,
      for (final d in Lenguaje.configuracion[nombre] ?? const <String>[])
        if (FileSystemEntity.typeSync(d) != FileSystemEntityType.notFound) d: d,
    };
    return (exe: exe, montajes: {...base, ...etc}, variables: {
      'PATH': '${p.dirname(exe)}:/usr/bin:/bin',
      // Java no encuentra sus bibliotecas si se le cambia el prefijo.
      if (p.basename(p.dirname(exe)) == 'bin' &&
          const {'java', 'javac'}.contains(nombre))
        'JAVA_HOME': p.dirname(p.dirname(exe)),
    });
  }

  /// El Python del entorno virtual del proyecto si lo hay; si no, el del equipo.
  Entorno? _entornoPython() {
    for (final venv in ['.venv', 'venv']) {
      if (!carpeta(venv)) continue;
      final exe = p.join(root, venv, 'bin', 'python');
      if (!File(exe).existsSync()) continue;
      final real = File(exe).resolveSymbolicLinksSync();
      final base = p.isWithin(root, real) ? null : _instalacion(real);
      if (base == null) continue;
      final dir = p.join(root, venv);
      return (exe: exe, montajes: {...base, dir: dir}, variables: const {'PYTHONPATH': '/work'});
    }
    final e = _entornoSimple('python3');
    return e == null ? null
        : (exe: e.exe, montajes: e.montajes, variables: const {'PYTHONPATH': '/work'});
  }

  Entorno? _entornoGo() {
    final go = buscar('go');
    final base = go == null ? null : _instalacion(go);
    if (go == null || base == null) return null;
    if (Platform.isWindows) return _entornoGoWindows(go);
    final mod = env['GOMODCACHE'] ??
        p.join((env['GOPATH'] ?? '${env['HOME']}/go').split(':').first, 'pkg', 'mod');
    return (exe: go,
        montajes: {...base, if (Directory(mod).existsSync()) mod: '/gomod'},
        variables: {
          'GOROOT': p.dirname(p.dirname(go)),
          'GOMODCACHE': '/gomod',
          'GOCACHE': '/cache/go',
          'GOPATH': '/tmp/go',
          'GOPROXY': 'off',
          'GOFLAGS': '-mod=mod',
          'GOTOOLCHAIN': 'local',
          'GOTELEMETRY': 'off',
          'CGO_ENABLED': '0',
        });
  }

  Entorno? _entornoRust(String nombre) {
    var cargo = buscar(nombre);
    if (cargo != null && p.basename(cargo) == 'rustup') {
      final casa = env['RUSTUP_HOME'] ?? '${env['HOME']}/.rustup';
      final f = File('$casa/settings.toml');
      final m = f.existsSync()
          ? RegExp(r'^default_toolchain\s*=\s*"([\w.\-]+)"', multiLine: true)
              .firstMatch(f.readAsStringSync())
          : null;
      final real = File('$casa/toolchains/${m?[1]}/bin/$nombre');
      cargo = m != null && real.existsSync() ? real.resolveSymbolicLinksSync() : null;
    }
    final base = cargo == null ? null : _instalacion(cargo);
    if (cargo == null || base == null) return null;
    final registro = p.join(env['CARGO_HOME'] ?? '${env['HOME']}/.cargo', 'registry');
    return (exe: cargo,
        montajes: {
          ...base,
          if (Directory(registro).existsSync()) registro: '/cargo/registry',
        },
        variables: {
          'PATH': '${p.dirname(cargo)}:/usr/bin:/bin',
          'CARGO_HOME': '/cargo',
          'CARGO_TARGET_DIR': '/cache/target',
        });
  }

  Entorno? _entornoRuby() {
    final ruby = buscar('ruby');
    final base = ruby == null ? null : _instalacion(ruby);
    if (ruby == null || base == null) return null;
    // Ruby busca sus bibliotecas en el prefijo con que se compiló, que
    // puede ser otra carpeta. Es el Ruby del equipo, no el del proyecto.
    final consulta = Process.runSync(
        ruby, ['--disable-gems', '-rrbconfig', '-e', "print RbConfig::CONFIG['prefix']"],
        workingDirectory: '/', environment: const {}, includeParentEnvironment: false);
    final prefijo = '${consulta.stdout}';
    return (exe: ruby,
        montajes: {
          ...base,
          if (consulta.exitCode == 0 &&
              prefijo != root && !p.isWithin(root, prefijo) &&
              Directory('$prefijo/lib/ruby').existsSync())
            ...?_instalacion('$prefijo/bin/ruby'),
        },
        variables: {'LD_LIBRARY_PATH': p.join(p.dirname(p.dirname(ruby)), 'lib')});
  }

  void _rust() {
    final e = entorno('cargo');
    if (e == null) {
      faltan.add('Falta Rust (cargo) para compilar y probar.');
      return;
    }
    lista.add(Herramienta(
        'cargo test', [e.exe, 'test', '--offline', '--color', 'never'],
        RegExp(r'test result: ok\. [1-9]\d* passed'),
        montajes: e.montajes, entorno: e.variables));
  }

  /// xUnit, NUnit, MSTest… en cada proyecto de pruebas, con los paquetes ya descargados.
  void _dotnet(Set<String> n) {
    final pruebas = n.where((x) => x.endsWith('.csproj') &&
        lee(x).contains(RegExp(r'Microsoft\.NET\.Test\.Sdk|<IsTestProject>true'))).toList()..sort();
    final e = entorno('dotnet');
    if (e == null) {
      faltan.add('Falta el SDK de .NET para compilar y probar.');
    } else if (pruebas.isEmpty) {
      return;
    } else if (pruebas.expand((x) => RegExp(r'<PackageReference\s[^>]*Include="([^"$]+)"').allMatches(lee(x)))
        .any((m) => !Directory(p.join(_nuget, m[1]!.toLowerCase())).existsSync())) {
      faltan.add('Faltan las dependencias de .NET: ejecuta «dotnet restore» antes de '
          'desconectarte.');
    } else {
      for (final x in pruebas) {
        lista.add(Herramienta('dotnet test', [e.exe, 'test', x],
            RegExp(r'(Passed|succeeded):\s+[1-9]'), montajes: e.montajes, entorno: e.variables));
      }
    }
  }

  String get _nuget => env['NUGET_PACKAGES'] ?? '${env['HOME']}/.nuget/packages';

  /// .NET deja sus cerrojos en la carpeta personal que diga este archivo. El de verdad no se
  /// enseña: lleva los nombres de quienes usan el equipo.
  String _usuario() {
    final id = RegExp(r'^[UG]id:\s+(\d+)', multiLine: true)
        .allMatches(File('/proc/self/status').readAsStringSync()).map((m) => m[1]).join(':');
    return (File(p.join(cache().path, 'passwd'))
          ..writeAsStringSync('lili:x:$id::/tmp:/bin/sh\n'))
        .path;
  }

  /// PowerShell es un programa de .NET y tiene sus mismas necesidades.
  Entorno? _entornoPwsh() {
    final exe = buscar('pwsh');
    if (exe == null || !Platform.isLinux) return null;
    final base = p.dirname(exe);
    if (base == '/' || base == env['HOME']) return null;
    return (exe: exe, montajes: {
      _usuario(): '/etc/passwd',
      if (!p.isWithin('/usr', exe)) base: base,
    }, variables: {
      'PATH': '$base:/usr/bin:/bin',
      'DOTNET_EnableWriteXorExecute': '0',
      'POWERSHELL_TELEMETRY_OPTOUT': '1',
      'POWERSHELL_UPDATECHECK': 'Off',
    });
  }

  Entorno? _entornoDotnet() {
    final exe = buscar('dotnet');
    if (exe == null || !Platform.isLinux) return null;
    final base = p.dirname(exe);
    if (base == '/' || base == env['HOME']) return null;
    return (exe: exe, montajes: {
      _usuario(): '/etc/passwd',
      if (!p.isWithin('/usr', exe)) base: base,
      if (Directory(_nuget).existsSync()) _nuget: '/nuget',
    }, variables: {
      'PATH': '$base:/usr/bin:/bin',
      'DOTNET_ROOT': base,
      'DOTNET_CLI_HOME': '/tmp',
      'DOTNET_CLI_TELEMETRY_OPTOUT': '1',
      'DOTNET_NOLOGO': '1',
      'DOTNET_CLI_UI_LANGUAGE': 'en',
      // Reserva un archivo de 2 TB en memoria: supera el límite de tamaño y muere.
      'DOTNET_EnableWriteXorExecute': '0',
      'MSBUILDDISABLENODEREUSE': '1',
      'UseSharedCompilation': 'false',
      'NUGET_PACKAGES': '/nuget',
      // Propiedades de MSBuild: compila fuera de la copia y solo usa lo descargado.
      'ArtifactsPath': '/cache/dotnet',
      'RestoreSources': '/tmp',
      'NuGetAudit': 'false',
    });
  }

  void _php() {
    final e = entorno('php');
    if (e == null) {
      faltan.add('Falta PHP para ejecutar las pruebas.');
    } else if (carpeta('vendor') && hay('vendor/phpunit/phpunit/phpunit')) {
      lista.add(Herramienta(
          'phpunit',
          [e.exe, 'vendor/phpunit/phpunit/phpunit', '--do-not-cache-result', '--colors=never'],
          RegExp(r'OK \([1-9]\d* tests?'),
          montajes: {
            ...e.montajes,
            p.join(root, 'vendor'): '/work/vendor',
          }));
    } else {
      faltan.add('Faltan las dependencias de PHP: ejecuta «composer install» '
          'antes de desconectarte.');
    }
  }

  void _ruby(Set<String> n) {
    if (!n.any((x) => RegExp(r'^test/.*(_test|test_[^/]*)\.rb$').hasMatch(x))) return;
    final e = entorno('ruby');
    if (e == null) {
      faltan.add('Falta Ruby para ejecutar las pruebas.');
      return;
    }
    lista.add(Herramienta(
        'minitest',
        [e.exe, '-Ilib', '-Itest', '-e',
          "Dir['./test/**/{*_test,test_*}.rb'].sort.each { |f| require f }"],
        RegExp(r'[1-9]\d* (runs|tests), .*\b0 failures, 0 errors'),
        montajes: e.montajes, entorno: e.variables));
  }

  /// Proyectos cuyas pruebas lleva [DiskRepo]: un guion suelto no las sustituye.
  static final _conSuite = RegExp(r'\.dart$|[._](test|spec)\.[cm]?js$|(^|/)test_[^/]*\.py$|_test\.py$');

  /// Maven y Gradle compilan sus pruebas con sus dependencias: sueltas fallarían siempre.
  static final _conJvm = RegExp(r'^(pom\.xml|build\.gradle(\.kts)?)$');

  /// El resto de lenguajes: cada archivo de prueba es un programa.
  void _sueltas(Set<String> n) {
    for (final a in n.where(Lenguaje.esPrueba).toList()..sort()) {
      final l = Lenguaje.de(a, lee(a));
      if (l?.prueba == null) continue;
      final es = [for (final x in l!.exes) entornoDe(x)];
      if (es.contains(null)) {
        final falta = 'Falta ${l.nombre} (${l.exes.map((x) => x.split('|').first).join(', ')}) '
            'para ejecutar sus pruebas.';
        if (!faltan.contains(falta)) faltan.add(falta);
        continue;
      }
      lista.add(Herramienta(l.nombre, l.orden([for (final e in es) e!.exe], a, companeros(l, a, n, lee)),
          RegExp(''),
          montajes: {for (final e in es) ...e!.montajes},
          entorno: {for (final e in es) ...e!.variables, 'PATH': ruta(es.cast<Entorno>())}));
    }
  }

  /// Dónde buscar los programas que un compilador llama por su cuenta.
  static String ruta(List<Entorno> es) =>
      {for (final e in es) p.dirname(e.exe), '/usr/bin', '/bin'}.join(':');

  /// El primero que esté instalado de «a|b».
  Entorno? entornoDe(String exes) {
    for (final x in exes.split('|')) {
      if (entorno(x) case final e?) return e;
    }
    return null;
  }

  /// El código del proyecto que se compila junto con [a].
  List<String> companeros(Lenguaje l, String a, Iterable<String> n, String Function(String) texto) => [
        for (final x in n)
          if (x != a && !Lenguaje.esPrueba(x) && !Proteccion.esPrueba(x) &&
              _mismo(l, x, texto) &&
              !(l.programa?.hasMatch(texto(x)) ?? false))
            x
      ]..sort();

  static bool _mismo(Lenguaje l, String x, String Function(String) texto) {
    final e = Lenguaje.extension(x);
    return l.extensiones.contains(e) ||
        // Extensiones que comparten dos lenguajes: decide el contenido.
        (e == 'm' || e == 'v') && identical(Lenguaje.de(x, texto(x)), l);
  }

  /// ¿Se podrían ejecutar pruebas de estos archivos cuando las haya?
  bool admitePruebas(Iterable<String> archivos) => archivos.any((n) =>
      switch (p.posix.extension(n)) {
        '.ts' || '.mts' => _nodeConTipos() != null,
        '.java' => entorno('java') != null && entorno('javac') != null,
        '.c' => entorno('gcc') != null,
        '.cc' || '.cpp' || '.cxx' => entorno('g++') != null,
        '.rb' => entorno('ruby') != null,
        _ => !archivos.any(_conSuite.hasMatch) && !archivos.any(_conJvm.hasMatch) &&
            switch (Lenguaje.de(n, lee(n))) {
              final l? when l.prueba != null => l.exes.every((x) => entornoDe(x) != null),
              _ => false,
            },
      });

  /// En Windows Go compila fuera del aislamiento (`AislamientoWindows.probarGo`): usa los
  /// módulos que la persona ya tenga descargados y una caché de compilación aparte.
  Entorno _entornoGoWindows(String go) => (exe: go, montajes: const {}, variables: {
        for (final v in ['GOPATH', 'GOMODCACHE'])
          if (env[v] case final x?) v: x,
        'GOROOT': p.dirname(p.dirname(go)),
        'GOCACHE': p.join(cache().path, 'go'),
        'GOPROXY': 'off',
        'GOWORK': 'off',
        'GOFLAGS': '-mod=mod',
        'GOTOOLCHAIN': 'local',
        'GOTELEMETRY': 'off',
        'CGO_ENABLED': '0',
      });

  /// Node que entiende TypeScript sin compilar (desde la 22.6).
  Entorno? _nodeConTipos() {
    final e = entorno('node');
    if (e == null) return null;
    _versionNode ??= () {
      final r = Process.runSync(e.exe, ['--version'],
          workingDirectory: p.dirname(e.exe),
          environment: {if (Platform.isWindows) 'SystemRoot': env['SystemRoot'] ?? r'C:\Windows'},
          includeParentEnvironment: false);
      final v = RegExp(r'^v(\d+)\.(\d+)').firstMatch('${r.stdout}');
      return v == null ? 0 : int.parse(v[1]!) * 100 + int.parse(v[2]!);
    }();
    return _versionNode! >= 2206 ? e : null;
  }
  int? _versionNode;

  /// TypeScript con `node --test`, sin Jest ni Vitest.
  void _ts(Set<String> n) {
    final pruebas = n.where(RegExp(r'\.(test|spec)\.m?ts$').hasMatch).toList()..sort();
    if (pruebas.isEmpty) return;
    if (Platform.isWindows) {
      if (_nodeConTipos() == null) {
        faltan.add('Falta Node 22.6 o posterior, instalado para todo el equipo, para probar '
            'TypeScript.');
        return;
      }
      lista.add(Herramienta('node --test (TypeScript)', [
        ...AislamientoWindows.ordenNode(['--experimental-strip-types', '--no-warnings']),
        ...AislamientoWindows.pruebasNode(pruebas),
      ], RegExp(r'# pass [1-9]'), entorno: const {'NO_COLOR': '1'}));
      return;
    }
    final conTsx = carpeta('node_modules') && hay('node_modules/tsx/package.json');
    final e = conTsx ? entorno('node') : _nodeConTipos();
    if (e == null) {
      faltan.add('Falta Node 22.6 o posterior para probar TypeScript sin Jest ni Vitest.');
      return;
    }
    lista.add(Herramienta('node --test (TypeScript)', [
      e.exe,
      if (conTsx) ...['--import', 'tsx'] else '--experimental-strip-types',
      '--no-warnings', '--test', '--test-reporter=tap',
      ...pruebas.map((x) => './$x'),
    ], RegExp(r'# pass [1-9]'), montajes: {
      ...e.montajes,
      if (carpeta('node_modules')) p.join(root, 'node_modules'): '/work/node_modules',
    }, entorno: {...e.variables, 'NO_COLOR': '1'}));
  }

  Map<String, String> get _jdk => {
        ...entorno('javac')?.variables ?? entorno('java')?.variables ?? const {},
      };

  /// Maven y Gradle sin red, con las dependencias que ya estén en el equipo.
  /// Nunca se usa el `mvnw` o `gradlew` del proyecto.
  void _jvm() {
    final java = entorno('java');
    if (java == null) {
      faltan.add('Falta Java (JDK) para compilar y probar.');
      return;
    }
    final maven = hay('pom.xml');
    final e = entorno(maven ? 'mvn' : 'gradle') ?? (maven ? null : _gradleDescargado());
    if (e == null) {
      faltan.add('Falta ${maven ? 'Maven' : 'Gradle'} para compilar y probar.');
      return;
    }
    final casa = env['HOME'] ?? '';
    final deps = maven
        ? p.join(casa, '.m2', 'repository')
        : p.join(env['GRADLE_USER_HOME'] ?? p.join(casa, '.gradle'), 'caches', 'modules-2');
    if (!Directory(deps).existsSync()) {
      faltan.add('Faltan las dependencias: ejecuta «${maven ? 'mvn' : 'gradle'} test» una vez '
          'con conexión.');
      return;
    }
    lista.add(Herramienta(maven ? 'mvn test' : 'gradle test',
        maven
            ? [e.exe, '-o', '-B', '-ntp', '-Dstyle.color=never',
                '-Dmaven.repo.local=/cache/m2', '-Dmaven.repo.local.tail=/deps',
                '-Dmaven.repo.local.tail.ignoreAvailability=true', 'test']
            : [e.exe, '--offline', '--no-daemon', '--console=plain', 'test'],
        maven
            ? RegExp(r'Tests run: [1-9]\d*, Failures: 0, Errors: 0')
            : RegExp(r'^> Task (:[\w\-]+)*:test( UP-TO-DATE| FROM-CACHE)?$', multiLine: true),
        montajes: {
          ...java.montajes,
          ...e.montajes,
          deps: maven ? '/deps' : '/deps/modules-2',
        },
        entorno: {
          ..._jdk,
          'PATH': '${p.dirname(java.exe)}:/usr/bin:/bin',
          if (maven) 'MAVEN_OPTS': '-Duser.home=/tmp'
          else ...{'GRADLE_USER_HOME': '/cache/gradle', 'GRADLE_RO_DEP_CACHE': '/deps'},
        }));
  }

  /// El Gradle que ya descargó un `gradlew` en este equipo.
  Entorno? _gradleDescargado() {
    final d = Directory(p.join(env['GRADLE_USER_HOME'] ?? '${env['HOME']}/.gradle', 'wrapper', 'dists'));
    if (!d.existsSync()) return null;
    final todos = [
      for (final v in d.listSync(followLinks: false).whereType<Directory>())
        for (final h in v.listSync(followLinks: false).whereType<Directory>())
          for (final g in h.listSync(followLinks: false).whereType<Directory>())
            if (File(p.join(g.path, 'bin', 'gradle')).existsSync()) g.path
    ]..sort();
    return todos.isEmpty ? null
        : (exe: p.join(todos.last, 'bin', 'gradle'), montajes: {todos.last: todos.last}, variables: const {});
  }

  void _java(Set<String> n) {
    final pruebas = n.where((x) =>
        RegExp(r'(^|/)(Test\w+|\w+Tests?)\.java$').hasMatch(x)).toList()..sort();
    if (pruebas.isEmpty) return;
    final java = entorno('java'), javac = entorno('javac');
    if (java == null || javac == null) {
      faltan.add('Falta Java (JDK) para compilar y probar.');
      return;
    }
    final conJunit = pruebas.any((x) => lee(x).contains('org.junit'));
    final consola = conJunit ? _consolaJunit() : null;
    if (conJunit && consola == null) {
      faltan.add('Las pruebas usan JUnit: hace falta Maven o Gradle, o la consola de JUnit en ~/.m2.');
      return;
    }
    final clases = [
      for (final x in pruebas)
        if (lee(x) case final t when RegExp(r'\bstatic\s+void\s+main\s*\(').hasMatch(t))
          [
            if (RegExp(r'^\s*package\s+([\w.]+)\s*;', multiLine: true).firstMatch(t) case final m?) m[1]!,
            p.posix.basenameWithoutExtension(x),
          ].join('.')
    ];
    if (consola == null && clases.isEmpty) return;
    lista.add(Herramienta(consola == null ? 'java' : 'junit',
        ['/bin/sh', '-c', consola == null ? GuionesPrueba.java : GuionesPrueba.junit, 'sh',
          java.exe, javac.exe, if (consola != null) '/deps/junit.jar' else ...clases],
        consola == null
            ? RegExp(r'^[1-9]\d* pruebas de Java pasan$', multiLine: true)
            : RegExp(r'\[ +[1-9]\d* tests successful'),
        montajes: {...java.montajes, ...javac.montajes, if (consola != null) consola: '/deps/junit.jar'},
        entorno: javac.variables));
  }

  String? _consolaJunit() {
    final d = Directory(p.join(env['HOME'] ?? '', '.m2', 'repository', 'org', 'junit',
        'platform', 'junit-platform-console-standalone'));
    if (!d.existsSync()) return null;
    final jars = d.listSync(recursive: true, followLinks: false)
        .map((f) => f.path).where((f) => f.endsWith('.jar')).toList()..sort();
    return jars.lastOrNull;
  }

  /// CMake con CTest o, sin él, un programa por archivo de prueba.
  void _c(Set<String> n) {
    final compilador = entorno('gcc') ?? entorno('g++');
    if (compilador == null) {
      faltan.add('Falta un compilador de C (gcc) para compilar y probar.');
      return;
    }
    final variables = {'PATH': compilador.variables['PATH']!,
      // Dentro del aislamiento no se puede mirar otro proceso.
      'ASAN_OPTIONS': 'detect_leaks=0'};
    if (RegExp(r'^\s*(enable_testing|include\s*\(\s*CTest)', multiLine: true, caseSensitive: false)
        .hasMatch(lee('CMakeLists.txt'))) {
      if (entorno('cmake') case final e?) {
        lista.add(Herramienta('ctest', ['/bin/sh', '-c', GuionesPrueba.cmake],
            RegExp(r'100% tests passed, 0 tests failed out of [1-9]'),
            montajes: {...compilador.montajes, ...e.montajes},
            entorno: {...variables, 'PATH': '${p.dirname(e.exe)}:${variables['PATH']}'}));
      } else {
        faltan.add('Falta CMake para compilar y probar.');
      }
      return;
    }
    final pruebas = n.where((x) =>
        RegExp(r'(^|/)(test_[^/]*|[^/]*_test)\.(c|cc|cpp|cxx)$').hasMatch(x)).toList()..sort();
    if (pruebas.isEmpty) return;
    lista.add(Herramienta('gcc', ['/bin/sh', '-c', GuionesPrueba.c, 'sh', ...pruebas.map((x) => './$x')],
        RegExp(r'^[1-9]\d* pruebas de C pasan$', multiLine: true),
        montajes: compilador.montajes, entorno: variables));
  }

  /// Último recurso: el objetivo `test` de un Makefile del proyecto.
  void _make() {
    final m = RegExp(r'^(test|check)\s*:', multiLine: true).firstMatch(lee('Makefile'));
    if (m == null) return;
    final make = buscar('make');
    if (make == null || _instalacion(make) == null) {
      faltan.add('Falta make para compilar y probar.');
      return;
    }
    lista.add(Herramienta('make ${m[1]}', [make, m[1]!], RegExp('')));
  }

  /// Caché de compilación propia de este proyecto. Solo la escribe el código
  /// aislado; nunca se comparte con las cachés de la persona.
  Directory cache() {
    final base = Platform.isWindows
        ? env['LOCALAPPDATA'] ?? Directory.systemTemp.path
        : env['XDG_CACHE_HOME'] ?? '${env['HOME']}/.cache';
    final todas = Directory(p.join(base, 'lili', 'code-build'));
    final d = Directory(p.join(todas.path,
        '${sha256.convert(utf8.encode(root))}'.substring(0, 24)));
    d.createSync(recursive: true);
    // La marca dice cuándo se usó: la fecha de la carpeta no cambia al compilar
    // dentro.
    File(p.join(d.path, '.usada')).writeAsStringSync('');
    if (_repasada != todas.path) {
      _repasada = todas.path;
      _borrarOlvidadas(todas);
    }
    return d;
  }

  /// Carpeta de cachés ya repasada en esta ejecución.
  static String? _repasada;

  /// Las de proyectos que llevan 30 días sin usarse. Solo las que llevan nuestra
  /// marca y nuestro nombre; se rehacen solas al volver a compilar.
  static void _borrarOlvidadas(Directory todas) {
    for (final c in todas.listSync(followLinks: false).whereType<Directory>()) {
      final marca = File(p.join(c.path, '.usada'));
      if (!RegExp(r'^[0-9a-f]{24}$').hasMatch(p.basename(c.path)) ||
          !marca.existsSync() ||
          DateTime.now().difference(marca.lastModifiedSync()).inDays < 30) {
        continue;
      }
      try {
        c.deleteSync(recursive: true);
      } on FileSystemException {
        // Go deja carpetas de solo lectura: se queda para otra vez.
      }
    }
  }
}
