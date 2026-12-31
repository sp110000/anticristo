// La hoja de cálculo y el documento. CREAR_SALIDA guarda lo hecho, para abrirlo con otro programa.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lili/services/crear/documento.dart';
import 'package:lili/services/crear/formula.dart';
import 'package:lili/services/crear/hoja.dart';
import 'package:lili/services/crear/libro.dart';

void main() {
  final salida = Platform.environment['CREAR_SALIDA'];
  void guarda(String n, Uint8List b) =>
      salida == null ? null : File('$salida/$n').writeAsBytesSync(b);

  Hoja h(List<List<String>> f) => Hoja('x', f);

  test('una hoja larga con sumas acumuladas y condiciones no se atasca', () {
    final reloj = Stopwatch()..start();
    final hoja = h([
      ['a', 'b', 'c'],
      for (var i = 2; i <= 2000; i++) ['$i', '=SUMA(A\$2:A$i)', '=CONTAR.SI(A\$2:A\$2000; "<$i")']
    ]);
    for (var f = 1; f < 2000; f++) {
      expect(hoja.valor(f, 1), (f + 1) * (f + 2) / 2 - 1);
      expect(hoja.valor(f, 2), f - 1.0);
    }
    // Antes tardaba diez veces más; el margen es para equipos lentos.
    expect(reloj.elapsedMilliseconds, lessThan(20000));
    printOnFailure('${reloj.elapsedMilliseconds} ms');
  });
  String ve(String formula, [List<List<String>> datos = const []]) => h([
        [formula],
        ...datos
      ]).visto(0, 0);

  test('las fórmulas se calculan, en español y en inglés', () {
    final datos = [
      ['10', 'pan', '1'],
      ['20,5', 'sal', '2'],
      ['x', 'pan', '4'],
      ['', '', '']
    ];
    const casos = {
      '=1+2*3': '7', '=(1+2)*3': '9', '=2^3^2': '64', '=-2^2': '4',
      '=10-3-2': '5', '=50%*8': '4', '=1,5*2': '3', //
      '=1.5*2': '3', '=1/0': '#¡DIV/0!', '=A2+A3': '30,5', '=A4+1': '#¡VALOR!',
      '=A5+1': '1', '="a"&"b"&1': 'ab1',
      '=SUMA(A2:A5)': '30,5', '=SUM(A2,5)': '15', '=SUMA(1,5; 2)': '3,5',
      '=promedio(A2:A5)': '15,25', '=CONTAR(A2:B5)': '2',
      '=CONTARA(A2:B5)': '6', '=MAX(A2:A5)-MIN(A2:A5)': '10,5',
      '=SI(A2>5; "sí"; "no")': 'sí', '=IF(B2="PAN",1,2)': '1',
      '=SI(A9=0;1;2)': '1', '=SUMAR.SI(B2:B5; "pan"; C2:C5)': '5',
      '=CONTAR.SI(C2:C5; ">=2")': '2', '=REDONDEAR(1,005; 2)': '1,01',
      '=RAIZ(-1)': '#¡NUM!', '=RAÍZ(9)': '3', '=SI.ERROR(1/0; "nada")': 'nada',
      '=Y(1>0; 2>3)': 'FALSO', '=RESIDUO(-1; 3)': '2',
      '=MEDIANA(A2:A3)': '15,25', '=0,1+0,2': '0,3', '=A1': '#CICLO',
      '=SUMA(A1:A3)': '#CICLO', '=HIPERVINCULO("x")': '#FÓRMULA',
      '=1+': '#FÓRMULA',
      '=REDONDEAR(A2:A3; 1)': '#¡VALOR!',
      '=ABS()': '#¡VALOR!',
      '=SUMA(A2:ZZ999999)': '37,5',
      '=1234567*2': '2.469.134',
      '=A2>A3': 'FALSO', '=CONTAR.SI(B2:B5; "pan")': '2',
    };
    casos.forEach((f, v) => expect(ve(f, datos), v, reason: f));
    expect(ve('=${'(' * 500}1${')' * 500}'), '#FÓRMULA');
  });

  test('los números se leen como se escriben aquí', () {
    const casos = {
      '1.234,50 €': (1234.5, '€'), '1,234.50': (1234.5, ''), '12.5': (12.5, ''),
      '12,5': (12.5, ''), '1.500': (1500.0, ''), //
      '0.125': (.125, ''), r'$ 3': (3.0, r'$'), '-20 %': (-.2, '%'),
      '1.234.567': (1234567.0, ''),
    };
    casos.forEach((s, v) {
      final n = leerNumero(s)!;
      expect(n.valor, closeTo(v.$1, 1e-9), reason: s);
      expect(n.unidad, v.$2, reason: s);
    });
    for (final s in ['007', '28013x', '12/03/2027', '1-2', '', '3 kg']) {
      expect(leerNumero(s), isNull, reason: s);
    }
    expect(escribirNumero(12345.678, unidad: '€'), '12.345,68 €');
  });

  const guion = 'título: Compra\n'
      'columnas: Producto | Precio | Cantidad | Importe = Precio * Cantidad | Con IVA = Importe * 1,21\n'
      'fila: Manzanas | 2,40 € | 3\n'
      'fila: Pan | 1,10 € | 5\n'
      'total: Importe suma\n'
      'total: Con IVA suma\n'
      'total: Precio promedio';

  test('las cuentas por nombre se vuelven fórmulas, y al revés', () {
    final x = Hoja.leer(guion)!;
    expect(x.celdas[1][3], '=B2 * C2');
    expect(x.celdas[2][4], '=D3 * 1,21');
    expect(x.celdas[3], ['Total', '', '', '=SUMA(D2:D3)', '=SUMA(E2:E3)']);
    expect(x.visto(3, 4), '15,37 €');
    expect(x.visto(4, 1), '1,75 €');
    expect(x.guion, guion);
    expect(Hoja.leer(x.guion)!.celdas, x.celdas);
    // Con nombres que se contienen, con todas las celdas escritas y a medias.
    final y = Hoja.leer(
        'columnas: Precio total | Precio | Resto = Precio total - Precio\nfila: 10 | 4 | 99\nfila: 1')!;
    expect(y.celdas[1], ['10', '4', '=A2 - B2']);
    expect(y.visto(2, 2), '1');
    final z = Hoja.leer('columnas: A1 | Qué = foo(A1)\nfila: 2')!;
    expect(z.avisos.single, contains('Qué'));
    expect(Hoja.leer('título: solo'), isNull);
    expect(Hoja.leer('columnas: Ana | Media\nfila: 1 | 86.33')!.avisos.single,
        contains('Media'));
    // Una celda cambiada a mano no se pierde al pedir otro cambio.
    final w = x.escribe(1, 3, '=5');
    expect(w.guion, contains('fila: Manzanas | 2,40 € | 3 | =5'));
    expect(Hoja.leer(w.guion)!.celdas, w.celdas);
  });

  test('añadir y quitar filas y columnas no descoloca las fórmulas', () {
    final x = Hoja.leer(guion)!;
    final mas = x.conFila(3).escribe(3, 1, '10 €').escribe(3, 2, '1');
    expect(mas.celdas[3][3], '=B4 * C4');
    expect(mas.celdas[4][3], '=SUMA(D2:D4)');
    expect(mas.visto(4, 3), '22,70 €');
    expect(mas.sinFila(3).celdas, x.celdas);
    expect(x.sinFila(1).celdas[1][3], '=B2 * C2');
    expect(x.sinFila(1).celdas[2][3], '=SUMA(D2:D2)');
    expect(x.conColumna(1).celdas[1][4], '=C2 * D2');
    expect(x.conColumna(1).sinColumna(1).celdas, x.celdas);
    expect(x.sinColumna(1).visto(1, 2), '#¡REF!');
    final y = h([
      ['a', 'b'],
      ['1', r'=A2*$A$2'],
      ['2', ''],
      ['3', '']
    ]).copiaAbajo(1, 1);
    expect(y.celdas[3][1], r'=A4 * $A$2');
    expect(y.escribe(9, 3, 'x').filas, 10);
  });

  test('una cadena de miles de celdas no agota la pila', () {
    final x = h([
      ['0'],
      for (var i = 1; i < 1999; i++) ['=A$i+1']
    ]);
    for (var f = 0; f < x.filas; f++) {
      x.valor(f, 0);
    }
    expect(x.visto(1998, 0), '1998');
    final alReves = h([
      for (var i = 2; i < 1999; i++) ['=A$i+1'],
      ['0']
    ]);
    expect(alReves.visto(0, 0), isNotEmpty);
  });

  test('una hoja guardada se vuelve a abrir igual', () {
    final x = Hoja.leer('$guion\nfila: "raro" & <b> | 20 % | 0,3 | ')!;
    final l = Libro([x]);
    guarda('x.xlsx', l.xlsx());
    guarda('x.csv', l.csv());
    final y = Libro.abrir(l.xlsx(), 'Compra').hoja;
    expect([
      for (var f = 0; f < x.filas; f++)
        [for (var c = 0; c < x.columnas; c++) y.visto(f, c)]
    ], [
      for (var f = 0; f < x.filas; f++)
        [for (var c = 0; c < x.columnas; c++) x.visto(f, c)]
    ]);
    expect(y.celdas[1][3], '=B2 * C2');
  });

  const texto =
      '# Contrato de *prueba*\n\nHola **Ana** & <Luis>, 2 * 3 * 4.\n\n## Puntos\n\n- Uno\n- Dos\n\n1. Primero\n2. Segundo\n\n'
      'Entre medias.\n\n1. Otra vez uno\n\n| Cosa | Precio |\n|---|---|\n| Pan \\| sal | 2 |';

  test('el documento se lee y se escribe igual, y va y vuelve en DOCX', () {
    final d = Documento.leer(texto)!;
    expect(d.guion, texto);
    expect(d.titulo, 'Contrato de prueba');
    expect(d.parrafos.last.filas.last, ['Pan | sal', '2']);
    guarda('x.docx', d.docx());
    final v = Documento.abrir(d.docx(), 'Contrato');
    // Título aparte, donde la cursiva no se guarda, vuelve todo: negrita, listas y tabla.
    expect(v.guion, texto.replaceFirst('*prueba*', 'prueba'));
    expect(v.titulo, 'Contrato');
    expect(Documento.leer('Aquí tienes el documento:\n# T\nuno\ndos')!.guion,
        '# T\n\nuno\n\ndos');
    expect(Documento.leer('\n'), isNull);
    expect(
        [for (final t in Parrafo.trozos('a **b** *c*', marcas: true)) t.t]
            .join(),
        'a **b** *c*');
  });
}
