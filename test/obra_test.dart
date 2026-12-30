// Proyectos nuevos en cualquier lenguaje: qué se pide, dónde va y qué arregla
// el código sin gastar modelo.
import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/accion_modelo.dart';
import 'package:vierordt/services/code/app_datos.dart';
import 'package:vierordt/services/code/casos.dart';
import 'package:vierordt/services/code/arreglo_compilador.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/gramatica_code.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/obra.dart';
import 'package:vierordt/services/code/tarea_code.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

import '../tool/gramaticas_code.dart';

const _f = '```';

void main() {
  test('reconoce el lenguaje del encargo', () {
    String? e(String t) => Obra.para(t)?.extension;
    expect(e('crea un programa en rust que cuente palabras'), 'rs');
    expect(e('Hazme una calculadora en Python'), 'py');
    expect(e('escribe una API en go'), 'go');
    expect(e('crea una lista enlazada en C'), 'c');
    expect(e('crea una lista enlazada en C++'), 'cpp');
    expect(e('crea una clase en C# para facturas'), 'cs');
    expect(e('crea en Kotlin un conversor'), 'kt');
    expect(e('crea un juego de ahorcado en lua'), 'lua');
    expect(e('crea src/cadena.h y src/cadena.c con una función'), 'c');
    expect(e('crea una web con node.js'), 'js');
    expect(e('corrige la suma en rust'), isNull); // no pide crear
    expect(e('crea una función que vaya a la tienda'), isNull);
    expect(Obra.rutas('Crea lib/a.rb y usa v1.2 y node.js'), ['lib/a.rb']);
  });

  test('lee el reparto en archivos y descarta pruebas y repetidos', () {
    final o = Obra.para('crea un inventario en python')!;
    expect(o.leer('1. modelo.py: clase Producto\n- `tienda.py`: clase Tienda\ntest_x.py: pruebas\nmodelo.py: otra\nnota'),
        [('modelo.py', 'clase Producto'), ('tienda.py', 'clase Tienda')]);
  });

  test('ve un archivo mal cerrado sin compilador', () {
    expect(Obra.estructura('rs', "fn a<'a>(s: &'a str) -> char { '}' }\n"), isNull);
    expect(Obra.estructura('js', 'const a = `x \${y} {`; // {\n'), isNull);
    expect(Obra.estructura('py', "def a():\n    '''{'''\n    return [1]  # (\n"), isNull);
    expect(Obra.estructura('go', 'func a() {\n\tif x {\n}\n'), contains('sin cerrar'));
    expect(Obra.estructura('java', 'class A { }}'), contains('sobra'));
    expect(Obra.estructura('hs', 'f x = (x'), isNull); // no se opina
  });

  group('arreglos que da el compilador', () {
    test('Rust: importa', () {
      final r = ArregloCompilador.aplicar('src/lib.rs', 'fn a() {}\n',
          'help: consider importing this struct\n  |\n1 + use std::collections::HashMap;\n  |\n');
      expect(r, 'use std::collections::HashMap;\nfn a() {}\n');
      expect(ArregloCompilador.aplicar('src/lib.rs', r!, '1 + use std::collections::HashMap;'), isNull);
    });
    test('Go: quita lo que sobra y pone lo que falta', () {
      expect(
          ArregloCompilador.aplicar('a.go', 'package a\n\nimport (\n\t"os"\n\t"fmt"\n)\n\nfunc F() { fmt.Print(strings.ToUpper("a")) }\n',
              './a.go:4:2: "os" imported and not used\n./a.go:8:24: undefined: strings\n./a.go:9:1: undefined: Cosa'),
          'package a\n\nimport "strings"\n\nimport (\n\t"fmt"\n)\n\nfunc F() { fmt.Print(strings.ToUpper("a")) }\n');
    });
    test('C: incluye la cabecera', () {
      expect(
          ArregloCompilador.aplicar('src/a.c', 'int f(char *s) { return strlen(s); }\n',
              "src/a.c:1:25: error: implicit declaration of function ‘strlen’ [-Wimplicit]"),
          '#include <string.h>\nint f(char *s) { return strlen(s); }\n');
    });
    test('no toca nada si el compilador no lo dice', () {
      expect(ArregloCompilador.aplicar('a.rs', 'x', 'error[E0499]: cannot borrow'), isNull);
      expect(ArregloCompilador.aplicar('a.py', 'x', 'NameError'), isNull);
    });
  });

  test('levanta un proyecto de otro lenguaje aunque aquí no se pueda ejecutar', () async {
    final r = MemoryRepo.nuevo('x');
    final gramaticas = <String>[];
    final res = await TareaCode(r, const ContextPolicy(4096), (s, x, {maxTokens, temperatura}) async => '',
        (_) {}, () => false,
        guiado: (s, x, g, {maxTokens, temperatura}) async {
          gramaticas.add(g);
          return gramaticas.length == 1 ? '${_f}rust\npub fn doble(n: i32) -> i32 {\n    n * 2\n$_f'
              : '${_f}rust\npub fn doble(n: i32) -> i32 {\n    n * 2\n}\n$_f';
        }).ejecutar('crea en Rust una función doble', ModoCode.programar);
    expect(r.files.names.toSet(), {'Cargo.toml', 'src/lib.rs'});
    expect(Obra.estructura('rs', r.files.contents('src/lib.rs')), isNull);
    expect(gramaticas.first, GramaticaCode.codigo);
    expect(res.verificado || res.duda, isFalse);
  });

  final modelo = Platform.environment['VIERORDT_TEST_MODEL'];
  test('Chromium prueba las gramáticas que usa Code', () {
    expect(File('tool/e2e_web/gramaticas.json').readAsStringSync(), gramaticasCode(),
        reason: 'dart run tool/gramaticas_code.dart tool/e2e_web/gramaticas.json');
  });

  test('las gramáticas de Code valen en el motor y se cumplen', () async {
    final m = await LlamaModel.load(modelo!, nCtx: 1024);
    Future<String> con(String g, int n) => m.generate('<|im_start|>user\n¿Qué hora es?<|im_end|>\n<|im_start|>assistant\n',
        sampling: LlamaSampling(nPredict: n, temperature: 0, gramatica: g), stops: const ['<|im_end|>']).join();
    try {
      expect(await con(GramaticaCode.codigo, 60), startsWith(_f));
      expect(await con(GramaticaCode.archivos('py'), 60), matches(RegExp(r'^[a-zA-Z]\w*\.py: ')));
      final t = await con(GramaticaCode.acciones(['src/a.js'], ['src/a.js', 'test/b.js']), 200);
      expect(t, matches(RegExp(r'^(Causa: .+\n+)?\{"(tool|final)":"')));
      if (t.contains('}\n')) expect(AccionModelo.leerTodas('$t\n$_f'), isNotEmpty);
      final casos = await con(Casos.gramatica, 200);
      expect(AccionModelo.sinPensar(casos), startsWith('caso: '));
      expect(Casos.leer(casos), isNotEmpty, reason: casos);
      expect(AccionModelo.sinPensar(await con(AppDatos.gramatica, 60)), allOf(startsWith('app: '), contains('entidad: ')));
      final muchos = [for (var i = 0; i < 500; i++) 'src/con espacio y "comilla"$i.js'];
      expect(await con(GramaticaCode.acciones(muchos, muchos, bloque: true), 8), isNotEmpty);
      await expectLater(con('root ::= (', 8), throwsA(isA<LlamaException>()));
      expect(await con('', 8), isNot(startsWith(_f)));
    } finally {
      await m.dispose();
    }
  }, skip: modelo == null ? 'define VIERORDT_TEST_MODEL' : false, timeout: const Timeout(Duration(minutes: 3)));
}
