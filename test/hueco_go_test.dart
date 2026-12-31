// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// test/hueco_go_test.dart
//
// Qué valor espera una prueba de Go y cuál da el programa. Lo segundo, con Go de verdad.
import 'dart:io';

import 'package:lili/services/code/code_agent.dart';
import 'package:lili/services/code/context_policy.dart';
import 'package:lili/services/code/contraste.dart';
import 'package:lili/services/code/hueco_go.dart';
import 'package:lili/services/code/repository.dart';
import 'package:lili/services/code/tarea_code.dart';
import 'package:lili/services/code/aislamiento.dart';
import 'package:test/test.dart';

const _codigo = '''
package x

import "errors"

type Par struct{ A, B int }

func (p Par) Suma() int { return p.A + p.B }
func Dobla(v []int) []int {
	r := []int{}
	for _, n := range v {
		r = append(r, n*2)
	}
	return r
}
func Pares(n int) []Par      { return []Par{{n, n}, {1, 2}} }
func Vale(n int) bool        { return n > 3 }
func Di(s string) string     { return "¡" + s + "!" }
func Mitad(n int) (int, error) {
	if n%2 != 0 {
		return 0, errors.New("impar")
	}
	return n / 2, nil
}
''';

String caso(String cuerpo) =>
    'package x\n\nimport (\n\t"testing"\n${cuerpo.contains('reflect.') ? '\t"reflect"\n' : ''})\n\nfunc TestContrasteA(t *testing.T) {\n$cuerpo}\n';

/// El caso, lo que espera y lo que da el programa.
final _casos = <(String, String, String)>[
  ('\tif got := Di("a"); got != "b" {\n\t\tt.Fatalf("Di(a) = %q; if want {", got)\n\t}\n', '"b"', '"¡a!"'),
  ('\twant := []int{2, 5}\n\tgot := Dobla([]int{1, 2})\n\tif !reflect.DeepEqual(got, want) {\n\t\tt.Errorf("got %v, want %v", got, want)\n\t}\n', '[]int{2, 5}', '[]int{2, 4}'),
  ('\tgot := Pares(7)\n\twant := []Par{\n\t\t{7, 7},\n\t\t{1, 3},\n\t}\n\tif !reflect.DeepEqual(got, want) {\n\t\tt.Errorf("mal")\n\t}\n', '[]Par{\n\t\t{7, 7},\n\t\t{1, 3},\n\t}', '[]Par{Par{A:7, B:7}, Par{A:1, B:2}}'),
  ('\tif Vale(3) {\n\t\tt.Fatal("no vale")\n\t}\n', 'false', 'false'),
  ('\tif !(Par{1, 3}).Suma2() {\n\t\tt.Fatal("x")\n\t}\n', 'true', ''),
  ('\tgot, err := Mitad(8)\n\tif err != nil {\n\t\tt.Fatal(err)\n\t}\n\tif got != 5 {\n\t\tt.Fatal(got)\n\t}\n', '5', '4'),
  ('\tif (Par{1, 3}).Suma() != 5 {\n\t\tt.Fatal("x")\n\t}\n', '5', '4'),
];

void main() {
  const ruta = 'contraste_test.go';

  test('encuentra lo que espera cada forma de escribirlo', () {
    for (final (c, espera, _) in _casos) {
      final h = Contraste.huecoEsperado(caso(c), ruta);
      expect(h?.$2, espera, reason: c);
    }
    for (final c in [
      '\tif Suma(1) != 2 {\n\t\tt.Fatal()\n\t}\n\tif Suma(2) != 3 {\n\t\tt.Fatal()\n\t}\n',
      '\tif _, err := Mitad(3); err == nil {\n\t\tt.Fatal("x")\n\t}\n',
      '\tif a, b := F(1), 2; a != 1 || b != 2 {\n\t\tt.Fatal("x")\n\t}\n',
      '\tfor _, c := range casos {\n\t\tif F(c.a) != c.b {\n\t\t\tt.Fatal("x")\n\t\t}\n\t}\n',
    ]) {
      expect(Contraste.huecoEsperado(caso(c), ruta), isNull, reason: c);
    }
  });

  test('los mismos valores escritos de otra forma', () {
    bool igual(String a, String b) => Contraste.mismoValor(a, b, ruta);
    expect(igual('[]x.Par{x.Par{A:7, B:-1}, x.Par{A:1, B:2}}', '[]Par{{7, -1}, {1, 2},}'), isTrue);
    expect(igual('[]int(nil)', '[]int{}'), isTrue);
    expect(igual('2.0', '2'), isTrue);
    expect(igual('2.05', '2'), isFalse);
    expect(igual('map[string]int{"a: 1":2}', 'map[string]int{"a: 1": 2}'), isTrue);
    expect(igual('"x.a"', '"a"'), isFalse);
    expect(igual('map[bool]int{true:1}', 'map[bool]int{false:1}'), isFalse);
  });

  test('cambia los datos y no los mensajes', () {
    final v = Contraste.variantes(caso(_casos[1].$1), ruta);
    expect(v, contains(contains('Dobla([]int{2, 1})')));
    expect(v, contains(contains('Dobla([]int{})')));
    expect(v.every((c) => c.contains('want := []int{2, 5}') && c.contains('"got %v, want %v"')), isTrue);
    expect(Contraste.numeros(caso(_casos[5].$1), ruta).single.sitio, 'Mitad#0');
    // El valor va antes que la llamada.
    expect(
        Contraste.variantes(caso('\twant := 3\n\tif got := F(4); got != want {\n\t\tt.Fatal("4")\n\t}\n'), ruta),
        contains(allOf(contains('F(5)'), contains('want := 3'), contains('"4"'))));
  });

  final go = Process.runSync('which', ['go']).exitCode == 0;
  test('la salida dice qué da el programa, y con ese valor la prueba pasa', () async {
    Future<ProcessResult> corre(String c) async {
      final dir = Directory.systemTemp.createTempSync('hueco');
      try {
        File('${dir.path}/go.mod').writeAsStringSync('module x\n\ngo 1.21\n');
        File('${dir.path}/x.go').writeAsStringSync(_codigo);
        File('${dir.path}/$ruta').writeAsStringSync(c);
        return await Process.run('go', ['test', './...'], workingDirectory: dir.path);
      } finally {
        dir.deleteSync(recursive: true);
      }
    }

    await Future.wait(_casos.where((c) => c.$3.isNotEmpty).map((x) async {
      final c = caso(x.$1);
      final r = await corre(Contraste.sonda(c, ruta)!);
      final v = Contraste.obtenido('${r.stdout}');
      expect(v, isNotNull, reason: '${Contraste.sonda(c, ruta)}\n${r.stdout}${r.stderr}');
      final dado = Contraste.comoCodigo(v!, c, ruta);
      expect(dado, x.$3);
      final h = Contraste.huecoEsperado(c, ruta)!;
      final lleno = await corre('${h.$1}$dado${h.$3}');
      expect(lleno.exitCode, 0, reason: '${lleno.stdout}${lleno.stderr}');
    }));
    // Si el programa da un error, no hay valor.
    final r = await corre(Contraste.sonda(caso(_casos[5].$1.replaceFirst('8', '7')), ruta)!);
    expect(r.exitCode, isNot(0));
    expect(Contraste.obtenido('${r.stdout}'), isNull);
    expect(HuecoGo.de(caso('\tF()\n')), isNull);
  }, skip: go ? false : 'requiere Go', timeout: const Timeout(Duration(minutes: 2)));

  // Con «>» también pasan las pruebas: solo se nota con 10 justas.
  for (final (cuenta, bueno) in [('n >= 10', true), ('n > 10', false)]) {
    test('«$cuenta» ${bueno ? '' : 'yerra en el límite y no '}sale verificado', () async {
      final dir = Directory.systemTemp.createTempSync('precio');
      try {
        String codigo(String c) =>
            'package x\n\nfunc Precio(n int) int {\n\tif $c {\n\t\treturn n * 4\n\t}\n\treturn n * 5\n}\n';
        String prueba(String nombre, String a, int da) =>
            'package x\n\nimport "testing"\n\nfunc Test$nombre(t *testing.T) {\n'
            '\tif got := Precio($a); got != $da {\n\t\tt.Fatalf("da %d", got)\n\t}\n}\n';
        File('${dir.path}/go.mod').writeAsStringSync('module x\n\ngo 1.21\n');
        File('${dir.path}/precio.go').writeAsStringSync(codigo('n > 99'));
        File('${dir.path}/precio_test.go').writeAsStringSync(prueba('Precio', '20', 80));
        final repo = await LocalRepo.open(dir.path);
        final log = <String>[];
        var paso = 0;
        final r = await TareaCode(repo, const ContextPolicy(8192),
            (sistema, x, {maxTokens, temperatura}) async {
          if (sistema == Contraste.sistema) return '```go\n${prueba('Treinta', '30', 120)}```';
          if (sistema == Contraste.sistemaOlvido) return '```go\n${codigo('n > 99')}```';
          if (sistema == Contraste.sistemaCuenta) {
            // Quien hace la cuenta la hace bien.
            final n = int.parse(RegExp(r'Precio\((-?\d+)\)').allMatches(x).last[1]!);
            return 'VALOR: ${n * (n >= 10 ? 4 : 5)}';
          }
          return ['plan', '{"tool":"write","file":"precio.go"}\n```\n${codigo(cuenta)}```\n', '{"final":"hecho"}'][
              paso < 2 ? paso++ : 2];
        }, log.add, () => false)
            .ejecutar('Baja el precio de 5 a 4 desde 10 unidades', ModoCode.programar);
        expect(r.verificado, bueno, reason: log.join('\n'));
      } finally {
        dir.deleteSync(recursive: true);
      }
    }, skip: go && Aislamiento.disponible ? false : 'requiere Go y aislamiento',
        timeout: const Timeout(Duration(minutes: 3)));
  }
}
