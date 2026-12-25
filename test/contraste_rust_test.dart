// El comprobador en Rust, con cargo de verdad y un modelo de guion.
import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/contraste.dart';
import 'package:vierordt/services/code/repository.dart';
import 'package:vierordt/services/code/mutantes.dart';
import 'package:vierordt/services/code/tarea_code.dart';

const _f = '```';
String _rs(String c) => '${_f}rust\n$c\n$_f\n';
String _lib(String meter, String cima) => 'pub struct Pila {\n    datos: Vec<i32>,\n}\n\nimpl Pila {\n'
    '    pub fn nueva() -> Self {\n        Pila { datos: Vec::new() }\n    }\n\n'
    '    pub fn meter(&mut self, v: i32) {\n        self.datos.$meter;\n    }\n\n'
    '    pub fn sacar(&mut self) -> Option<i32> {\n        self.datos.pop()\n    }\n\n'
    '    pub fn cima(&self) -> Option<i32> {\n        self.datos.$cima().copied()\n    }\n}\n';
String _caso(String nombre, String cuerpo) =>
    _rs('use pila::Pila;\n\n#[test]\nfn $nombre() {\n    let mut p = Pila::nueva();\n$cuerpo}');

void main() {
  const ruta = 'tests/contraste_pila.rs';
  const caso = 'use pila::Pila;\n\n#[test]\nfn a() {\n    let mut p = Pila::nueva();\n'
      '    p.meter(3);\n    assert_eq!(p.sacar(), Some(3));\n}\n';

  test('separa los casos, el valor esperado y los números', () {
    final c = Contraste.casos(_rs('$caso\n#[test]\nfn b() {\n    assert_eq!(1, 1);\n}'), ruta, caso);
    expect(c, hasLength(2));
    expect(c.last, startsWith('use pila::Pila;'));
    final h = Contraste.huecoEsperado(caso, ruta)!;
    expect(h.$2, 'Some(3)');
    expect(Contraste.sonda(h, ruta), contains('panic!("\\n  left: {:?}", p.sacar());'));
    expect(Contraste.numeros(caso, ruta).map((n) => n.sitio), ['meter#0']);
    expect(Contraste.obtenido('assertion failed\n  left: Some(1)\n right: Some(2)'), 'Some(1)');
    expect(Contraste.malEscrito('error: could not compile `pila`'), isTrue);
  });

  test('cambios que en Rust compilan', () {
    final m = Mutantes.de(_lib('push(v)', 'last'), _lib('insert(0, v)', 'first'), 'src/lib.rs');
    expect(m.any((x) => !x.contains('push')), isTrue);
    expect(m.any((x) => x.contains('.first()')), isTrue);
  });

  test('contar lo que pasa no es pedir nada; una función con su verbo, sí', () {
    List<String> r(String t) => Contraste.requisitos(t);
    expect(r('La pila devuelve los elementos en el orden equivocado. El último en entrar debe ser el '
        'primero en salir y cima() devuelve ese mismo elemento sin sacarlo.'),
        ['El último en entrar debe ser el primero en salir', 'cima() devuelve ese mismo elemento sin sacarlo']);
    expect(r('El total es incorrecto'), hasLength(1), reason: 'si no hay más, es lo que se pide');
    expect(r('Con cantidades negativas el total es incorrecto. Suma el IVA.'), hasLength(2));
    expect(r("Forman un rango: '1-2'."), hasLength(1));
  });

  group('con cargo', () {
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('rust');
      void pon(String n, String t) => (File('${dir.path}/$n')..parent.createSync(recursive: true)).writeAsStringSync(t);
      pon('Cargo.toml', '[package]\nname = "pila"\nversion = "0.1.0"\nedition = "2021"\n');
      pon('src/lib.rs', _lib('insert(0, v)', 'first'));
      pon('tests/pila.rs', 'use pila::Pila;\n\n#[test]\nfn orden() {\n    let mut p = Pila::nueva();\n    p.meter(1);\n'
          '    p.meter(2);\n    assert_eq!(p.sacar(), Some(2));\n    assert_eq!(p.sacar(), Some(1));\n}\n');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    Future<(ResultadoTarea, List<String>)> correr(String arreglo) async {
      final log = <String>[];
      final guion = {
        Contraste.sistema: [
          _caso('orden', '    p.meter(5);\n    p.meter(8);\n    assert_eq!(p.sacar(), Some(8));\n'),
          _caso('cima', '    p.meter(4);\n    p.meter(9);\n    assert_eq!(p.cima(), Some(9));\n'),
        ],
        // Cada uno olvida solo lo suyo: el primero saca al revés, pero su cima() es la buena.
        Contraste.sistemaOlvido: [_rs(_lib('insert(0, v)', 'first')), _rs(_lib('push(v)', 'first'))],
      };
      final acciones = ['plan', '{"tool":"write","file":"src/lib.rs"}\n${_rs(arreglo)}'];
      final r = await TareaCode(await LocalRepo.open(dir.path), const ContextPolicy(8192),
          (s, x, {maxTokens, temperatura}) async {
        final papel = guion[s];
        if (papel != null && papel.isNotEmpty) return papel.removeAt(0);
        if (s == Contraste.sistemaCuenta) {
          // Lo último que entró: así cuenta quien entiende el encargo.
          final n = RegExp(r'meter\((-?\d+)\)').allMatches(x.split('Caso con un hueco').last).last[1];
          return 'VALOR: Some($n)';
        }
        return papel != null ? '' : acciones.isEmpty ? '{"final":"hecho"}' : acciones.removeAt(0);
      }, log.add, () => false).ejecutar(
          'La pila devuelve los elementos en el orden equivocado. El último en entrar debe ser el '
          'primero en salir y cima() devuelve ese mismo elemento sin sacarlo.', ModoCode.programar);
      return (r, log);
    }

    test('el arreglo correcto queda verificado', () async {
      final (r, log) = await correr(_lib('push(v)', 'last'));
      expect(r.verificado, isTrue, reason: [...log, ...r.evidencia].join('\n'));
    });

    test('uno que deja mal cima(), no', () async {
      final (r, log) = await correr(_lib('push(v)', 'first'));
      expect(r.verificado, isFalse, reason: log.join('\n'));
    });
  }, skip: Process.runSync('which', ['cargo']).exitCode == 0 ? false : 'sin cargo',
      timeout: const Timeout(Duration(minutes: 5)));
}
