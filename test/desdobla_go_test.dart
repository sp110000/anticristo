// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// test/desdobla_go_test.dart
//
// Una prueba de Go con una tabla o con varias comparaciones, en casos sueltos. Con Go de
// verdad se comprueba que cada caso compila y dice lo mismo que la prueba de la que sale.
import 'dart:io';

import 'package:lili/services/code/contraste.dart';
import 'package:lili/services/code/desdobla_go.dart';
import 'package:lili/services/code/hueco_go.dart';
import 'package:test/test.dart';

const _codigo = '''
package x

import "errors"

func Suma(a, b int) int { return a + b }
func Divide(a, b int) (int, int) { return a / b, a % b }
func Largo(s string) int64 { return int64(len(s)) }
func Par(n int) bool { return n%2 == 0 }
func Dobla(v []int) []int {
	var r []int
	for _, n := range v {
		r = append(r, n*2)
	}
	return r
}
func Mitad(n int) (int, error) {
	if n%2 != 0 {
		return 0, errors.New("impar")
	}
	return n / 2, nil
}

type Cola struct{ v []int }

func (c *Cola) Mete(n int) { c.v = append(c.v, n) }
func (c *Cola) Largo() int { return len(c.v) }
func (c *Cola) Saca() int {
	n := c.v[0]
	c.v = c.v[1:]
	return n
}
''';

String prueba(String cuerpo, {String fuera = ''}) =>
    'package x\n\nimport (\n\t"testing"\n${cuerpo.contains('reflect.') ? '\t"reflect"\n' : ''})\n\n'
    '${fuera}func TestA(t *testing.T) {\n$cuerpo}\n';

/// Cada prueba, lo que esperan sus casos y si además hay que dejarla entera.
final _buenas = <String, (String, List<String>, bool)>{
  'tabla con nombres': (
    prueba('''
	casos := []struct {
		nombre string
		a, b   int
		quiero int // la suma, don't ask
	}{
		{nombre: "uno", a: 1, b: 2, quiero: 3},
		{nombre: "nada", quiero: 0},
		{"menos", -1, -2, -3},
	}
	for _, c := range casos {
		c := c
		t.Run(c.nombre, func(t *testing.T) {
			t.Parallel()
			if got := Suma(c.a, c.b); got != c.quiero {
				t.Errorf("Suma(%d, %d) = %d, want %d", c.a, c.b, got, c.quiero)
			}
		})
	}
'''.replaceFirst('{"menos", -1, -2, -3}', '{nombre: "menos", a: -1, b: -2, quiero: -3}')),
    ['3', '0', '-3'],
    false
  ),
  'tabla sin nombres, escrita en el for': (
    prueba('''
	for i, c := range []struct{ n int; par bool }{{1, false}, {2, true}} {
		if got := Par(c.n); got != c.par {
			t.Errorf("%d: %v", i, got)
		}
	}
'''),
    ['false', 'true'],
    false
  ),
  'un mapa de dato a resultado': (
    prueba('''
	for s, n := range map[string]int64{"sol": 3, "{": 1} {
		if Largo(s) != n {
			t.Fatal(s)
		}
	}
'''),
    ['3', '1'],
    false
  ),
  'tipo con nombre, listas y errores': (
    prueba('''
	casos := []caso{{in: []int{1, 2}, out: []int{2, 4}}, {out: nil}}
	for _, c := range casos {
		if got := Dobla(c.in); !reflect.DeepEqual(got, c.out) {
			t.Errorf("da %v y no %v", got, c.out)
		}
	}
''', fuera: 'type caso struct {\n\tin  []int\n\tout []int\n}\n\n'),
    ['[]int{2, 4}'],
    true
  ),
  'filas que esperan un error': (
    prueba('''
	casos := []struct {
		n, da int
		mal   bool
	}{{8, 4, false}, {7, 0, true}}
	for _, c := range casos {
		got, err := Mitad(c.n)
		if c.mal {
			if err == nil {
				t.Fatal("sin error")
			}
			continue
		}
		if err != nil {
			t.Fatal(err)
		}
		if got != c.da {
			t.Errorf("da %d", got)
		}
	}
'''),
    ['4'],
    true
  ),
  'varios if': (
    prueba('''
	if got := Suma(1, 2); got != 3 {
		t.Errorf("da %d", got)
	}
	if got := Suma(2, 2); got != 4 {
		t.Errorf("da %d", got)
	}
'''),
    ['3', '4'],
    false
  ),
  'dos resultados en una condición': (
    prueba('''
	if c, r := Divide(7, 2); c != 3 || r != 1 {
		t.Error("mal")
	}
'''),
    ['3', '1'],
    false
  ),
  'la misma variable otra vez, con su error': (
    prueba('''
	got, err := Mitad(8)
	if err != nil {
		t.Fatal(err)
	}
	if got != 4 {
		t.Fatal(got)
	}
	got, err = Mitad(2)
	if err != nil || got != 1 {
		t.Fatal(got, err)
	}
'''),
    ['4', '1'],
    false
  ),
  'lo que se va guardando': (
    prueba('''
	c := &Cola{}
	c.Mete(5)
	if c.Largo() != 1 {
		t.Fatal()
	}
	c.Mete(6)
	if n := c.Largo(); n != 2 {
		t.Fatal(n)
	}
'''),
    ['1', '2'],
    false
  ),
  'cada comparación cambia el objeto': (
    prueba('''
	c := &Cola{v: []int{7, 8, 9}}
	if got := c.Saca(); got != 7 {
		t.Fatal(got)
	}
	if c.Saca() != 8 {
		t.Fatal("no")
	}
	if n := c.Saca(); n != 9 {
		t.Fatal(n)
	}
'''),
    ['7', '8', '9'],
    false
  ),
};

/// Lo que no se entiende entero se queda como está.
final _enteras = <String, String>{
  'un solo if': prueba('\tif Suma(1, 2) != 3 {\n\t\tt.Fatal()\n\t}\n'),
  'dos condiciones a la vez': prueba('\tif Par(2) != true && Par(4) != true {\n\t\tt.Fatal()\n\t}\n\tif Par(3) {\n\t\tt.Fatal()\n\t}\n'),
  'se usa la fila entera': prueba('\tfor _, c := range []struct{ a, b int }{{1, 2}, {3, 4}} {\n\t\tif Suma(c.a, c.b) != 3 {\n\t\t\tt.Fatal(c)\n\t\t}\n\t}\n'),
  'acumula entre filas': prueba('\ts := 0\n\tfor _, n := range []int{1, 2} {\n\t\ts += Suma(n, 0)\n\t}\n\tif s != 3 {\n\t\tt.Fatal(s)\n\t}\n'),
  'un objeto de antes del bucle': prueba('\tc := &Cola{}\n\tfor _, n := range []int{1, 2} {\n\t\tc.Mete(n)\n\t\tif c.Largo() != n {\n\t\t\tt.Fatal(n)\n\t\t}\n\t}\n'),
  'un int64 con DeepEqual': prueba('\tfor _, c := range []struct{ s string; n int64 }{{"a", 1}, {"b", 1}} {\n\t\tif !reflect.DeepEqual(Largo(c.s), c.n) {\n\t\t\tt.Fatal()\n\t\t}\n\t}\n'),
  'con else': prueba('\tif Par(2) != true {\n\t\tt.Fatal()\n\t} else if Par(3) != false {\n\t\tt.Fatal()\n\t}\n\tif Par(5) {\n\t\tt.Fatal()\n\t}\n'),
};

void main() {
  _buenas.forEach((nombre, x) => test(nombre, () {
        final l = DesdoblaGo.casos(x.$1);
        expect([for (final c in l) if (c != x.$1) HuecoGo.de(c)!.texto.substring(HuecoGo.de(c)!.a, HuecoGo.de(c)!.b)], x.$2,
            reason: l.join('\n---\n'));
        expect(l.contains(x.$1), x.$3, reason: 'la prueba entera');
      }));
  _enteras.forEach((nombre, x) => test('no se parte: $nombre', () => expect(DesdoblaGo.casos(x), [x])));

  test('el contraste recibe casos de todas las pruebas, no solo de la primera tabla', () {
    final una = _buenas['tabla con nombres']!.$1;
    final l = Contraste.casos('```go\n$una\nfunc TestB(t *testing.T) {\n\tif Par(3) {\n\t\tt.Fatal()\n\t}\n}\n```', 'contraste_test.go', una);
    expect(l, hasLength(4));
    expect(l[1], contains('TestContrasteB'));
  });

  final go = Process.runSync('which', ['go']).exitCode == 0;
  test('con Go: los casos pasan, y fallan si cambia lo que esperan', () async {
    Future<void> corre(List<String> casos, bool pasa) async {
      final dir = Directory.systemTemp.createTempSync('desdobla');
      try {
        File('${dir.path}/go.mod').writeAsStringSync('module x\n\ngo 1.21\n');
        // Un paquete por caso: así se compilan todos de una vez.
        for (final (i, c) in casos.indexed) {
          final d = Directory('${dir.path}/p$i')..createSync();
          File('${d.path}/x.go').writeAsStringSync(_codigo);
          File('${d.path}/x_test.go').writeAsStringSync(c);
        }
        final r = await Process.run('go', ['test', './...'], workingDirectory: dir.path);
        for (final (i, c) in casos.indexed) {
          final l = RegExp('^(ok|FAIL)\\s+x/p$i\\s.*\$', multiLine: true).firstMatch('${r.stdout}');
          expect('${l?[1]}${l![0]!.contains('build failed') ? ' sin compilar' : ''}', pasa ? 'ok' : 'FAIL',
              reason: '$c\n${r.stdout}${r.stderr}');
        }
      } finally {
        dir.deleteSync(recursive: true);
      }
    }

    final todos = [for (final x in _buenas.values) ...DesdoblaGo.casos(x.$1)];
    final rotos = [
      for (final c in todos)
        if (HuecoGo.de(c) case final h?)
          h.texto.replaceRange(h.a, h.b, switch (h.texto.substring(h.a, h.b)) {
            'true' => 'false',
            'false' => 'true',
            final v when v.startsWith('[]') => '[]int{9}',
            _ => '99',
          })
    ];
    await Future.wait([corre(todos, true), corre(rotos, false)]);
  }, skip: go ? false : 'requiere Go', timeout: const Timeout(Duration(minutes: 2)));
}
