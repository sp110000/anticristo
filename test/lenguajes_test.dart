// Cada lenguaje, de verdad: con el programa instalado, la prueba pasa con el
// código bueno, falla con el malo y se avisa de un error de sintaxis nuevo.
//
// Los que no estén instalados se saltan, salvo los que nombre
// ANTICRISTO_LENGUAJES (separados por comas), que entonces son obligatorios.
import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/aislamiento.dart';
import 'package:vierordt/services/code/herramientas_proyecto.dart';
import 'package:vierordt/services/code/lenguajes.dart';
import 'package:vierordt/services/code/repository.dart';

/// Nombre: (archivo, código, trozo bueno, trozo malo, prueba, código de la prueba, sintaxis rota).
typedef Caso = (String, String, String, String, String, String, String?);

const casos = <String, Caso>{
  'Perl': ('src/suma.pl', 'sub suma { my (\$a, \$b) = @_; return \$a + \$b; }\n1;\n', '\$a + \$b', '\$a - \$b',
      'tests/test_suma.pl', 'use Test::More;\nrequire "./src/suma.pl";\nis(suma(2, 3), 5);\ndone_testing();\n', 'sub ( {{\n'),
  'PHP': ('src/suma.php', '<?php\nfunction suma(\$a, \$b) { return \$a + \$b; }\n', '\$a + \$b', '\$a - \$b',
      'tests/test_suma.php', '<?php\nrequire __DIR__ . "/../src/suma.php";\nif (suma(2, 3) !== 5) { fwrite(STDERR, "mal"); exit(1); }\n', '<?php }\n'),
  'Bash': ('src/suma.sh', 'suma() { echo \$((\$1 + \$2)); }\n', '\$1 + \$2', '\$1 - \$2',
      'tests/test_suma.sh', 'set -eu\n. ./src/suma.sh\n[ "\$(suma 2 3)" = 5 ] || { echo mal; exit 1; }\n', 'if true; then\n'),
  'Zsh': ('src/suma.zsh', 'suma() { echo \$((\$1 + \$2)); }\n', '\$1 + \$2', '\$1 - \$2',
      'tests/test_suma.zsh', 'source ./src/suma.zsh\n[[ "\$(suma 2 3)" = 5 ]] || { echo mal; exit 1; }\n', 'if true; then\n'),
  'Fish': ('src/suma.fish', 'function suma\n  math \$argv[1] + \$argv[2]\nend\n', '+ \$argv[2]', '- \$argv[2]',
      'tests/test_suma.fish', 'source ./src/suma.fish\nif test (suma 2 3) != 5\n  exit 1\nend\n', 'if true\n'),
  'Lua': ('src/suma.lua', 'function suma(a, b) return a + b end\n', 'a + b', 'a - b',
      'tests/test_suma.lua', 'dofile("src/suma.lua")\nassert(suma(2, 3) == 5)\n', 'function (\n'),
  'R': ('src/suma.R', 'suma <- function(a, b) a + b\n', 'a + b', 'a - b',
      'tests/test_suma.R', 'source("src/suma.R")\nstopifnot(suma(2, 3) == 5)\n', 'f <- function( {\n'),
  'Julia': ('src/suma.jl', 'suma(a, b) = a + b\n', 'a + b', 'a - b',
      'tests/test_suma.jl', 'using Test\ninclude("../src/suma.jl")\n@test suma(2, 3) == 5\n', 'function f(\n'),
  'Elixir': ('lib/suma.ex', 'defmodule Suma do\n  def suma(a, b), do: a + b\nend\n', 'a + b', 'a - b',
      'test/suma_test.exs', 'Code.require_file("lib/suma.ex")\nExUnit.start()\ndefmodule SumaTest do\n  use ExUnit.Case\n  test "suma" do\n    assert Suma.suma(2, 3) == 5\n  end\nend\n', 'defmodule X do\n'),
  'Erlang': ('src/suma.erl', '-module(suma).\n-export([suma/2]).\nsuma(A, B) -> A + B.\n', 'A + B', 'A - B',
      'tests/test_suma.escript', '#!/usr/bin/env escript\nmain(_) ->\n  {ok, M} = compile:file("src/suma", [{outdir, "/tmp"}]),\n  code:add_path("/tmp"),\n  5 = M:suma(2, 3).\n', '-module(suma).\nf( ->\n'),
  'Haskell': ('src/Suma.hs', 'module Suma where\nsuma :: Int -> Int -> Int\nsuma a b = a + b\n', 'a + b', 'a - b',
      'tests/test_suma.hs', 'import Suma\nmain :: IO ()\nmain = if suma 2 3 == 5 then return () else error "mal"\n', 'module Suma where\nsuma = = 1\n'),
  'Racket': ('src/suma.rkt', '#lang racket/base\n(provide suma)\n(define (suma a b) (+ a b))\n', '(+ a b)', '(- a b)',
      'tests/test_suma.rkt', '#lang racket/base\n(require "../src/suma.rkt")\n(unless (= (suma 2 3) 5) (error "mal"))\n', null),
  'Scheme': ('src/suma.scm', '(define (suma a b) (+ a b))\n', '(+ a b)', '(- a b)',
      'tests/test_suma.scm', '(load "/work/src/suma.scm")\n(if (not (= (suma 2 3) 5)) (exit 1))\n', null),
  'Common Lisp': ('src/suma.lisp', '(defun suma (a b) (+ a b))\n', '(+ a b)', '(- a b)',
      'tests/test_suma.lisp', '(load "src/suma.lisp")\n(assert (= (suma 2 3) 5))\n', null),
  'Emacs Lisp': ('src/suma.el', '(defun suma (a b) (+ a b))\n', '(+ a b)', '(- a b)',
      'tests/test_suma.el', '(load-file "src/suma.el")\n(unless (= (suma 2 3) 5) (error "mal"))\n', null),
  'Clojure': ('src/suma.clj', '(defn suma [a b] (+ a b))\n', '(+ a b)', '(- a b)',
      'tests/test_suma.clj', '(load-file "src/suma.clj")\n(assert (= (suma 2 3) 5))\n', null),
  'Tcl': ('src/suma.tcl', 'proc suma {a b} { expr {\$a + \$b} }\n', '\$a + \$b', '\$a - \$b',
      'tests/test_suma.tcl', 'source src/suma.tcl\nif {[suma 2 3] != 5} { error mal }\n', null),
  'AWK': ('src/suma.awk', 'function suma(a, b) { return a + b }\n', 'a + b', 'a - b',
      'tests/test_suma.awk', 'BEGIN { if (suma(2, 3) != 5) { print "mal"; exit 1 } }\n', null),
  'Groovy': ('src/suma.groovy', 'def suma(a, b) { a + b }\nreturn this\n', 'a + b', 'a - b',
      'tests/test_suma.groovy', 'def m = evaluate(new File("src/suma.groovy"))\nassert m.suma(2, 3) == 5\n', null),
  'OCaml': ('src/suma.ml', 'let suma a b = a + b\n', 'a + b', 'a - b',
      'tests/test_suma.ml', '#use "src/suma.ml";;\nlet () = assert (suma 2 3 = 5)\n', 'let = = 1\n'),
  'Standard ML': ('src/suma.sml', 'fun suma (a, b) = a + b;\n', 'a + b', 'a - b',
      'tests/test_suma.sml', 'use "src/suma.sml";\nif suma (2, 3) = 5 then () else OS.Process.exit OS.Process.failure;\n', null),
  'Octave': ('src/suma.m', 'function r = suma(a, b)\n  r = a + b;\nend\n', 'a + b', 'a - b',
      'tests/test_suma.m', '1;\naddpath("src");\nassert(suma(2, 3), 5);\n', null),
  'PowerShell': ('src/suma.ps1', 'function Suma(\$a, \$b) { return \$a + \$b }\n', '\$a + \$b', '\$a - \$b',
      'tests/test_suma.ps1', '\$ErrorActionPreference = "Stop"\n. ./src/suma.ps1\nif ((Suma 2 3) -ne 5) { exit 1 }\n', 'function {{\n'),
  'Prolog': ('src/suma.pro', 'suma(A, B, C) :- C is A + B.\n', 'A + B', 'A - B',
      'tests/test_suma.pro', ':- consult("/work/src/suma.pro").\nmain :- ( suma(2, 3, 5) -> true ; halt(1) ).\n', null),
  'Forth': ('src/suma.fs', ': suma + ;\n', ' + ;', ' - ;',
      'tests/test_suma.fs', 'include /work/src/suma.fs\n: comprueba 2 3 suma 5 <> if 1 (bye) then ;\ncomprueba\n', null),
  'Raku': ('src/suma.raku', 'sub suma(\$a, \$b) { \$a + \$b }\n&suma\n', '\$a + \$b', '\$a - \$b',
      'tests/test_suma.raku', 'use Test;\nmy &suma = EVALFILE "src/suma.raku";\nis suma(2, 3), 5;\ndone-testing;\n', 'sub ( {{\n'),
  'CoffeeScript': ('src/suma.coffee', 'exports.suma = (a, b) -> a + b\n', 'a + b', 'a - b',
      'tests/test_suma.coffee', 'assert = require "assert"\n{suma} = require "../src/suma"\nassert.equal suma(2, 3), 5\n', 'x = (\n'),
  'SQLite': ('src/suma.sql', 'create view suma as select 2 + 3 as total;\n', '2 + 3', '2 - 3',
      'tests/test_suma.sql', '.read src/suma.sql\ncreate temp table t(ok check(ok));\ninsert into t select total = 5 from suma;\n', null),
  'Nim': ('src/suma.nim', 'proc suma*(a, b: int): int = a + b\n', 'a + b', 'a - b',
      'tests/test_suma.nim', 'import suma\ndoAssert suma(2, 3) == 5\n', 'proc = =\n'),
  'Crystal': ('src/suma.cr', 'def suma(a, b)\n  a + b\nend\n', 'a + b', 'a - b',
      'spec/suma_spec.cr', 'require "../src/suma"\nraise "mal" unless suma(2, 3) == 5\n', 'def (\n'),
  'Zig': ('suma.zig', 'pub fn suma(a: i32, b: i32) i32 {\n    return a + b;\n}\n', 'a + b', 'a - b',
      'suma_test.zig', 'const std = @import("std");\nconst s = @import("suma.zig");\ntest "suma" {\n    try std.testing.expectEqual(@as(i32, 5), s.suma(2, 3));\n}\n', 'pub fn {{\n'),
  'D': ('src/suma.d', 'module suma;\nint suma(int a, int b) { return a + b; }\n', 'a + b', 'a - b',
      'tests/test_suma.d', 'import suma;\nvoid main() { assert(suma.suma(2, 3) == 5); }\n', 'module suma;\nint (\n'),
  'Pascal': ('src/sumas.pas', 'unit sumas;\ninterface\nfunction suma(a, b: integer): integer;\nimplementation\nfunction suma(a, b: integer): integer;\nbegin\n  suma := a + b;\nend;\nend.\n', 'a + b', 'a - b',
      'tests/test_suma.pas', 'program test_suma;\nuses sumas;\nbegin\n  if suma(2, 3) <> 5 then halt(1);\nend.\n', 'unit ;;\n'),
  'Ada': ('src/sumas.adb', 'package body Sumas is\n   function Suma (A, B : Integer) return Integer is\n   begin\n      return A + B;\n   end Suma;\nend Sumas;\n', 'A + B', 'A - B',
      'tests/test_suma.adb', 'with Sumas;\nprocedure Test_Suma is\nbegin\n   if Sumas.Suma (2, 3) /= 5 then\n      raise Program_Error;\n   end if;\nend Test_Suma;\n', 'package body is is\n'),
  'Vala': ('src/suma.vala', 'public int suma (int a, int b) { return a + b; }\n', 'a + b', 'a - b',
      'tests/test_suma.vala', 'int main () { return suma (2, 3) == 5 ? 0 : 1; }\n', 'public int (\n'),
  'Haxe': ('src/Suma.hx', 'class Suma {\n  public static function suma(a:Int, b:Int) return a + b;\n}\n', 'a + b', 'a - b',
      'tests/TestSuma.hx', 'class TestSuma {\n  static function main() {\n    if (Suma.suma(2, 3) != 5) throw "mal";\n  }\n}\n', null),
  'Fortran': ('src/a_suma.f90', 'module sumas\n  use tipos\ncontains\n  integer(k) function suma(a, b)\n    integer(k), intent(in) :: a, b\n    suma = a + b\n  end function\nend module\n', 'a + b', 'a - b',
      'tests/test_suma.f90', 'program prueba\n  use sumas\n  if (suma(2, 3) /= 5) error stop 1\nend program\n', 'module\nfunction (\n'),
  'VHDL': ('src/suma.vhd', 'entity suma is\n  port (a, b : in integer; s : out integer);\nend entity;\narchitecture rtl of suma is\nbegin\n  s <= a + b;\nend architecture;\n', 'a + b', 'a - b',
      'tests/suma_tb.vhd', 'entity suma_tb is\nend entity;\narchitecture sim of suma_tb is\n  signal a, b, s : integer := 0;\nbegin\n  u : entity work.suma port map (a, b, s);\n  process begin\n    a <= 2; b <= 3;\n    wait for 1 ns;\n    assert s = 5 severity failure;\n    wait;\n  end process;\nend architecture;\n', 'entity is is\n'),
  'Verilog': ('src/suma.sv', 'module suma(input [7:0] a, b, output [7:0] s);\n  assign s = a + b;\nendmodule\n', 'a + b', 'a - b',
      'tests/suma_tb.sv', 'module suma_tb;\n  reg [7:0] a = 2, b = 3;\n  wire [7:0] s;\n  suma u(a, b, s);\n  initial begin\n    #1 if (s !== 5) \$fatal(1);\n    \$finish;\n  end\nendmodule\n', 'module (\n'),
  'COBOL': ('src/suma.cob', 'IDENTIFICATION DIVISION.\nPROGRAM-ID. suma.\nDATA DIVISION.\nLINKAGE SECTION.\n01 A PIC 9(4).\n01 B PIC 9(4).\n01 R PIC S9(4).\nPROCEDURE DIVISION USING A B R.\n    COMPUTE R = A + B.\n    GOBACK.\n', 'A + B', 'A - B',
      'tests/test_suma.cob', 'IDENTIFICATION DIVISION.\nPROGRAM-ID. prueba.\nDATA DIVISION.\nWORKING-STORAGE SECTION.\n01 A PIC 9(4) VALUE 2.\n01 B PIC 9(4) VALUE 3.\n01 R PIC S9(4).\nPROCEDURE DIVISION.\n    CALL "suma" USING A B R.\n    IF R NOT = 5 MOVE 1 TO RETURN-CODE.\n    STOP RUN.\n', null),
  'Modula-2': ('src/sumas.mod', 'IMPLEMENTATION MODULE sumas;\nPROCEDURE suma(a, b: INTEGER): INTEGER;\nBEGIN\n  RETURN a + b\nEND suma;\nEND sumas.\n', 'a + b', 'a - b',
      'tests/test_suma.mod', 'MODULE test_suma;\nFROM sumas IMPORT suma;\nBEGIN\n  IF suma(2, 3) # 5 THEN HALT(1) END\nEND test_suma.\n', null),
  'Ensamblador': ('src/suma.asm', 'global suma\nsection .text\nsuma:\n  mov rax, rdi\n  add rax, rsi\n  ret\n', 'add rax', 'sub rax',
      'tests/test_suma.asm', 'global _start\nextern suma\nsection .text\n_start:\n  mov rdi, 2\n  mov rsi, 3\n  call suma\n  xor rdi, rdi\n  cmp rax, 5\n  je fin\n  mov rdi, 1\nfin:\n  mov rax, 60\n  syscall\n', null),
  'Kotlin': ('src/Suma.kt', 'fun suma(a: Int, b: Int) = a + b\n', 'a + b', 'a - b',
      'tests/SumaTest.kt', 'fun main() {\n    check(suma(2, 3) == 5)\n}\n', null),
  'Scala': ('src/Suma.scala', 'object Suma { def suma(a: Int, b: Int): Int = a + b }\n', 'a + b', 'a - b',
      'tests/SumaTest.scala', 'object SumaTest { def main(args: Array[String]): Unit = assert(Suma.suma(2, 3) == 5) }\n', null),
  'Swift': ('src/Suma.swift', 'func suma(_ a: Int, _ b: Int) -> Int { return a + b }\n', 'a + b', 'a - b',
      'tests/SumaTest.swift', '@main struct SumaTest {\n  static func main() { precondition(suma(2, 3) == 5) }\n}\n', 'func ( {\n'),
  'Objective-C': ('src/suma.m', '#import <objc/objc.h>\nint suma(int a, int b) { return a + b; }\n', 'a + b', 'a - b',
      'tests/test_suma.m', '#import <objc/objc.h>\n#include <assert.h>\nint suma(int a, int b);\nint main(void) { assert(suma(2, 3) == 5); return 0; }\n', null),
  'F#': ('src/suma.fsx', 'let suma a b = a + b\n', 'a + b', 'a - b',
      'tests/test_suma.fsx', '#load "../src/suma.fsx"\nif Suma.suma 2 3 <> 5 then exit 1\n', null),
};

/// Archivos que acompañan al código de algunos.
const extra = <String, Map<String, String>>{
  // El módulo del que depende va después por orden alfabético.
  'Fortran': {'src/z_tipos.f90': 'module tipos\n  integer, parameter :: k = 4\nend module\n'},
  'Ada': {'src/sumas.ads': 'package Sumas is\n   function Suma (A, B : Integer) return Integer;\nend Sumas;\n'},
  'Modula-2': {'src/sumas.def': 'DEFINITION MODULE sumas;\nPROCEDURE suma(a, b: INTEGER): INTEGER;\nEND sumas.\n'},
};

void main() {
  test('la tabla no se contradice', () {
    final vistas = <String>{};
    for (final l in Lenguaje.todos) {
      for (final e in l.extensiones) {
        expect(vistas.add(e), isTrue, reason: 'dos lenguajes usan .$e');
        expect(Lenguaje.soloEdicion, isNot(contains(e)));
      }
      if (l.prueba != null) {
        expect(Lenguaje.esPrueba(l.rutaPrueba), isTrue, reason: l.nombre);
        expect(Proteccion.esPrueba(l.rutaPrueba), isTrue, reason: l.nombre);
        expect(casos, contains(l.nombre), reason: 'sin caso real');
      }
    }
    for (final (n, t, l) in [
      ('a.m', '#import <x.h>\n', 'Objective-C'), ('a.m', 'x = 1;\n', 'Octave'),
      ('a.v', 'module a(input b);\n', 'Verilog'), ('a.v', 'fn main() {}\n', 'V'),
    ]) {
      expect(Lenguaje.de(n, t)?.nombre, l);
    }
    // Ni los lenguajes con suite propia ni los datos son pruebas sueltas.
    for (final n in ['tests/test_a.py', 'test_datos.csv', 'src/latest.lua', 'Makefile', 'src/contest.rb']) {
      expect(Lenguaje.esPrueba(n), isFalse, reason: n);
    }
  });

  if (!Aislamiento.disponible) return;
  final obligados = (Platform.environment['ANTICRISTO_LENGUAJES'] ?? '').split(',').where((x) => x.isNotEmpty).toSet();
  test('los lenguajes pedidos existen', () => expect(casos.keys, containsAll(obligados)));
  final h = HerramientasProyecto(Directory.systemTemp.createTempSync('lenguajes-').path);

  for (final MapEntry(key: nombre, value: (ruta, codigo, bueno, malo, rutaPrueba, prueba, roto)) in casos.entries) {
    final l = Lenguaje.de(ruta, codigo)!;
    final falta = [
      ...l.exes.where((x) => h.entornoDe(x) == null),
      // Cuando Code prueba este mismo proyecto, esto ya corre aislado en /work: se ve
      // el programa (/usr) pero no su configuración (/etc), y R no arranca sin ella.
      if (Directory.current.path == '/work')
        for (final x in l.exes.expand((x) => x.split('|')))
          for (final d in Lenguaje.configuracion[x] ?? const <String>[])
            if (FileSystemEntity.typeSync(d) == FileSystemEntityType.notFound) d,
    ];
    test('$nombre: distingue el código bueno del malo', () async {
      expect(falta, isEmpty);
      final d = await Directory.systemTemp.createTemp('lengua-');
      addTearDown(() => d.delete(recursive: true));
      final archivos = {ruta: codigo, ...?extra[nombre]};
      for (final e in archivos.entries) {
        File('${d.path}/${e.key}')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(e.value);
      }
      // La prueba la crea el agente: antes no había ninguna.
      final r = await LocalRepo.open(d.path);
      expect(r.puedeProbar, isTrue);
      r.files.create(rutaPrueba, prueba);
      final si = await r.test();
      expect(si.passed, isTrue, reason: si.output);
      r.files.updateCopy(ruta, codigo.replaceFirst(bueno, malo), codigo);
      final no = await r.test();
      expect(no.passed, isFalse, reason: 'la prueba no nota el fallo:\n${no.output}');

      final c = await r.comprobar();
      expect(c?.passed, isNot(false), reason: 'es sintaxis válida: ${c?.output}');
      if (roto == null) return;
      r.files.updateCopy(ruta, roto, codigo.replaceFirst(bueno, malo));
      final s = await r.comprobar();
      expect(s?.passed, isFalse, reason: 'no avisa de la sintaxis rota');
    },
        timeout: const Timeout(Duration(minutes: 5)),
        skip: falta.isNotEmpty && !obligados.contains(nombre) ? 'falta ${falta.join(', ')}' : false);
  }
}
