// Los casos que dice el modelo se convierten en pruebas que se ejecutan de
// verdad: cada lenguaje tiene un caso bueno y uno malo, y se sabe cuál falla.
import 'dart:io';

import 'package:test/test.dart';
import 'package:lili/services/code/aclaraciones.dart';
import 'package:lili/services/code/aislamiento.dart';
import 'package:lili/services/code/casos.dart';
import 'package:lili/services/code/js_local.dart';
import 'package:lili/services/code/code_agent.dart';
import 'package:lili/services/code/repository.dart';

const _base = 'caso: suma dos\nusa:\nllama: suma(2, 3)\nda: 5\n'
    'caso: este está mal\nusa:\nllama: suma(2, 2)\nda: 5\n'
    'caso: no admite negativos\nusa:\nllama: suma(-1, 2)\nda: ERROR\n';

void main() {
  test('lee los casos y descarta lo que no comprueba nada', () {
    final c = Casos.leer('caso: uno\nusa: const c = new Carrito();\nusa: c.agregar("a", 20, 2);\nllama: c.total();\nda: 40\n\n'
        'caso: se compara consigo\nusa: \nllama: suma(1)\nda: suma(1)\ncaso: cortado\nllama: x(');
    expect(c, hasLength(1));
    expect(c.single.usa, ['const c = new Carrito();', 'c.agregar("a", 20, 2);']);
    expect(c.single.llama, 'c.total()');
    final d = Casos.leer(_base);
    expect(d.map((x) => x.esError), [false, false, true]);
    // Dos valores distintos para lo mismo: el modelo no lo sabe.
    expect(Casos.unir([...d, const Caso('otro', [], 'suma(2,3)', '6')]).map((x) => x.llama), ['suma(2, 2)', 'suma(-1, 2)']);
  });

  test('el valor delante de la llamada, y «debe dar» detrás', () {
    List<String> l(String t) => [for (final c in Casos.delEncargo(t)) '${c.llama}=${c.da}'];
    expect(l("Falla: '100' para metric(100, '', 1) y '1 k' para metric(1000, '', 0)."),
        ["metric(100, '', 1)='100'", "metric(1000, '', 0)='1 k'"]);
    expect(l('SI(1e-30, "F") debe dar "1 qF".'), ['SI(1e-30, "F")="1 qF"']);
    expect(l('f(1) da 2 y debe dar 3'), ['f(1)=3']);
  });

  test('saca los ejemplos del encargo, pero no la firma', () {
    final c = Casos.delEncargo('Crea romano(n). Por ejemplo, romano(4) devuelve "IV" y `romano(9)` -> "IX". '
        'es_par(n) devuelve 1 si es par. suma([1, 2], (3)) = 6');
    expect(c.map((x) => '${x.llama}=${x.da}'), ['romano(4)="IV"', 'romano(9)="IX"', 'suma([1, 2], (3))=6']);
    expect(c.every((x) => x.delEncargo), isTrue);
    // Lo que dice la persona manda sobre lo que dice el modelo.
    expect(Casos.unir([const Caso('m', [], 'romano(4)', '"IIII"'), ...c]).firstWhere((x) => x.llama == 'romano(4)').da, '"IV"');
  });

  test('de los archivos solo enseña lo que se ve de fuera', () {
    final f = Casos.firmas('js', 'class A {\n  total() {\n    return this.x * 0.9;\n  }\n}\nmodule.exports = { A };\n');
    expect(f, contains('total()'));
    expect(f, isNot(contains('0.9')));
    expect(Casos.firmas('go', 'package p\n\nfunc F(n int) (string, error) {\n\treturn "", nil\n}\n'), 'func F(n int) (string, error)');
    expect(Casos.firmas('c', 'int f(const char *s) {\n    if (x) {\n    return 1;\n}\n'), 'int f(const char *s)');
  });

  test('los límites y porcentajes se dan con símbolos', () {
    final a = Aclaraciones.de('A partir de 100 de total se descuenta el 10 %. Convierte de 1 a 3999. '
        'Error por debajo de 0. Redondea a un decimal. No admite más de 5 y sube más de un 20 %.').join('\n');
    expect(a, contains('>= 100'));
    expect(a, contains('multiplicar por 0.9'));
    expect(a, contains('1 y 3999 valen'));
    expect(a, contains('< 0'));
    expect(a, contains('nunca división entera'));
    expect(a, contains('> 5'));
    expect(a, isNot(contains('20')));
    const dec = 'redondeado a un decimal';
    final reglas = Casos.conReglas(const [
      Caso('a', [], 'T.f(1)', '33.8'), Caso('b', [], 'T.g(100)', '37.77'), Caso('c', [], 'T.g(-900)', 'ERROR'),
      Caso('d', [], 'T.g(1)', '-17.22'),
    ], 'rb', 'con los métodos f y g, redondeados a un decimal');
    expect(reglas.map((c) => c.da), ['(T.f(1)).round(1)', '(T.g(1)).round(1)', '33.8', '37.8', 'ERROR', '-17.2']);
    // Con dos funciones no se sabe cuál redondea.
    expect(Casos.conReglas(const [Caso('a', [], 'f(1)', '1.25'), Caso('b', [], 'g(1)', '2')], 'py', 'f redondeado a un decimal y g'), hasLength(2));
    expect(Casos.conReglas(const [Caso('a', [], 'f(1)', '1.25')], 'py', 'suma dos decimales'), hasLength(1));
    expect(Aclaraciones.divisiones('rb', dec, '(f - 32) * 5 / 9'), '(f - 32) * 5 / 9.0');
    expect(Aclaraciones.divisiones('rb', dec, "x = '1/2' # 3 / 4\n# 3 / 4\na / 2.5"), "x = '1/2' # 3 / 4\n# 3 / 4\na / 2.5");
    expect(Aclaraciones.divisiones('rb', 'divide en partes', 'a / 2'), 'a / 2');
    expect(Aclaraciones.divisiones('c', dec, 'n / 2 + 5 / 9 * f'), 'n / 2 + 5 / 9.0 * f');
    expect(Aclaraciones.divisiones('py', dec, 'a / 2'), 'a / 2');
    expect(Aclaraciones.de('cambia cada grupo de espacios por un guion').single, contains('+'));
    expect(Aclaraciones.con('Crea una pila en Python'), 'Crea una pila en Python');
  });

  // Lenguaje → código, archivo, prueba y programas que hacen falta.
  const lenguajes = {
    'py': ('def suma(a, b):\n    if a < 0:\n        raise ValueError("no")\n    return a + b\n', 'cuentas.py', 'tests/test_nueva.py', '/usr/bin/python3'),
    'js': ('function suma(a, b) {\n  if (a < 0) throw new Error("no");\n  return a + b;\n}\nmodule.exports = { suma };\n', 'src/cuentas.js', 'test/nueva.test.js', 'QuickJS o Node aislado'),
    'ts': ('export function suma(a: number, b: number): number {\n  if (a < 0) throw new Error("no");\n  return a + b;\n}\n', 'src/cuentas.ts', 'test/nueva.test.ts', 'node'),
    'go': ('package proyecto\n\nimport "errors"\n\nfunc suma(a, b int) (int, error) {\n\tif a < 0 {\n\t\treturn 0, errors.New("no")\n\t}\n\treturn a + b, nil\n}\n', 'cuentas.go', 'nueva_test.go', 'go'),
    'rs': ('pub fn suma(a: i32, b: i32) -> Result<i32, String> {\n    if a < 0 { return Err("no".into()); }\n    Ok(a + b)\n}\n', 'src/lib.rs', 'tests/nueva.rs', 'cargo'),
    'rb': ('def suma(a, b)\n  raise ArgumentError if a < 0\n  a + b\nend\n', 'lib/cuentas.rb', 'test/nueva_test.rb', 'ruby'),
    'php': ('<?php\nfunction suma(int \$a, int \$b): int {\n    if (\$a < 0) { throw new InvalidArgumentException("no"); }\n    return \$a + \$b;\n}\n', 'src/cuentas.php', 'tests/test_nueva.php', 'php'),
    'java': ('public class Cuentas {\n    static int suma(int a, int b) {\n        if (a < 0) throw new IllegalArgumentException();\n        return a + b;\n    }\n}\n', 'src/Cuentas.java', 'test/NuevaTest.java', 'javac'),
    'c': ('#include "cuentas.h"\nint suma(int a, int b) { return a + b; }\n', 'src/cuentas.c', 'tests/test_nueva.c', 'gcc'),
    'cpp': ('#include "cuentas.hpp"\n#include <stdexcept>\nint suma(int a, int b) { if (a < 0) throw std::invalid_argument("no"); return a + b; }\n', 'src/cuentas.cpp', 'tests/test_nueva.cpp', 'g++'),
    'dart': ('int suma(int a, int b) {\n  if (a < 0) throw ArgumentError();\n  return a + b;\n}\n', 'lib/cuentas.dart', 'test/run.dart', 'dart'),
  };
  const config = {
    'go': {'go.mod': 'module proyecto\n\ngo 1.21\n'},
    'rs': {'Cargo.toml': '[package]\nname = "proyecto"\nversion = "0.1.0"\nedition = "2021"\n'},
    'ts': {'package.json': '{"type":"module"}'},
    'c': {'src/cuentas.h': 'int suma(int a, int b);\n'},
    'cpp': {'src/cuentas.hpp': 'int suma(int a, int b);\n'},
    'dart': {'pubspec.yaml': 'name: proyecto\nenvironment:\n  sdk: ^3.0.0\n'},
  };
  bool hay(String x) => x.startsWith('/') ? File(x).existsSync() : (Platform.environment['PATH'] ?? '').split(':').any((d) => File('$d/$x').existsSync());
  lenguajes.forEach((ext, l) {
    final disponible = ext == 'js'
        ? JsLocal.disponible || (Aislamiento.disponible && hay('/usr/bin/node'))
        : Aislamiento.disponible && hay(l.$4);
    test('$ext: se ejecutan y se sabe cuál falla', () async {
      final d = Directory.systemTemp.createTempSync('casos');
      try {
        final texto = switch (ext) { 'java' => _base.replaceAll('suma(', 'Cuentas.suma('), _ => _base };
        final casos = Casos.leer(texto).where((c) => ext != 'c' || !c.esError).toList();
        final fuentes = {l.$2: l.$1, for (final e in (config[ext] ?? {}).entries) if (e.key.contains('/')) e.key: e.value};
        Future<TestResult> con(List<Caso> casos) async {
          final t = Casos.archivo(ext, casos, fuentes)!;
          for (final e in {...fuentes, ...?config[ext], l.$3: t}.entries) {
            File('${d.path}/${e.key}')..createSync(recursive: true)..writeAsStringSync(e.value);
          }
          return (await LocalRepo.open(d.path)).test();
        }

        final mal = await con(casos);
        expect(mal.passed, isFalse);
        expect(Casos.fallan(mal.output, casos.length), {1}, reason: mal.output);
        final bien = await con([for (final (i, c) in casos.indexed) if (i != 1) c]);
        expect(bien.passed, isTrue, reason: bien.output);
      } finally {
        d.deleteSync(recursive: true);
      }
    }, skip: disponible ? false : 'falta ${l.$4}', timeout: const Timeout(Duration(minutes: 3)));
  });
}
