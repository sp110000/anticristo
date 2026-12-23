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

class HerramientasProyecto {
  final String root;
  final Map<String, String> env;
  HerramientasProyecto(String root, [Map<String, String>? env])
      : root = Directory(root).resolveSymbolicLinksSync(),
        env = env ?? Platform.environment;

  final List<Herramienta> lista = [];

  /// Lo que falta para probar el proyecto, en frases para la persona.
  final List<String> faltan = [];

  bool _hay(String ruta) =>
      FileSystemEntity.typeSync(p.join(root, ruta)) !=
      FileSystemEntityType.notFound;

  /// Carpeta de dependencias real, dentro del proyecto. Un enlace simbólico
  /// podría montar en el aislamiento cualquier carpeta de la persona.
  bool _carpeta(String ruta) {
    final d = Directory(p.join(root, ruta));
    return FileSystemEntity.typeSync(d.path, followLinks: false) ==
            FileSystemEntityType.directory &&
        p.isWithin(root, d.resolveSymbolicLinksSync());
  }

  String _lee(String ruta) {
    final f = File(p.join(root, ruta));
    return f.existsSync() && f.lengthSync() < 500000 ? f.readAsStringSync() : '';
  }

  /// Ejecutable real de [nombre] en el PATH; nunca uno de dentro del proyecto.
  String? buscar(String nombre) {
    for (final d in (env['PATH'] ?? '').split(':')) {
      if (!d.startsWith('/')) continue;
      final f = File('$d/$nombre');
      if (!f.existsSync()) continue;
      final real = f.resolveSymbolicLinksSync();
      if (real == root || p.isWithin(root, real)) continue;
      return real;
    }
    return null;
  }

  /// Montaje de la instalación que contiene [ejecutable] (`<base>/bin/x`).
  Map<String, String>? _instalacion(String ejecutable) {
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
    if (_hay('package.json')) _node();
    if (alguno(RegExp(r'\.py$'))) _python(n);
    if (_hay('go.mod')) _go();
    if (_hay('Cargo.toml')) _rust();
    if (_hay('composer.json') || alguno(RegExp(r'\.php$'))) _php();
    if (alguno(RegExp(r'\.rb$'))) _ruby(n);
    if (lista.isEmpty) _make();
    if (lista.isEmpty) {
      for (final (r, q) in [
        (RegExp(r'\.(java|kt)$'), 'Java o Kotlin'),
        (RegExp(r'\.swift$'), 'Swift'),
        (RegExp(r'\.cs$'), 'C#'),
      ]) {
        if (alguno(r)) {
          faltan.add('Las pruebas de $q no se ejecutan aquí: puedes editar y '
              'exportar; faltará compilar.');
        }
      }
    }
  }

  /// Jest, Vitest y Mocha instalados en el proyecto. `node --test` y QuickJS
  /// los lleva [DiskRepo].
  void _node() {
    final Map deps;
    try {
      final j = jsonDecode(_lee('package.json')) as Map;
      deps = {...?j['dependencies'] as Map?, ...?j['devDependencies'] as Map?};
    } catch (_) {
      return;
    }
    for (final (paquete, ruta, args, exito) in [
      ('vitest', 'vitest/vitest.mjs', ['run'], RegExp(r'Tests\s+[1-9]\d* passed')),
      ('jest', 'jest/bin/jest.js', ['--ci', '--runInBand', '--cacheDirectory=/tmp/jest'],
          RegExp(r'Tests:.*[1-9]\d* passed')),
      ('mocha', 'mocha/bin/mocha.js', <String>[], RegExp(r'[1-9]\d* passing')),
    ]) {
      if (!deps.containsKey(paquete)) continue;
      final node = buscar('node');
      final base = node == null ? null : _instalacion(node);
      if (node == null || base == null) {
        faltan.add('Falta Node para ejecutar $paquete.');
      } else if (!_carpeta('node_modules') || !_hay('node_modules/$ruta')) {
        faltan.add('Faltan las dependencias: ejecuta «npm install» en el '
            'proyecto antes de desconectarte.');
      } else {
        lista.add(Herramienta(
            paquete, [node, 'node_modules/$ruta', ...args], exito,
            montajes: {
              ...base,
              p.join(root, 'node_modules'): '/work/node_modules',
            },
            entorno: {'CI': 'true', 'NO_COLOR': '1', 'FORCE_COLOR': '0'}));
      }
      return;
    }
  }

  void _python(Set<String> n) {
    final pruebas = n.where((x) =>
        RegExp(r'(^|/)(test_[^/]*|[^/]*_test)\.py$').hasMatch(x)).toList();
    if (pruebas.isEmpty) return;
    // Un proyecto de unittest en tests/ ya lo lleva DiskRepo.
    final unittest = pruebas.every((x) =>
        x.startsWith('tests/') && _lee(x).contains('unittest'));
    if (unittest) return;
    for (final venv in ['.venv', 'venv', '']) {
      if (venv.isNotEmpty && !_carpeta(venv)) continue;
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
    final go = buscar('go');
    final base = go == null ? null : _instalacion(go);
    if (go == null || base == null) {
      faltan.add('Falta Go para compilar y probar.');
      return;
    }
    final mod = env['GOMODCACHE'] ??
        p.join((env['GOPATH'] ?? '${env['HOME']}/go').split(':').first, 'pkg', 'mod');
    lista.add(Herramienta('go test', [go, 'test', './...'],
        RegExp(r'^ok\s', multiLine: true),
        montajes: {...base, if (Directory(mod).existsSync()) mod: '/gomod'},
        entorno: {
          'GOROOT': p.dirname(p.dirname(go)),
          'GOMODCACHE': '/gomod',
          'GOCACHE': '/cache/go',
          'GOPATH': '/tmp/go',
          'GOPROXY': 'off',
          'GOFLAGS': '-mod=mod',
          'GOTOOLCHAIN': 'local',
          'GOTELEMETRY': 'off',
          'CGO_ENABLED': '0',
        }));
  }

  void _rust() {
    var cargo = buscar('cargo');
    if (cargo != null && p.basename(cargo) == 'rustup') {
      final casa = env['RUSTUP_HOME'] ?? '${env['HOME']}/.rustup';
      final f = File('$casa/settings.toml');
      final m = f.existsSync()
          ? RegExp(r'^default_toolchain\s*=\s*"([\w.\-]+)"', multiLine: true)
              .firstMatch(f.readAsStringSync())
          : null;
      final real = File('$casa/toolchains/${m?[1]}/bin/cargo');
      cargo = m != null && real.existsSync() ? real.resolveSymbolicLinksSync() : null;
    }
    final base = cargo == null ? null : _instalacion(cargo);
    if (cargo == null || base == null) {
      faltan.add('Falta Rust (cargo) para compilar y probar.');
      return;
    }
    final registro = p.join(env['CARGO_HOME'] ?? '${env['HOME']}/.cargo', 'registry');
    lista.add(Herramienta(
        'cargo test', [cargo, 'test', '--offline', '--color', 'never'],
        RegExp(r'test result: ok\. [1-9]\d* passed'),
        montajes: {
          ...base,
          if (Directory(registro).existsSync()) registro: '/cargo/registry',
        },
        entorno: {
          'PATH': '${p.dirname(cargo)}:/usr/bin:/bin',
          'CARGO_HOME': '/cargo',
          'CARGO_TARGET_DIR': '/cache/target',
        }));
  }

  void _php() {
    final php = buscar('php');
    if (php == null) {
      faltan.add('Falta PHP para ejecutar las pruebas.');
    } else if (_carpeta('vendor') && _hay('vendor/phpunit/phpunit/phpunit') &&
        _instalacion(php) != null) {
      lista.add(Herramienta(
          'phpunit',
          [php, 'vendor/phpunit/phpunit/phpunit', '--do-not-cache-result', '--colors=never'],
          RegExp(r'OK \([1-9]\d* tests?'),
          montajes: {
            ..._instalacion(php)!,
            p.join(root, 'vendor'): '/work/vendor',
          }));
    } else {
      faltan.add('Faltan las dependencias de PHP: ejecuta «composer install» '
          'antes de desconectarte.');
    }
  }

  void _ruby(Set<String> n) {
    if (!n.any((x) => RegExp(r'^test/.*(_test|test_[^/]*)\.rb$').hasMatch(x))) return;
    final ruby = buscar('ruby');
    final base = ruby == null ? null : _instalacion(ruby);
    if (ruby == null || base == null) {
      faltan.add('Falta Ruby para ejecutar las pruebas.');
      return;
    }
    // Ruby busca sus bibliotecas en el prefijo con que se compiló, que
    // puede ser otra carpeta. Es el Ruby del equipo, no el del proyecto.
    final consulta = Process.runSync(
        ruby, ['--disable-gems', '-rrbconfig', '-e', "print RbConfig::CONFIG['prefix']"],
        workingDirectory: '/', environment: const {}, includeParentEnvironment: false);
    final prefijo = '${consulta.stdout}';
    lista.add(Herramienta(
        'minitest',
        [ruby, '-Ilib', '-Itest', '-e',
          "Dir['./test/**/{*_test,test_*}.rb'].sort.each { |f| require f }"],
        RegExp(r'[1-9]\d* (runs|tests), .*\b0 failures, 0 errors'),
        montajes: {
          ...base,
          if (consulta.exitCode == 0 &&
              prefijo != root && !p.isWithin(root, prefijo) &&
              Directory('$prefijo/lib/ruby').existsSync())
            ...?_instalacion('$prefijo/bin/ruby'),
        },
        entorno: {'LD_LIBRARY_PATH': p.join(p.dirname(p.dirname(ruby)), 'lib')}));
  }

  /// Último recurso: el objetivo `test` de un Makefile del proyecto.
  void _make() {
    final m = RegExp(r'^(test|check)\s*:', multiLine: true).firstMatch(_lee('Makefile'));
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
    final base = env['XDG_CACHE_HOME'] ?? '${env['HOME']}/.cache';
    final d = Directory(p.join(base, 'anticristo', 'code-build',
        '${sha256.convert(utf8.encode(root))}'.substring(0, 24)));
    d.createSync(recursive: true);
    return d;
  }
}
