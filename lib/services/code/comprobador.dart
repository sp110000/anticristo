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

/// Una comprobación: [porArchivo] la repite con cada archivo cambiado.
class Comprobacion {
  final String nombre;
  final Entorno entorno;
  final List<String> argumentos;
  final List<String> archivos;
  final bool porArchivo;
  const Comprobacion(this.nombre, this.entorno, this.argumentos, this.archivos,
      {this.porArchivo = true});

  Iterable<List<String>> get ordenes => porArchivo
      ? archivos.map((a) => [entorno.exe, ...argumentos, './$a'])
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
    'pas': ('fpc', 'fpc', ['-s', '-Cn', '-o/tmp/x']),
    'swift': ('swiftc', 'swiftc', ['-parse']),
    'zig': ('zig ast-check', 'zig', ['ast-check']),
    'nim': ('nim check', 'nim', ['check', '--hints:off']),
    'ml': ('ocamlc', 'ocamlc', ['-i']),
    'erl': ('erlc', 'erlc', ['-o', '/tmp']),
    'cob': ('cobc', 'cobc', ['-fsyntax-only']),
    'go': ('gofmt', 'gofmt', ['-e', '-l']),
    'd': ('dmd', 'dmd', ['-o-']),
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
        }
      } else if (ext == 'java') {
        final java = todos.where((n) => n.endsWith('.java')).toList();
        if (h.entorno('javac') case final e? when java.length <= 400) {
          out.add(Comprobacion('javac', e,
              const ['-proc:none', '-encoding', 'UTF-8', '-Xmaxerrs', '400', '-d', '/tmp/clases'], java,
              porArchivo: false));
        }
      } else if (_sueltos[ext] case final s?) {
        if (h.entorno(s.$2) case final e?) {
          out.add(Comprobacion(s.$1, e, s.$3, lista.take(12).toList()));
        }
      }
    }
    return out;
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
