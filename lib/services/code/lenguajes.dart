// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/lenguajes.dart
//
// Los lenguajes que Code sabe ejecutar y probar, cada uno en una línea: qué
// programa hace falta, cómo se ejecuta un archivo y cómo es una prueba.
// Órdenes fijas: el archivo viaja como argumento, nunca dentro del guion.
//
// Una prueba es un programa que acaba con error si algo no se cumple. Sirve en
// cualquier lenguaje y no pide bibliotecas.

/// [e]: ejecutables. [a]: archivo. [otros]: el resto del código, sin pruebas ni programas.
typedef Orden = List<String> Function(List<String> e, String a, List<String> otros);

class Lenguaje {
  final String nombre;
  final List<String> extensiones;

  /// Todos hacen falta. «a|b»: vale cualquiera de los dos.
  final List<String> exes;
  final Orden orden;

  /// Qué se le dice al modelo para que escriba una prueba. `null`: sus pruebas
  /// van por otro camino (`HerramientasProyecto`) o no se sabe probar.
  final String? prueba;

  /// Nombre de una prueba nueva, si no vale `tests/test_nueva.<ext>`.
  final String? archivo;

  /// Archivos que son un programa entero y no se pueden unir a otro.
  final RegExp? programa;
  const Lenguaje(this.nombre, this.extensiones, this.exes, this.orden,
      {this.prueba, this.archivo, this.programa});

  static final Map<String, Lenguaje> _porExtension = {
    for (final l in todos)
      for (final e in l.extensiones) e: l
  };

  static String extension(String ruta) {
    final n = ruta.split('/').last, i = n.lastIndexOf('.');
    return i <= 0 ? '' : n.substring(i + 1).toLowerCase();
  }

  /// `.m` es de Objective-C y de MATLAB, y `.v` de Verilog y de V: decide el [texto].
  static Lenguaje? de(String ruta, [String texto = '']) {
    final e = extension(ruta);
    if (e == 'm' && RegExp(r'^\s*(#\s*(import|include)|@(interface|implementation|import))', multiLine: true)
        .hasMatch(texto)) {
      return _objetivoC;
    }
    if (e == 'v' && RegExp(r'^\s*(module\s+\w+\s*[(;#]|`timescale)', multiLine: true).hasMatch(texto)) {
      return _porExtension['sv'];
    }
    return _porExtension[e];
  }

  static final _nombrePrueba = RegExp(r'(^|/)(test_[^/]*|[^/]*_(test|spec|tb)|\w*[a-z0-9]Test|Test[A-Z]\w*)\.\w+$');

  /// ¿Es una prueba suelta de un lenguaje que se prueba así?
  static bool esPrueba(String ruta) =>
      _nombrePrueba.hasMatch(ruta) && _porExtension[extension(ruta)]?.prueba != null;

  String get rutaPrueba => archivo ?? 'tests/test_nueva.${extensiones.first}';

  // --- Formas de ejecutar ---

  static List<String> _directo(List<String> e, String a, List<String> _) => [e[0], a];
  static Orden _con(List<String> args) => (e, a, _) => [e[0], ...args, a];

  /// Con la carpeta del archivo como sitio donde buscar, además de `src`.
  static const _yEjecuta = r'"$@" && exec /tmp/programa';
  static Orden _compila(List<String> args, {bool junto = false, bool todos = false}) =>
      (e, a, otros) => ['/bin/sh', '-c', _yEjecuta, 'sh', e[0], ...args, a,
        if (todos) ...otros, ...(junto ? ['-o/tmp/programa'] : ['-o', '/tmp/programa'])];

  /// Compila primero lo que no depende de nada: repite hasta que no quede ninguno.
  static const _porOrden = r'''
modo=$1; c=$2; t=$3; shift 3; mkdir -p /tmp/o
uno() {
  case $modo in
    fortran) "$c" -J/tmp/o -c "$1" -o "/tmp/o/$(echo "$1" | tr / _).o" ;;
    vhdl) "$c" -a --std=08 --workdir=/tmp/o "$1" ;;
    modula) "$c" -I. -Isrc -c "$1" -o "/tmp/o/$(echo "$1" | tr / _).o" ;;
  esac
}
while [ $# -gt 0 ]; do
  n=$#
  for f in "$@"; do
    shift
    uno "$f" 2>/tmp/err || { set -- "$@" "$f"; cp /tmp/err /tmp/mal; }
  done
  [ $# -lt $n ] || { cat /tmp/mal; exit 1; }
done
case $modo in
  vhdl)
    uno "$t" || exit 1
    e=$(sed -n 's/^[[:space:]]*[Ee][Nn][Tt][Ii][Tt][Yy][[:space:]]\{1,\}\([A-Za-z0-9_]*\).*/\1/p' "$t" | tail -1)
    cd /tmp/o && "$c" -e --std=08 --workdir=/tmp/o "$e" && exec "$c" -r --std=08 --workdir=/tmp/o "$e" --assert-level=error ;;
  *)
    o=''; for x in /tmp/o/*.o; do [ -e "$x" ] && o="$o $x"; done
    inc='-J/tmp/o'; [ $modo = modula ] && inc='-I. -Isrc'
    "$c" $inc "$t" $o -o /tmp/programa && exec /tmp/programa ;;
esac
''';
  static Orden _ordenado(String modo) =>
      (e, a, otros) => ['/bin/sh', '-c', _porOrden, 'sh', modo, e[0], a, ...otros];

  static final _objetivoC = Lenguaje('Objective-C', const ['mm'], const ['gcc', 'cc1obj'], _ordenObjC,
      programa: RegExp(r'\bmain\s*\('),
      prueba: 'Es un programa con main que comprueba con assert de <assert.h>. ');
  static List<String> _ordenObjC(List<String> e, String a, List<String> otros) => [
        '/bin/sh', '-c', _yEjecuta, 'sh', e[0], '-I.', '-Isrc', a, ...otros, '-lobjc', '-o', '/tmp/programa'];

  static final todos = <Lenguaje>[
    // Con camino propio para las pruebas (HerramientasProyecto o DiskRepo).
    Lenguaje('Python', ['py', 'pyw'], ['python3'], _con(['-u'])),
    const Lenguaje('Node', ['js', 'mjs', 'cjs'], ['node'], _directo),
    Lenguaje('Node', ['ts', 'mts'], ['node'], _con(['--experimental-strip-types', '--no-warnings'])),

    // Guiones.
    const Lenguaje('Ruby', ['rb'], ['ruby'], _directo),
    const Lenguaje('PHP', ['php'], ['php'], _directo,
        prueba: 'Es un script que incluye el código con require __DIR__."/../…" y, si un resultado no es el '
            'esperado, hace fwrite(STDERR, …) y exit(1). '),
    Lenguaje('Perl', ['pl', 'pm', 't'], ['perl'], _con(['-I.', '-Ilib', '-Isrc']),
        prueba: 'Usa Test::More, carga el código con require "./…" y acaba con done_testing(). '),
    const Lenguaje('Raku', ['raku', 'rakumod'], ['raku'], _directo,
        prueba: 'Usa «use Test;», carga el código con EVALFILE y acaba con done-testing. '),
    const Lenguaje('Bash', ['sh', 'bash'], ['bash'], _directo,
        prueba: 'Es un script con set -eu que carga el código con «. ./…» y hace exit 1 si algo no coincide. '),
    const Lenguaje('Zsh', ['zsh'], ['zsh'], _directo,
        prueba: 'Carga el código con «source ./…» y hace exit 1 si algo no coincide. '),
    const Lenguaje('Fish', ['fish'], ['fish'], _directo,
        prueba: 'Carga el código con «source ./…» y hace «exit 1» si algo no coincide. '),
    const Lenguaje('Lua', ['lua'], ['lua|lua5.4|lua5.3|luajit'], _directo,
        prueba: 'Carga el código con dofile("ruta/desde/la/raíz.lua") y comprueba con assert. '),
    const Lenguaje('R', ['r'], ['Rscript'], _directo,
        prueba: 'Carga el código con source("ruta/desde/la/raíz.R") y comprueba con stopifnot. '),
    const Lenguaje('Julia', ['jl'], ['julia'], _directo,
        prueba: 'Usa «using Test», include("../…") y @test. '),
    const Lenguaje('Elixir', ['ex', 'exs'], ['elixir'], _directo, archivo: 'test/nueva_test.exs',
        prueba: 'Empieza con Code.require_file("ruta/desde/la/raíz.ex") y ExUnit.start(), y define un módulo con '
            '«use ExUnit.Case». '),
    const Lenguaje('Erlang', ['erl', 'escript'], ['escript'], _directo,
        prueba: 'Es un escript: la primera línea es «#!/usr/bin/env escript», tiene main(_), compila el módulo con '
            '{ok, M} = compile:file("ruta", [{outdir, "/tmp"}]), code:add_path("/tmp") y comprueba con «5 = M:f(…)». '),
    Lenguaje('Haskell', ['hs'], ['runghc'], _con(['-isrc', '-i.']),
        prueba: 'Es un programa con main que importa el módulo y, si algo no coincide, llama a error. '),
    const Lenguaje('Racket', ['rkt'], ['racket'], _directo,
        prueba: 'Usa (require "../…") y, si algo no coincide, (error …). '),
    Lenguaje('Scheme', ['scm', 'ss'], ['guile'], _con(['--no-auto-compile', '-L', '.', '-s']),
        prueba: 'Carga el código con (load "/work/ruta.scm") y, si algo no coincide, (exit 1). '),
    Lenguaje('Common Lisp', ['lisp', 'cl', 'lsp'], ['sbcl'], _con(['--script']),
        prueba: 'Carga el código con (load "ruta/desde/la/raíz.lisp") y comprueba con (assert …). '),
    Lenguaje('Emacs Lisp', ['el'], ['emacs'], _con(['--batch', '-Q', '-l']),
        prueba: 'Carga el código con (load-file "ruta/desde/la/raíz.el") y, si algo no coincide, (error …). '),
    const Lenguaje('Clojure', ['clj'], ['clojure|clj', 'java'], _directo,
        prueba: 'Carga el código con (load-file "ruta/desde/la/raíz.clj") y comprueba con (assert …). '),
    const Lenguaje('Tcl', ['tcl'], ['tclsh'], _directo,
        prueba: 'Carga el código con «source ruta/desde/la/raíz.tcl» y, si algo no coincide, «error …». '),
    const Lenguaje('Tk', ['tk'], ['wish'], _directo),
    Lenguaje('AWK', ['awk'], ['gawk|awk'], (e, a, otros) => [e[0], for (final o in otros) ...['-f', o], '-f', a],
        programa: RegExp(r'^\s*(BEGIN|END|/|\$|\{)', multiLine: true),
        prueba: 'Las funciones del proyecto ya están cargadas; en BEGIN hace exit 1 si algo no coincide. '),
    const Lenguaje('Groovy', ['groovy'], ['groovy', 'java'], _directo,
        prueba: 'Carga el código con «def m = evaluate(new File("ruta/desde/la/raíz.groovy"))» y comprueba con assert. '),
    Lenguaje('OCaml', ['ml'], ['ocaml'], _con(['-I', '/work']),
        prueba: 'Carga el código con «#use "ruta/desde/la/raíz.ml";;» y comprueba con assert. '),
    const Lenguaje('Standard ML', ['sml'], ['poly'], _ordenSml,
        prueba: 'Carga el código con «use "ruta/desde/la/raíz.sml";» y, si algo no coincide, '
            '«OS.Process.exit OS.Process.failure». '),
    Lenguaje('F#', ['fsx'], ['dotnet'], _con(['fsi']),
        prueba: 'Carga el código con «#load "../….fsx"» y, si algo no coincide, «exit 1». '),
    Lenguaje('Octave', ['m'], ['octave|octave-cli'], _con(['--no-gui', '--quiet', '--path', 'src']),
        prueba: 'Empieza con «1;» y «addpath("carpeta/del/código")», y comprueba con assert. '),
    Lenguaje('PowerShell', ['ps1', 'psm1'], ['pwsh'], _con(['-NoProfile', '-NonInteractive', '-File']),
        prueba: r'Empieza con $ErrorActionPreference = "Stop", carga el código con «. ./…» y, si algo no '
            'coincide, «exit 1». '),
    Lenguaje('Prolog', ['pro', 'prolog'], ['swipl'], _con(['-q', '-g', 'main', '-t', 'halt', '--on-error=status']),
        prueba: 'Empieza con «:- consult("/work/ruta").» y define main, que hace halt(1) si algo no coincide. '),
    const Lenguaje('Forth', ['fs', 'fth', '4th'], ['gforth'], _ordenForth,
        prueba: 'Empieza con «include /work/ruta.fs» y, si algo no coincide, «1 (bye)». '),
    const Lenguaje('CoffeeScript', ['coffee'], ['coffee'], _directo,
        prueba: 'Usa require "assert" y require "../…". '),
    const Lenguaje('SQLite', ['sql'], ['sqlite3'], _ordenSql,
        prueba: 'Carga el código con «.read ruta/desde/la/raíz.sql» y comprueba con una tabla temporal: '
            'create temp table t(ok check(ok)); insert into t select …=…; '),

    // Compilados que buscan solos el resto del código.
    Lenguaje('Nim', ['nim'], ['nim'], _con(['r', '--hints:off', '--nimcache:/tmp/nim', '--path:src', '--path:.']),
        prueba: 'Importa el módulo y comprueba con doAssert. '),
    Lenguaje('Crystal', ['cr'], ['crystal'], _con(['run']), archivo: 'spec/nueva_spec.cr',
        prueba: 'Usa require "../…" y, si algo no coincide, raise. '),
    Lenguaje('V', ['v', 'vsh'], ['v'], _con(['run'])),
    const Lenguaje('Zig', ['zig'], ['zig'], _ordenZig,
        prueba: 'Está en la misma carpeta que el código o por encima, usa @import y bloques test con '
            'std.testing. ', archivo: 'nueva_test.zig'),
    const Lenguaje('D', ['d'], ['ldmd2|dmd|gdmd|gdc'], _ordenD,
        prueba: 'Es un programa con main que importa el módulo y comprueba con assert. '),
    Lenguaje('Pascal', ['pas', 'pp', 'lpr'], ['fpc'], _compila(['-FU/tmp', '-Fusrc', '-Fu.', '-Sa'], junto: true),
        prueba: 'Es un programa que usa la unidad y, si algo no coincide, «halt(1)». '),
    Lenguaje('Ada', ['adb'], ['gnatmake'], _compila(['-q', '-gnata', '-D', '/tmp', '-I.', '-Isrc']),
        prueba: 'Es un procedimiento con el nombre del archivo y, si algo no coincide, «raise Program_Error». '),
    Lenguaje('Vala', ['vala'], ['valac'], _compila(['-d', '/tmp', '-q'], todos: true),
        programa: RegExp(r'\bstatic\s+(int|void)\s+main\b|^(int|void)\s+main\s*\(', multiLine: true),
        prueba: 'Tiene main y, si algo no coincide, devuelve 1. '),
    Lenguaje('Haxe', ['hx'], ['haxe'], (e, a, _) => [e[0], '-cp', 'src', '-cp', 'tests', '-cp', '.', '--run',
        a.split('/').last.split('.').first], archivo: 'tests/TestNueva.hx',
        prueba: 'Es una clase con el nombre del archivo y static function main; si algo no coincide, throw. '),

    // Compilados a los que hay que darles todos los archivos.
    Lenguaje('Fortran', ['f90', 'f95', 'f03', 'f08', 'f', 'for'], ['gfortran'], _ordenado('fortran'),
        programa: RegExp(r'^\s*program\s+\w+', multiLine: true, caseSensitive: false),
        prueba: 'Es un program que usa el módulo y, si algo no coincide, «error stop 1». '),
    Lenguaje('VHDL', ['vhd', 'vhdl'], ['ghdl'], _ordenado('vhdl'), archivo: 'tests/nueva_tb.vhd',
        prueba: 'Es un banco: una entity sin puertos que usa work.… y comprueba con «assert … severity failure», y '
            'acaba con wait. '),
    Lenguaje('Verilog', ['sv', 'svh', 'verilog'], ['iverilog', 'vvp'], (e, a, otros) => ['/bin/sh', '-c',
        r'v=$1; r=$2; shift 2; "$v" -g2012 -o /tmp/programa "$@" && exec "$r" -n /tmp/programa',
        'sh', e[0], e[1], a, ...otros], archivo: 'tests/nueva_tb.sv',
        prueba: r'Es un banco: un module sin puertos que, si algo no coincide, llama a $fatal(1), y acaba con '
            r'$finish. '),
    Lenguaje('COBOL', ['cob', 'cbl'], ['cobc'], _ordenCobol, programa: RegExp(r'stop\s+run', caseSensitive: false),
        prueba: 'Es un programa que hace CALL al subprograma y, si algo no coincide, «MOVE 1 TO RETURN-CODE» antes '
            'de STOP RUN. '),
    Lenguaje('Modula-2', ['mod'], ['gm2'], _ordenado('modula'),
        programa: RegExp(r'^\s*MODULE\s', multiLine: true),
        prueba: 'Es un MODULE que importa el código y, si algo no coincide, HALT(1). '),
    Lenguaje('Ensamblador', ['asm', 'nasm'], ['nasm', 'ld'], (e, a, otros) => ['/bin/sh', '-c',
        r'n=$1; l=$2; shift 2; i=0; for f in "$@"; do i=$((i+1)); "$n" -felf64 -o "/tmp/p$i.o" "$f" || exit 1; done; '
        r'"$l" -o /tmp/programa /tmp/p*.o && exec /tmp/programa', 'sh', e[0], e[1], a, ...otros],
        programa: RegExp(r'^\s*_start\s*:', multiLine: true),
        prueba: 'Define _start, usa extern para el código y sale con la llamada 60: 0 si va bien, 1 si no. '),
    Lenguaje('Kotlin', ['kt'], ['kotlinc', 'java'], (e, a, otros) => ['/bin/sh', '-c',
        r'k=$1; j=$2; shift 2; "$k" -nowarn -include-runtime -d /tmp/p.jar "$@" && exec "$j" -ea -jar /tmp/p.jar',
        'sh', e[0], e[1], a, ...otros], archivo: 'tests/NuevaTest.kt',
        programa: RegExp(r'^\s*(suspend\s+)?fun\s+main\s*\(', multiLine: true),
        prueba: 'Tiene fun main() y comprueba con check(…). Sin JUnit. '),
    Lenguaje('Kotlin', ['kts'], ['kotlinc'], _con(['-script'])),
    Lenguaje('Scala', ['scala', 'sc'], ['scala', 'scalac', 'java'], (e, a, otros) => ['/bin/sh', '-c',
        r's=$1; c=$2; m=$3; shift 3; mkdir -p /tmp/clases; "$c" -d /tmp/clases "$@" && exec "$s" -cp /tmp/clases "$m"',
        'sh', e[0], e[1], a.split('/').last.split('.').first, a, ...otros], archivo: 'tests/NuevaTest.scala',
        programa: RegExp(r'\bdef\s+main\s*\(|\bextends\s+App\b'),
        prueba: 'Es un object con el nombre del archivo y def main(args: Array[String]): Unit, y comprueba con '
            'assert. Sin ScalaTest. '),
    Lenguaje('Swift', ['swift'], ['swiftc'], _compila(['-parse-as-library', '-module-cache-path', '/tmp/mc'], todos: true),
        archivo: 'tests/NuevaTest.swift', programa: RegExp(r'@main\b'),
        prueba: 'Es un «@main struct» con static func main(), y comprueba con precondition. Sin XCTest. '),
    const Lenguaje('WebAssembly', ['wat'], ['wat2wasm', 'node'], _ordenWat),
    const Lenguaje('LLVM', ['ll'], ['lli'], _directo),
    const Lenguaje('Algol 68', ['a68'], ['a68g'], _directo),
    const Lenguaje('Icon', ['icn'], ['icont'], _ordenIcon),
    _objetivoC,
  ];

  static List<String> _ordenSml(List<String> e, String a, List<String> _) =>
      ['/bin/sh', '-c', r'exec "$1" -q --error-exit < "$2"', 'sh', e[0], a];
  static List<String> _ordenForth(List<String> e, String a, List<String> _) =>
      ['/bin/sh', '-c', r'exec "$1" "./$2" -e bye', 'sh', e[0], a];
  static List<String> _ordenSql(List<String> e, String a, List<String> _) =>
      ['/bin/sh', '-c', r'exec "$0" -bail -header -column < "$1"', e[0], a];
  /// Sin columnas fijas si el programa no las usa.
  static const formatoCobol = r'''c=$1; shift; f=''; grep -qiE '^ {0,6}[a-z]' "$1" && f=-free;''';
  static List<String> _ordenCobol(List<String> e, String a, List<String> otros) => ['/bin/sh', '-c',
      '$formatoCobol "\$c" -x \$f -o /tmp/programa "\$@" && exec /tmp/programa',
      'sh', e[0], a, ...otros];
  static List<String> _ordenD(List<String> e, String a, List<String> otros) => ['/bin/sh', '-c',
      r'''c=$1; shift; case $c in *gdc*) s='-o /tmp/programa' ;; *) s='-of=/tmp/programa -od=/tmp' ;; esac
"$c" -Isrc -I. $s "$@" && exec /tmp/programa''', 'sh', e[0], a, ...otros];
  static List<String> _ordenZig(List<String> e, String a, List<String> _) => ['/bin/sh', '-c',
      r'''z=$1; f=$2; o=run; grep -qE '^ *test[ {"]' "$f" && ! grep -q 'pub fn main' "$f" && o=test
exec "$z" $o --cache-dir /tmp/zig --global-cache-dir /cache/zig "$f"''', 'sh', e[0], a];
  static List<String> _ordenWat(List<String> e, String a, List<String> _) => ['/bin/sh', '-c',
      r'''"$1" "$3" -o /tmp/p.wasm && exec "$2" -e "
WebAssembly.instantiate(require('fs').readFileSync('/tmp/p.wasm')).then(m => {
  const f = m.instance.exports.main || m.instance.exports._start; if (f) console.log(f());
})"''', 'sh', e[0], e[1], a];
  static List<String> _ordenIcon(List<String> e, String a, List<String> _) =>
      ['/bin/sh', '-c', r'"$1" -s -o /tmp/programa "$2" && exec /tmp/programa', 'sh', e[0], a];

  /// Lo que estos programas leen fuera de `/usr`.
  static const configuracion = <String, List<String>>{
    'Rscript': ['/etc/R'],
    'ghc': ['/var/lib/ghc'],
    'runghc': ['/var/lib/ghc'],
    'racket': ['/etc/racket'],
    'fpc': ['/etc/fpc.cfg'],
    'nim': ['/etc/nim'],
    'cobc': ['/etc/gnucobol'],
    'ldmd2': ['/etc/ldc2.conf', '/etc/ldc'],
    'dmd': ['/etc/dmd.conf'],
    'emacs': ['/etc/emacs'],
    'octave': ['/etc/octave.conf'],
    'octave-cli': ['/etc/octave.conf'],
    'julia': ['/etc/julia'],
    'haxe': ['/etc/haxe'],
    'groovy': ['/etc/groovy'],
    'scala': ['/etc/scala'],
    'clojure': ['/etc/clojure'],
  };

  /// Se pueden editar, pedir cambios y revisar, pero no hay forma libre y local de
  /// ejecutarlos aquí. También cuentan para importar código y buscar en él.
  static const soloEdicion = <String, String>{
    'vb': 'vbnet', 'fsproj': 'xml', 'pks': 'plsql', 'pkb': 'plsql', 'abap': 'abap', 'cls': 'apex',
    'trigger': 'apex', 'sas': 'sas', 'do': 'stata', 'st': 'smalltalk', 'elm': 'elm', 'purs': 'purescript',
    'res': 'rescript', 'gleam': 'gleam', 'odin': 'odin', 'mojo': 'mojo', 'sol': 'solidity', 'vy': 'vyper',
    'move': 'move', 'cairo': 'cairo', 'lean': 'lean', 'agda': 'agda', 'idr': 'idris', 'coq': 'coq',
    'apl': 'apl', 'bas': 'basic', 'vbs': 'vbscript', 'ahk': 'autohotkey', 'applescript': 'applescript',
    'glsl': 'glsl', 'vert': 'glsl', 'frag': 'glsl', 'hlsl': 'hlsl', 'wgsl': 'wgsl', 'metal': 'metal',
    'cu': 'cuda', 'cuh': 'cuda', 'clcpp': 'opencl', 'ino': 'arduino', 'gd': 'gdscript', 'hack': 'hack',
    'as': 'actionscript', 'pony': 'pony', 'chpl': 'chapel', 'janet': 'janet', 'fnl': 'fennel', 'nix': 'nix',
    'tf': 'terraform', 'hcl': 'hcl', 'rego': 'rego', 'proto': 'protobuf', 'graphql': 'graphql', 'prisma': 'prisma',
    'vue': 'vue', 'svelte': 'svelte', 'astro': 'astro', 'jsonnet': 'jsonnet', 'dhall': 'dhall', 'cue': 'cue',
    'tex': 'latex', 'typ': 'typst', 'rst': 'rst', 'adoc': 'asciidoc', 'less': 'less', 'sass': 'sass',
    'ads': 'ada', 'def': 'modula2', 'mli': 'ocaml', 'hrl': 'erlang', 'cljs': 'clojure', 'edn': 'clojure',
    'hh': 'cpp', 'hxx': 'cpp', 'cxx': 'cpp', 's': 'asm', 'cshtml': 'html', 'razor': 'html', 'bat': 'batch',
    'cmd': 'batch', 'launch': 'xml', 'urdf': 'xml', 'xacro': 'xml', 'msg': 'rosmsg', 'srv': 'rosmsg',
    'action': 'rosmsg', 'scad': 'openscad', 'gcode': 'gcode', 'mq5': 'mql5', 'pine': 'pinescript',
  };
}
