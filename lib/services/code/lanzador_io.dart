// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/lanzador_io.dart
//
// Ejecuta la aplicación del proyecto para verla: programas de consola, de
// ventanas y servidores web. Órdenes fijas por lenguaje, en una copia
// desechable y sin red. Un servidor queda visible en este equipo a través de un
// túnel, solo para el navegador que abre la persona.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'aislamiento.dart';
import 'ejecucion.dart';
import 'herramientas_proyecto.dart';
import 'memory_repo.dart';
import 'puente_py.dart';
import 'repository.dart';
import 'repository_io.dart' show DiskRepo;
import 'servidor_vista.dart';

typedef _Receta = (String nombre, List<String> exes, List<String> Function(List<String> exe, String archivo) orden);

class Lanzador {
  static bool get disponible => Aislamiento.disponible;

  /// Una página del proyecto, para el navegador del equipo.
  static Future<Ejecucion> servir(LocalRepo repo, String pagina) =>
      ServidorVista.iniciar(repo, pagina);

  static Future<void> abrirNavegador(Uri u) async {
    if (u.host != 'localhost') throw ArgumentError('$u');
    final r = await Process.run(
        Platform.isWindows ? 'rundll32' : Platform.isMacOS ? 'open' : 'xdg-open',
        [if (Platform.isWindows) 'url.dll,FileProtocolHandler', '$u']);
    if (r.exitCode != 0) throw StateError('No se pudo abrir el navegador. Copia la dirección.');
  }

  static List<String> _directo(List<String> e, String a) => [e[0], a];
  static _Receta _interprete(String nombre, String exe, [List<String> args = const []]) =>
      (nombre, [exe], (e, a) => [e[0], ...args, a]);

  /// Compila a /tmp y ejecuta. El texto de la orden es fijo; el archivo viaja
  /// como argumento, nunca dentro del guion.
  static _Receta _compila(String nombre, String exe, List<String> args, {bool junto = false}) =>
      (nombre, [exe], (e, a) => ['/bin/sh', '-c', r'"$@" && exec /tmp/programa', 'sh',
        e[0], ...args, a, ...(junto ? ['-o/tmp/programa'] : ['-o', '/tmp/programa'])]);

  static final _recetas = <String, _Receta>{
    'py': _interprete('Python', 'python3', ['-u']),
    'pyw': _interprete('Python', 'python3', ['-u']),
    'js': ('Node', ['node'], _directo),
    'mjs': ('Node', ['node'], _directo),
    'cjs': ('Node', ['node'], _directo),
    'ts': _interprete('Node', 'node', ['--experimental-strip-types', '--no-warnings']),
    'mts': _interprete('Node', 'node', ['--experimental-strip-types', '--no-warnings']),
    'rb': ('Ruby', ['ruby'], _directo),
    'php': ('PHP', ['php'], _directo),
    'pl': ('Perl', ['perl'], _directo),
    'raku': ('Raku', ['raku'], _directo),
    'sh': ('Bash', ['bash'], _directo),
    'bash': ('Bash', ['bash'], _directo),
    'zsh': ('Zsh', ['zsh'], _directo),
    'fish': ('Fish', ['fish'], _directo),
    'lua': ('Lua', ['lua'], _directo),
    'r': ('R', ['Rscript'], _directo),
    'jl': ('Julia', ['julia'], _directo),
    'ex': ('Elixir', ['elixir'], _directo),
    'exs': ('Elixir', ['elixir'], _directo),
    'erl': ('Erlang', ['escript'], _directo),
    'hs': ('Haskell', ['runghc'], _directo),
    'rkt': ('Racket', ['racket'], _directo),
    'scm': _interprete('Scheme', 'guile', ['-s']),
    'lisp': _interprete('Common Lisp', 'sbcl', ['--script']),
    'clj': ('Clojure', ['clojure'], _directo),
    'tcl': ('Tcl', ['tclsh'], _directo),
    'tk': ('Tk', ['wish'], _directo),
    'awk': _interprete('AWK', 'awk', ['-f']),
    'groovy': ('Groovy', ['groovy'], _directo),
    'scala': ('Scala', ['scala'], _directo),
    'kts': _interprete('Kotlin', 'kotlinc', ['-script']),
    'swift': ('Swift', ['swift'], _directo),
    'ml': ('OCaml', ['ocaml'], _directo),
    'fsx': _interprete('F#', 'dotnet', ['fsi']),
    'm': _interprete('Octave', 'octave', ['--no-gui']),
    'ps1': _interprete('PowerShell', 'pwsh', ['-NoProfile', '-File']),
    'pro': _interprete('Prolog', 'swipl', ['-q', '-g', 'main', '-t', 'halt']),
    'nim': _interprete('Nim', 'nim', ['r', '--hints:off', '--nimcache:/tmp/nim']),
    'cr': _interprete('Crystal', 'crystal', ['run']),
    'v': _interprete('V', 'v', ['run']),
    'zig': _interprete('Zig', 'zig', ['run', '--cache-dir', '/tmp/zig', '--global-cache-dir', '/cache/zig']),
    'd': _interprete('D', 'rdmd'),
    'sql': ('SQLite', ['sqlite3'], (e, a) => ['/bin/sh', '-c', r'exec "$0" -header -column < "$1"', e[0], a]),
    'f90': _compila('Fortran', 'gfortran', const []),
    'f95': _compila('Fortran', 'gfortran', const []),
    'pas': _compila('Pascal', 'fpc', const ['-FU/tmp'], junto: true),
    'cob': _compila('COBOL', 'cobc', const ['-x']),
    'cbl': _compila('COBOL', 'cobc', const ['-x']),
    'adb': _compila('Ada', 'gnatmake', const []),
    'asm': ('Ensamblador', ['nasm', 'ld'], (e, a) => ['/bin/sh', '-c',
      r'"$0" -felf64 -o /tmp/p.o "$2" && "$1" -o /tmp/programa /tmp/p.o && exec /tmp/programa', e[0], e[1], a]),
  };

  static final _principal = RegExp(
      r'(^|/)(main|app|index|server|run|program|programa|principal|juego|game|manage|__main__)\.\w+$',
      caseSensitive: false);

  static String _ext(String n) => p.posix.extension(n).replaceFirst('.', '').toLowerCase();

  static HerramientasProyecto _herramientas(LocalRepo repo) => repo is DiskRepo
      ? repo.herramientas
      : _memoria ??= HerramientasProyecto(_vacia());
  static HerramientasProyecto? _memoria;

  /// Un proyecto en memoria no tiene carpeta: se usa una vacía y fija.
  static String _vacia() {
    final env = Platform.environment;
    final d = Directory(p.join(env['XDG_CACHE_HOME'] ?? '${env['HOME']}/.cache', 'anticristo', 'vacio'));
    d.createSync(recursive: true);
    return d.path;
  }

  static String _lee(LocalRepo r, String n) =>
      r.files.names.contains(n) ? r.files.contents(n) : '';

  /// Programas que se pueden lanzar aquí, el más probable primero.
  static List<Arranque> programas(LocalRepo repo, {String? abierto}) {
    if (!disponible) return const [];
    final h = _herramientas(repo);
    final n = repo.files.names.toSet();
    final out = <Arranque>[..._proyecto(repo, h, n)];
    final sueltos = [
      if (abierto != null && n.contains(abierto)) abierto,
      ...(n.where((x) => _principal.hasMatch(x) && !Proteccion.esPrueba(x)).toList()
        ..sort((a, b) {
          final d = '/'.allMatches(a).length.compareTo('/'.allMatches(b).length);
          return d != 0 ? d : a.compareTo(b);
        })),
      // Un proyecto de un solo archivo ejecutable no necesita llamarse main.
      if (n.where((x) => _recetas.containsKey(_ext(x))).length == 1)
        n.firstWhere((x) => _recetas.containsKey(_ext(x))),
    ];
    for (final a in sueltos.toSet()) {
      if (_suelto(repo, h, a) case final x?) out.add(x);
    }
    return out;
  }

  /// Lenguajes del proyecto cuyo programa no está instalado.
  static List<String> faltan(LocalRepo repo, {String? abierto}) {
    if (!disponible) return const [];
    final h = _herramientas(repo);
    return {
      for (final n in {if (abierto != null) abierto, ...repo.files.names.where(_principal.hasMatch)})
        if (_recetas[_ext(n)] case final r?)
          for (final e in r.$2)
            if (h.entorno(e) == null) 'Para ejecutar ${r.$1} instala «$e».'
    }.toList();
  }

  static Arranque _arranque(String titulo, List<Entorno> es, List<String> comando,
          {String? archivo, Map<String, String> montajes = const {}, Map<String, String> variables = const {}}) =>
      Arranque(titulo, archivo: archivo, comando: comando, montajes: {
        for (final e in es) ...e.montajes,
        ...montajes
      }, variables: {
        for (final e in es) ...e.variables,
        if (es.length > 1)
          'PATH': {for (final e in es) p.dirname(e.exe), '/usr/bin', '/bin'}.join(':'),
        ...variables
      });

  /// Arranques propios de cada tipo de proyecto.
  static Iterable<Arranque> _proyecto(LocalRepo repo, HerramientasProyecto h, Set<String> n) sync* {
    final disco = repo is DiskRepo;
    if (disco && repo.sdk != null) {
      final sdk = repo.sdk!;
      if (sdk.flutter) {
        if (h.hay('web/index.html')) {
          yield Arranque('Flutter (web)', comando: ['/bin/sh', '-c',
            r'"$@" && cd build/web && echo "Lista." && exec /usr/bin/python3 -m http.server 8080 --bind 127.0.0.1 2>/dev/null',
            'sh', sdk.dart, '${sdk.sdk}/bin/cache/flutter_tools.snapshot', '--no-version-check',
            'build', 'web', '--debug', '--no-pub', '--no-web-resources-cdn'],
              variables: sdk.environment);
        }
      } else {
        for (final f in n.where((x) => RegExp(r'^bin/[^/]+\.dart$').hasMatch(x))) {
          yield Arranque('Dart · $f', archivo: f, comando: [sdk.dart, 'run', f], variables: sdk.environment);
        }
      }
    }
    if (n.contains('package.json')) {
      Map deps = const {};
      String? principal;
      try {
        final j = jsonDecode(_lee(repo, 'package.json')) as Map;
        deps = {...?j['dependencies'] as Map?, ...?j['devDependencies'] as Map?};
        principal = j['main'] as String?;
      } catch (_) {/* package.json ilegible: quedan los archivos sueltos */}
      final node = h.entorno('node');
      if (node != null) {
        final mod = disco && h.carpeta('node_modules');
        final montajes = {if (mod) p.join(h.root, 'node_modules'): '/work/node_modules'};
        for (final (paquete, ruta, args) in const [
          ('vite', 'vite/bin/vite.js', ['--host', '127.0.0.1', '--port', '8080']),
          ('next', 'next/dist/bin/next', ['dev', '-H', '127.0.0.1', '-p', '8080']),
          ('astro', 'astro/astro.js', ['dev', '--host', '127.0.0.1', '--port', '8080']),
          ('react-scripts', 'react-scripts/bin/react-scripts.js', ['start']),
          ('@angular/cli', '@angular/cli/bin/ng.js', ['serve', '--host', '127.0.0.1', '--port', '8080']),
        ]) {
          if (deps.containsKey(paquete) && mod && h.hay('node_modules/$ruta')) {
            yield _arranque(paquete, [node], [node.exe, 'node_modules/$ruta', ...args],
                montajes: montajes,
                // La caché de Vite no puede ir en node_modules: es de solo lectura.
                variables: {'VITE_CACHE_DIR': '/tmp/vite', 'NEXT_TELEMETRY_DISABLED': '1', 'CI': 'true'});
          }
        }
        if (principal != null && n.contains(p.posix.normalize(principal))) {
          yield _arranque('Node · $principal', [node], [node.exe, p.posix.normalize(principal)],
              archivo: p.posix.normalize(principal), montajes: montajes);
        }
      }
    }
    final py = h.entorno('python3');
    if (py != null) {
      if (n.contains('manage.py')) {
        yield _arranque('Django', [py], [py.exe, '-u', 'manage.py', 'runserver', '127.0.0.1:8080', '--noreload']);
      }
      for (final f in n.where((x) => x.endsWith('.py') && !x.contains('/') || _principal.hasMatch(x) && x.endsWith('.py'))) {
        final t = _lee(repo, f);
        final modulo = f.substring(0, f.length - 3).replaceAll('/', '.');
        if (RegExp(r'^\s*(import streamlit|from streamlit)', multiLine: true).hasMatch(t)) {
          yield _arranque('Streamlit · $f', [py], [py.exe, '-m', 'streamlit', 'run', f,
            '--server.port=8080', '--server.address=127.0.0.1', '--server.headless=true',
            '--browser.gatherUsageStats=false'], archivo: f);
        } else if (RegExp(r'^\w+\s*=\s*FastAPI\(', multiLine: true).firstMatch(t) case final m? when !t.contains('uvicorn.run')) {
          yield _arranque('FastAPI · $f', [py], [py.exe, '-m', 'uvicorn',
            '$modulo:${m[0]!.split('=').first.trim()}', '--port', '8080', '--reload'], archivo: f);
        } else if (RegExp(r'=\s*Flask\(').hasMatch(t) && !t.contains('.run(')) {
          yield _arranque('Flask · $f', [py], [py.exe, '-m', 'flask', '--app', modulo, 'run', '--port', '8080', '--debug'], archivo: f);
        }
      }
    }
    if (n.contains('go.mod') || n.any((x) => x.endsWith('.go'))) {
      if (h.entorno('go') case final e?) {
        for (final f in n.where((x) => x.endsWith('.go') && !x.endsWith('_test.go') &&
            RegExp(r'^func main\(\)', multiLine: true).hasMatch(_lee(repo, x)))) {
          final d = p.posix.dirname(f);
          yield _arranque('Go · $f', [e], [e.exe, 'run', n.contains('go.mod') ? './$d' : f], archivo: f);
        }
      }
    }
    if (n.contains('Cargo.toml') && n.contains('src/main.rs')) {
      if (h.entorno('cargo') case final e?) {
        yield _arranque('Rust', [e], [e.exe, 'run', '--offline', '--quiet']);
      }
    }
    if (n.any((x) => x.endsWith('.csproj'))) {
      if (h.entorno('dotnet') case final e?) {
        for (final x in n.where((x) => x.endsWith('.csproj'))) {
          if (!_lee(repo, x).contains(RegExp(r'<OutputType>(Win)?Exe|Sdk="Microsoft\.NET\.Sdk\.Web"', caseSensitive: false))) continue;
          yield _arranque('.NET · $x', [e], [e.exe, 'run', '--project', x], variables: const {
            'ASPNETCORE_URLS': 'http://127.0.0.1:8080'
          });
        }
      }
    }
    if (n.contains('index.php')) {
      if (h.entorno('php') case final e?) {
        yield _arranque('PHP (web)', [e], [e.exe, '-S', '127.0.0.1:8080', '-t', '.']);
      }
    }
    if (n.contains('public/index.php')) {
      if (h.entorno('php') case final e?) {
        yield _arranque('PHP (web)', [e], [e.exe, '-S', '127.0.0.1:8080', '-t', 'public']);
      }
    }
    if (RegExp(r'^run\s*:', multiLine: true).hasMatch(_lee(repo, 'Makefile'))) {
      if (h.entorno('make') case final e?) yield _arranque('make run', [e], [e.exe, 'run']);
    }
  }

  /// Un archivo que se ejecuta por sí mismo.
  static Arranque? _suelto(LocalRepo repo, HerramientasProyecto h, String a) {
    final ext = _ext(a), n = repo.files.names;
    final texto = repo.files.contents(a);
    if (ext == 'java') {
      final jc = h.entorno('javac'), j = h.entorno('java');
      if (jc == null || j == null || !texto.contains(RegExp(r'\bmain\s*\('))) return null;
      final paquete = RegExp(r'^\s*package\s+([\w.]+)\s*;', multiLine: true).firstMatch(texto)?[1];
      final clase = p.posix.basenameWithoutExtension(a);
      return _arranque('Java · $a', [jc, j], ['/bin/sh', '-c',
        r'jc="$0"; j="$1"; c="$2"; shift 2; "$jc" -encoding UTF-8 -d /tmp/clases "$@" && exec "$j" -cp /tmp/clases:. "$c"',
        jc.exe, j.exe, paquete == null ? clase : '$paquete.$clase',
        ...n.where((x) => x.endsWith('.java') && !Proteccion.esPrueba(x))], archivo: a);
    }
    if (const {'c', 'cpp', 'cc', 'cxx'}.contains(ext)) {
      final cpp = ext != 'c';
      final e = h.entorno(cpp ? 'g++' : 'gcc');
      final main = RegExp(r'\bmain\s*\(');
      if (e == null || !main.hasMatch(texto)) return null;
      final dir = p.posix.dirname(a);
      final otros = n.where((x) => x != a && _ext(x) == ext && p.posix.dirname(x) == dir &&
          !main.hasMatch(repo.files.contents(x)));
      final libs = [
        for (final (cab, l) in const [
          ('SDL2/', ['-lSDL2']), ('GL/glut.h', ['-lglut', '-lGLU', '-lGL']), ('ncurses', ['-lncurses']),
          ('raylib.h', ['-lraylib']), ('SFML/', ['-lsfml-graphics', '-lsfml-window', '-lsfml-system']),
          ('X11/', ['-lX11']), ('pthread.h', ['-lpthread']),
        ])
          if (texto.contains(cab)) ...l
      ];
      return _arranque('${cpp ? 'C++' : 'C'} · $a', [e], ['/bin/sh', '-c', r'"$@" && exec /tmp/programa', 'sh',
        e.exe, if (cpp) '-std=c++17', '-I.', '-Iinclude', a, ...otros, '-o', '/tmp/programa', ...libs, '-lm'],
          archivo: a);
    }
    if (ext == 'rs') {
      final e = h.entorno('rustc');
      if (e == null || !texto.contains('fn main')) return null;
      return _arranque('Rust · $a', [e], ['/bin/sh', '-c', r'"$@" && exec /tmp/programa', 'sh',
        e.exe, '--edition', '2021', a, '-o', '/tmp/programa'], archivo: a);
    }
    if (ext == 'dart') {
      final e = repo is DiskRepo && repo.sdk != null ? null : h.entorno('dart');
      if (e == null || !texto.contains('main(')) return null;
      return _arranque('Dart · $a', [e], [e.exe, a], archivo: a,
          variables: const {'DART_SUPPRESS_ANALYTICS': 'true'});
    }
    final r = _recetas[ext];
    if (r == null || a.endsWith('index.php')) return null;
    final es = [for (final x in r.$2) h.entorno(x)];
    if (es.contains(null)) return null;
    final montajes = {
      if (r.$2.first == 'node' && repo is DiskRepo && h.carpeta('node_modules'))
        p.join(h.root, 'node_modules'): '/work/node_modules'
    };
    return _arranque('${r.$1} · $a', es.cast<Entorno>(), r.$3([for (final e in es) e!.exe], a),
        archivo: a, montajes: montajes);
  }

  static Future<Ejecucion> lanzar(LocalRepo repo, Arranque a) async {
    if (!disponible || a.comando.isEmpty) throw UnsupportedError('No se puede ejecutar aquí');
    final contenidos = {for (final n in repo.files.names) n: repo.files.contents(n)};
    final Directory copia;
    if (repo is DiskRepo) {
      copia = await repo.copiar(contenidos, completa: true);
    } else {
      copia = await Directory.systemTemp.createTemp('anticristo-');
      contenidos.forEach((n, t) => File(p.join(copia.path, n))
        ..createSync(recursive: true)
        ..writeAsStringSync(t));
      if (repo is MemoryRepo) {
        repo.recursos.forEach((n, b) => File(p.join(copia.path, n))
          ..createSync(recursive: true)
          ..writeAsBytesSync(b));
      }
    }
    try {
      return await _EjecucionLocal.iniciar(copia, a, _herramientas(repo).cache(),
          repo is DiskRepo && repo.sdk != null ? repo.sdk!.mounts(copia.path) : const []);
    } catch (_) {
      await copia.delete(recursive: true);
      rethrow;
    }
  }
}

class _EjecucionLocal extends Ejecucion {
  final Directory copia, puente;
  final ServerSocket _escucha;
  Process? _proc;
  Socket? _control, _eventos;
  final _tuneles = <int, Completer<_Lector>>{};
  int _n = 0;
  final _proxies = <int, ServerSocket>{};
  final _token = List.generate(24, (_) => math.Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  _EjecucionLocal._(this.copia, this.puente, this._escucha);

  static Future<_EjecucionLocal> iniciar(
      Directory copia, Arranque a, Directory cache, List<String> montajesSdk) async {
    // Nombre corto: la ruta de un socket Unix no puede pasar de 107 bytes.
    final puente = await Directory.systemTemp.createTemp('ac-');
    await Process.run('/bin/chmod', ['700', puente.path]);
    final escucha = await ServerSocket.bind(
        InternetAddress(p.join(puente.path, 's'), type: InternetAddressType.unix), 0);
    final e = _EjecucionLocal._(copia, puente, escucha);
    escucha.listen(e._recibir);
    for (final d in a.montajes.values) {
      if (p.isWithin('/work', d)) {
        await Directory(p.join(copia.path, p.relative(d, from: '/work'))).create(recursive: true);
      }
    }
    final conPuente = File('/usr/bin/python3').existsSync();
    final x11 = conPuente && File('/usr/bin/Xvfb').existsSync();
    final proc = await Process.start('/usr/bin/prlimit', Aislamiento.argumentos(copia.path, [
      if (conPuente) ...['/usr/bin/python3', '-I', '-c', puentePy, x11 ? '1' : '0'],
      ...a.comando,
    ], limites: const ['--cpu=3600', '--nproc=1024', '--fsize=536870912'], escribir: true, extra: [
      ...montajesSdk,
      '--ro-bind', puente.path, '/puente',
      '--bind', cache.path, '/cache',
      if (Directory('/etc/fonts').existsSync()) ...['--ro-bind', '/etc/fonts', '/etc/fonts'],
      for (final m in a.montajes.entries) ...['--ro-bind', m.key, m.value],
    ]), includeParentEnvironment: false, environment: {
      ...Aislamiento.entorno,
      'PORT': '8080', 'HOST': '127.0.0.1', 'BROWSER': '/bin/true', 'TERM': 'dumb', 'NO_COLOR': '1',
      '_JAVA_AWT_WM_NONREPARENTING': '1', 'SDL_AUDIODRIVER': 'dummy', 'LIBGL_ALWAYS_SOFTWARE': '1',
      ...a.variables,
    });
    e._proc = proc;
    const dec = Utf8Decoder(allowMalformed: true);
    final fin = Future.wait([
      proc.stdout.transform(dec).forEach(e.anotar),
      proc.stderr.transform(dec).forEach(e.anotar),
    ]);
    unawaited(proc.exitCode.then((c) async {
      await fin.timeout(const Duration(seconds: 2), onTimeout: () => const []);
      await e._limpiar();
      e.codigo = c;
      e.url = null;
      e.avisar();
    }));
    if (!conPuente) e.anotar('Sin Python en el sistema: los servidores web no se podrán ver.\n');
    return e;
  }

  Future<void> _recibir(Socket s) async {
    final l = _Lector(s);
    try {
      final tipo = await l.linea();
      if (tipo == 'C') {
        _control = s;
        while (true) {
          final j = jsonDecode(await l.linea(maximo: 20000)) as Map;
          if (j['puertos'] case final List ps) await _abrirPuertos(ps.whereType<int>());
        }
      } else if (tipo == 'E') {
        _eventos = s;
      } else if (tipo == 'F') {
        while (true) {
          final c = ByteData.sublistView(await l.bytes(12));
          final w = c.getUint32(0), h = c.getUint32(4), n = c.getUint32(8);
          if (w > 4096 || h > 4096 || n > 64 << 20) throw const FormatException();
          final datos = await l.bytes(n);
          final bgra = Uint8List.fromList(ZLibDecoder().convert(datos));
          if (bgra.length != w * h * 4) throw const FormatException();
          pantalla = (ancho: w, alto: h, bgra: bgra);
          avisar();
        }
      } else if (tipo.startsWith('T ')) {
        final c = _tuneles.remove(int.tryParse(tipo.substring(2)));
        c == null ? s.destroy() : c.complete(l);
      } else {
        s.destroy();
      }
    } catch (_) {
      s.destroy();
    }
  }

  void _orden(Map<String, Object?> j) => _control?.write('${jsonEncode(j)}\n');
  void _evento(Map<String, Object?> j) => _eventos?.write('${jsonEncode(j)}\n');

  // ─────────────────────────── Servidores web ───────────────────────────

  Future<void> _abrirPuertos(Iterable<int> puertos) async {
    for (final p in puertos) {
      if (_proxies.containsKey(p) || _proxies.length >= 8 || p < 1024) continue;
      ServerSocket s;
      try {
        // El mismo número si está libre: así funcionan las direcciones que la
        // propia aplicación lleva escritas.
        s = await ServerSocket.bind(InternetAddress.loopbackIPv4, p);
      } on SocketException {
        s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      }
      _proxies[p] = s;
      s.listen((c) => _atender(c, p));
    }
    final vivo = puertos.where(_proxies.containsKey).firstOrNull;
    url = vivo == null
        ? null
        : Uri.parse('http://localhost:${_proxies[vivo]!.port}/__anticristo/$_token');
    avisar();
  }

  /// Una petición por conexión. Solo pasa el navegador que abrió la persona (lo
  /// identifica una cookie) o una página de la propia aplicación.
  Future<void> _atender(Socket cliente, int puerto) async {
    final l = _Lector(cliente);
    try {
      final cabeza = await l.cabecera();
      final lineas = cabeza.split('\r\n');
      String? campo(String n) => lineas.skip(1)
          .where((x) => x.toLowerCase().startsWith('$n:'))
          .map((x) => x.substring(n.length + 1).trim()).firstOrNull;
      void responder(String estado, [String extra = '', String texto = '']) {
        cliente.write('HTTP/1.1 $estado\r\n${extra}Content-Type: text/plain; charset=utf-8\r\n'
            'Content-Length: ${utf8.encode(texto).length}\r\nConnection: close\r\n\r\n$texto');
      }

      final propios = {for (final s in _proxies.values) for (final h in ['localhost', '127.0.0.1']) '$h:${s.port}'};
      if (!propios.contains(campo('host'))) {
        responder('403 Forbidden');
        return await cliente.close();
      }
      final ruta = lineas.first.split(' ').elementAtOrNull(1) ?? '/';
      if (ruta == '/__anticristo/$_token') {
        responder('302 Found', 'Location: /\r\nSet-Cookie: anticristo_vista=$_token; Path=/; HttpOnly; SameSite=Strict\r\n');
        return await cliente.close();
      }
      final galletas = (campo('cookie') ?? '').split(';').map((x) => x.trim()).toList();
      final origen = campo('origin');
      if (!galletas.contains('anticristo_vista=$_token') &&
          !(origen != null && propios.contains(origen.replaceFirst('http://', '')))) {
        responder('403 Forbidden', '', 'Abre la vista previa desde Anticristo.');
        return await cliente.close();
      }
      final ws = campo('upgrade') != null;
      galletas.removeWhere((x) => x.isEmpty || x.startsWith('anticristo_vista='));
      final nueva = [
        lineas.first,
        for (final x in lineas.skip(1))
          if (x.isNotEmpty && !x.toLowerCase().startsWith('cookie:') &&
              (ws || !x.toLowerCase().startsWith('connection:')))
            x,
        if (galletas.isNotEmpty) 'Cookie: ${galletas.join('; ')}',
        if (!ws) 'Connection: close',
      ].join('\r\n');
      final id = ++_n;
      final c = _tuneles[id] = Completer<_Lector>();
      _orden({'abre': puerto, 'id': id});
      final t = await c.future.timeout(const Duration(seconds: 10));
      t.socket.add(latin1.encode('$nueva\r\n\r\n'));
      await Future.wait([l.volcar(t.socket), t.volcar(cliente)]);
    } catch (_) {
      cliente.destroy();
    }
  }

  @override
  void escribir(String texto) {
    try {
      _proc?.stdin.write(texto);
    } catch (_) {/* ya ha terminado */}
  }

  @override
  void actualizar(Map<String, String?> archivos) =>
      archivos.forEach((n, t) => _orden({'archivo': n, 'texto': t}));
  @override
  void raton(int x, int y, {int? boton, bool abajo = false}) => _evento({
        'm': [x, y],
        if (boton != null) 'b': [boton, abajo ? 1 : 0]
      });
  @override
  void tecla(int simbolo, bool abajo) => _evento({'k': [simbolo, abajo ? 1 : 0]});
  @override
  void texto(String t) => _evento({'t': t});

  @override
  Future<void> detener() async {
    if (!viva) return;
    detenida = true;
    _proc?.kill(ProcessSignal.sigkill);
    await _proc?.exitCode;
  }

  bool _limpio = false;
  Future<void> _limpiar() async {
    if (_limpio) return;
    _limpio = true;
    for (final s in [_escucha, ..._proxies.values]) {
      await s.close();
    }
    _control?.destroy();
    _eventos?.destroy();
    for (final d in [copia, puente]) {
      try {
        await d.delete(recursive: true);
      } on FileSystemException {/* lo borrará el sistema */}
    }
  }
}

/// Lectura por trozos de un socket, con lo sobrante para lo siguiente.
class _Lector {
  final Socket socket;
  final StreamIterator<Uint8List> _it;
  final _b = BytesBuilder(copy: false);
  _Lector(this.socket) : _it = StreamIterator(socket) {
    // Un fallo al escribir en un socket cerrado no debe quedar sin atender.
    unawaited(socket.done.then((_) {}, onError: (_) {}));
  }

  Future<void> _mas() async {
    if (!await _it.moveNext()) throw const SocketException.closed();
    _b.add(_it.current);
  }

  Uint8List _corta(int n, [int salta = 0]) {
    final t = _b.takeBytes();
    _b.add(Uint8List.sublistView(t, n + salta));
    return Uint8List.sublistView(t, 0, n);
  }

  Future<Uint8List> bytes(int n) async {
    while (_b.length < n) {
      await _mas();
    }
    return _corta(n);
  }

  Future<String> linea({int maximo = 200}) async {
    while (true) {
      final i = _b.toBytes().indexOf(10);
      if (i >= 0) return utf8.decode(_corta(i, 1));
      if (_b.length > maximo) throw const FormatException();
      await _mas();
    }
  }

  Future<String> cabecera() async {
    while (true) {
      final t = latin1.decode(_b.toBytes());
      final i = t.indexOf('\r\n\r\n');
      if (i >= 0) return latin1.decode(_corta(i, 4));
      if (_b.length > 65536) throw const FormatException();
      await _mas();
    }
  }

  Future<void> volcar(Socket destino) async {
    if (_b.length > 0) destino.add(_b.takeBytes());
    try {
      while (await _it.moveNext()) {
        destino.add(_it.current);
        await destino.flush();
      }
      await destino.close();
    } catch (_) {
      destino.destroy();
    }
  }
}
