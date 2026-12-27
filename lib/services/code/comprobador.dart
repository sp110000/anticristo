// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/comprobador.dart
//
// Comprobación estática con el analizador o el compilador de cada lenguaje.
// Órdenes fijas: ni el modelo ni el proyecto las eligen. Sirve sobre todo para
// lo que las pruebas no tocan y para proyectos que no tienen pruebas.

import 'package:path/path.dart' as p;

import 'herramientas_proyecto.dart';
import 'lenguajes.dart';

/// Una comprobación: [porArchivo] la repite con cada archivo cambiado.
class Comprobacion {
  final String nombre;
  final Entorno entorno;
  final List<String> argumentos;
  final List<String> archivos;
  final bool porArchivo;

  /// El resto del código, para los compiladores que lo necesitan a la vez.
  final List<String> Function(String archivo)? junto;
  const Comprobacion(this.nombre, this.entorno, this.argumentos, this.archivos,
      {this.porArchivo = true, this.junto});

  /// Falta otra parte del proyecto que este compilador pide ya compilada: no
  /// dice nada del archivo.
  static final _falta = RegExp(
      r'Cannot open module file|unit "\w+" not found in library|Could not find module|Unbound module|'
      r"Can't find unit|cannot open file: \w+$|"
      // «#use» solo lo entiende el intérprete de OCaml, no ocamlc.
      r'^\s*\d+ \| #use ".*\n[\s^]*\nError: Syntax error', multiLine: true);
  static bool ajeno(String salida) => _falta.hasMatch(salida);

  Iterable<List<String>> get ordenes => porArchivo
      ? archivos.map((a) => [entorno.exe, ...argumentos, './$a', ...?junto?.call(a)])
      : [[entorno.exe, ...argumentos, ...archivos.map((a) => './$a')]];
}

class Comprobador {
  static const _python = 'import sys\n'
      'malo = 0\n'
      'for f in sys.argv[1:]:\n'
      '    try:\n'
      "        compile(open(f, encoding='utf-8-sig').read(), f, 'exec')\n"
      '    except SyntaxError as e:\n'
      '        malo = 1\n'
      "        print(f'{f}:{e.lineno}: {type(e).__name__}: {e.msg}: {(e.text or str()).strip()}')\n"
      'sys.exit(malo)\n';

  static const _tipos = "const m = require('module'), f = process.argv[1];"
      "if (m.stripTypeScriptTypes) try { m.stripTypeScriptTypes(require('fs').readFileSync(f, 'utf8')); } "
      "catch (e) { console.error(f + ': ' + e.message + '\\n' + String(e.stack).split('\\n').slice(0, 2).join('\\n')); process.exit(1); }";

  static const _json = 'import json, sys\n'
      'try:\n'
      "    json.load(open(sys.argv[1], encoding='utf-8-sig'))\n"
      'except ValueError as e:\n'
      "    sys.exit(f'{sys.argv[1]}: {e}')\n";

  /// Extensión → (nombre, ejecutable, argumentos antes del archivo).
  static const _sueltos = <String, (String, String, List<String>)>{
    'js': ('node --check', 'node', ['--check']),
    'mjs': ('node --check', 'node', ['--check']),
    'cjs': ('node --check', 'node', ['--check']),
    'php': ('php -l', 'php', ['-n', '-l']),
    'rb': ('ruby -c', 'ruby', ['-c']),
    'pl': ('perl -c', 'perl', ['-c']),
    'sh': ('bash -n', 'bash', ['-n']),
    'lua': ('luac -p', 'luac', ['-p']),
    'c': ('gcc', 'gcc', ['-fsyntax-only', '-I.', '-Iinclude', '-Isrc']),
    'cpp': ('g++', 'g++', ['-fsyntax-only', '-std=c++17', '-I.', '-Iinclude', '-Isrc']),
    'cc': ('g++', 'g++', ['-fsyntax-only', '-std=c++17', '-I.', '-Iinclude', '-Isrc']),
    'hs': ('ghc', 'ghc', ['-fno-code', '-isrc']),
    'f90': ('gfortran', 'gfortran', ['-fsyntax-only']),
    'pas': ('fpc', 'fpc', ['-s', '-Cn', '-o/tmp/x', '-FU/tmp', '-Fusrc', '-Fu.']),
    'swift': ('swiftc', 'swiftc', ['-parse']),
    'zig': ('zig ast-check', 'zig', ['ast-check']),
    'nim': ('nim check', 'nim', ['check', '--hints:off', '--path:src', '--path:.', '--nimcache:/tmp/nim']),
    'ml': ('ocamlc', 'ocamlc', ['-i']),
    'erl': ('erlc', 'erlc', ['-o', '/tmp']),
    'go': ('gofmt', 'gofmt', ['-e', '-l']),
    'd': ('dmd', 'ldmd2|dmd|gdmd', ['-o-', '-Isrc', '-I.']),
    'zsh': ('zsh -n', 'zsh', ['-n']),
    'fish': ('fish -n', 'fish', ['-n']),
    'raku': ('raku -c', 'raku', ['-c']),
    'r': ('R', 'Rscript', ['-e', 'invisible(parse(commandArgs(TRUE)[1]))']),
    'jl': ('Julia', 'julia', ['-e', 'e = Meta.parseall(read(ARGS[1], String)); '
        'for x in e.args; x isa Expr && x.head in (:error, :incomplete) && (println(x); exit(1)); end']),
    'ex': ('Elixir', 'elixir', ['-e', 'Code.string_to_quoted!(File.read!(hd(System.argv())))']),
    'exs': ('Elixir', 'elixir', ['-e', 'Code.string_to_quoted!(File.read!(hd(System.argv())))']),
    'cr': ('crystal', 'crystal', ['tool', 'format', '--check']),
    'adb': ('gnat', 'gnatgcc|gcc', ['-c', '-gnats', '-Isrc']),
    'vala': ('valac', 'valac', ['-C', '-d', '/tmp']),
    'sv': ('iverilog', 'iverilog', ['-g2012', '-t', 'null']),
    'vhd': ('ghdl', 'ghdl', ['-s', '--std=08']),
    'wat': ('wat2wasm', 'wat2wasm', ['-o', '/dev/null']),
    'coffee': ('coffee', 'coffee', ['-p']),
    'v': ('v', 'v', ['-check']),
    'ps1': ('PowerShell', 'pwsh', ['-NoProfile', '-NonInteractive', '-Command',
        r'& { $e = $null; [void][Management.Automation.Language.Parser]::ParseFile((Resolve-Path $args[0]), '
        r'[ref]$null, [ref]$e); $e | % { "$($_.Extent.StartLineNumber): $($_.Message)" }; exit [int]($e.Count -gt 0) }']),
    'json': ('JSON', 'python3', ['-I', '-c', _json]),
    'xml': ('xmllint', 'xmllint', ['--noout', '--nonet']),
  };

  /// Qué se puede comprobar de [cambiados]. No incluye Dart (lo lleva el SDK).
  static List<Comprobacion> para(
      HerramientasProyecto h, Iterable<String> cambiados, Iterable<String> todos) {
    final out = <Comprobacion>[];
    final porExt = <String, List<String>>{};
    for (final n in cambiados) {
      (porExt[p.posix.extension(n).replaceFirst('.', '').toLowerCase()] ??= []).add(n);
    }
    for (final MapEntry(key: ext, value: lista) in porExt.entries) {
      if (ext == 'py') {
        if (h.entorno('python3') case final e?) {
          out.add(Comprobacion('Python', e, ['-I', '-c', _python], lista, porArchivo: false));
        }
      } else if (ext == 'ts' || ext == 'tsx') {
        final node = h.entorno('node');
        if (node != null && h.hay('tsconfig.json') && h.carpeta('node_modules') &&
            h.hay('node_modules/typescript/bin/tsc') &&
            !out.any((c) => c.nombre == 'tsc')) {
          out.add(Comprobacion('tsc', (
            exe: node.exe,
            montajes: {...node.montajes, p.join(h.root, 'node_modules'): '/work/node_modules'},
            variables: node.variables
          ), const ['node_modules/typescript/bin/tsc', '--noEmit', '--pretty', 'false', '-p', '.'],
              const [], porArchivo: false));
        } else if (node != null && ext == 'ts' && !out.any((c) => c.nombre == 'tsc')) {
          // «--check» no mira los .ts: da por bueno cualquier cosa.
          out.add(Comprobacion('TypeScript', node, const ['--no-warnings', '-e', _tipos], lista.take(12).toList()));
        }
      } else if (ext == 'java') {
        final java = todos.where((n) => n.endsWith('.java')).toList();
        if (h.entorno('javac') case final e? when java.length <= 400) {
          out.add(Comprobacion('javac', e,
              const ['-proc:none', '-encoding', 'UTF-8', '-Xmaxerrs', '400', '-d', '/tmp/clases'], java,
              porArchivo: false));
        }
      } else if (ext == 'go' && todos.contains('go.mod') && h.entorno('go') != null) {
        final e = h.entorno('go')!;
        out.add(Comprobacion('go build', e, const ['build', '-o', '/dev/null', './...'], const [], porArchivo: false));
      } else if (ext == 'rs' && todos.contains('Cargo.toml')) {
        if (h.entorno('cargo') case final e?) {
          out.add(Comprobacion('cargo check', e, const ['check', '--offline', '--quiet', '--color', 'never'],
              const [], porArchivo: false));
        }
      } else if (ext == 'cob' || ext == 'cbl') {
        if (h.entorno('cobc') case final e?) {
          out.add(Comprobacion('cobc', (exe: '/bin/sh', montajes: e.montajes, variables: e.variables), [
            '-c', '${Lenguaje.formatoCobol} exec "\$c" -fsyntax-only \$f "\$@"', 'sh', e.exe], lista));
        }
      } else if (_sueltos[ext] case final s?) {
        if (h.entornoDe(s.$2) case final e?) {
          out.add(Comprobacion(s.$1, e, s.$3, lista.take(12).toList(),
              junto: const {'sv', 'vala'}.contains(ext)
                  ? (a) => h.companeros(Lenguaje.de(a)!, a, todos, h.lee)
                  : null));
        }
      }
    }
    return out;
  }

  /// Cargo mezcla avisos y errores: los avisos tapan lo que hay que arreglar.
  static String sinAvisos(String salida) {
    final out = <String>[];
    var aviso = false;
    for (final l in salida.split('\n')) {
      if (l.startsWith('warning')) aviso = true;
      if (l.startsWith('error')) aviso = false;
      if (!aviso && !RegExp(r'^\s*\|?[\s|]*$').hasMatch(l)) out.add(l);
    }
    return out.join('\n');
  }

  /// Líneas de error que no estaban antes del cambio. Los números se ignoran:
  /// el mismo error viejo aparece en otra línea.
  static List<String> nuevos(String antes, String ahora) {
    String forma(String l) => l.replaceAll(RegExp(r'\d+'), '#').trim();
    final cuenta = <String, int>{};
    for (final l in antes.split('\n')) {
      cuenta.update(forma(l), (n) => n + 1, ifAbsent: () => 1);
    }
    return [
      for (final l in ahora.split('\n'))
        if (l.trim().isNotEmpty)
          if ((cuenta[forma(l)] ?? 0) > 0)
            ...(() {
              cuenta[forma(l)] = cuenta[forma(l)]! - 1;
              return const <String>[];
            })()
          else
            l
    ];
  }
}
