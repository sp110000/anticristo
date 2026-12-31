// Una hoja con todas sus filas y columnas, y columnas y filas enteras.
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lili/services/documentos/lector_office.dart';
import 'package:lili/services/crear/formula.dart';
import 'package:lili/services/crear/hoja.dart';
import 'package:lili/services/crear/libro.dart';
import 'package:lili/services/crear/pinta_hoja.dart';

const _f = maxFilasHoja - 1, _c = maxColumnasHoja - 1;
const _rojo = FormatoCelda(fondo: 0xFF0000), _azul = FormatoCelda(fondo: 0x0000FF);

/// Cada paso, con su tiempo si se pide (`HOJA_TIEMPOS=1`).
T _mide<T>(String que, T Function() f) {
  final s = Stopwatch()..start();
  final r = f();
  if (Platform.environment['HOJA_TIEMPOS'] != null) {
    // ignore: avoid_print
    print('${que.padRight(34)} ${s.elapsedMilliseconds} ms · ${ProcessInfo.currentRss >> 20} MB');
  }
  return r;
}

Libro _vuelve(Libro l) => Libro.abrir(l.xlsx(), 'x');

void main() {
  test('se escribe en la última celda, y lo demás sigue vacío', () {
    expect((letraColumna(_c), maxFilasHoja), ('IV', 20000));
    var h = Hoja.vacia().escribe(_f, _c, '7').escribe(0, 0, '=IV20000*2').escribe(15000, 9, 'aquí');
    expect((h.filas, h.columnas, h.valor(0, 0)), (maxFilasHoja, maxColumnasHoja, 14.0));
    expect(h.celdas.cuantas, 3);
    // Lo que se sale no es una celda.
    expect(Nodo.lee('=XFE1'), isNull);
    expect(Nodo.lee('=A1048577'), isNull);
    // Con dos esquinas no hay miles de páginas en blanco.
    expect(PintaHoja.paginas(h), hasLength(3));
    final y = _vuelve(Libro([h])).hoja;
    expect([y.texto(0, 0), y.texto(_f, _c), y.texto(15000, 9)], ['=IV20000 * 2', '7', 'aquí']);
    // Poner una fila tiraría lo de la última: no se hace.
    expect(h.pone(true, 0), same(h));
    h = h.quita(true, _f).quita(false, 9);
    expect((h.filas, h.valor(0, 0)), (1, ErrorHoja.ref));
  });

  test('columnas y filas enteras en las fórmulas', () {
    final h = Hoja('x', [
      ['1', 'a', '=SUMA(A:A)', '=CONTAR.BLANCO(B:B)'],
      ['2', 'b', '=SUMA(2:3)-SUMA(C2:IV2)', r'=CONTAR.SI(A:A;"<>2")'],
      ['3', 'a', '=SUMAR.SI(B:B;"a";A:A)', '=BUSCARV("b";B:D;1;FALSO)'],
      ['', '', '=SUMAR.SI(B:B;"";A:A)', '=FILAS(A:A)*COLUMNAS(1:1)'],
    ].map((f) => [f[0], f[1], '', '', '', ...f.skip(2)]).toList());
    Object? v(int f, int c) => Hoja('y', [
          for (var i = 0; i < 4; i++) [h.texto(i, 0), h.texto(i, 1), '', '', '', if (i == f) h.texto(i, c)]
        ]).valor(f, 5);
    expect([v(0, 5), v(0, 6), v(2, 5), v(3, 5)], [6.0, maxFilasHoja - 3.0, 4.0, 0.0]);
    expect([v(1, 6), v(2, 6), v(3, 6)], [maxFilasHoja - 1.0, 'b', maxFilasHoja * 256.0]);
    // Para compararlo con otro programa.
    if (Platform.environment['CREAR_SALIDA'] case final s?) {
      var g = Hoja('Datos', [
        for (var i = 0; i < 4; i++) [h.texto(i, 0), h.texto(i, 1)]
      ]).formatea(const Zona(0, 1, _f, 1), (_) => _rojo).formatea(const Zona(1, 0, 1, _c), (_) => _azul);
      g = g.escribe(_f, _c, '7').con(altos: g.altos.pon(5, 9, 60), anchos: g.anchos.pon(3, _c, 50));
      final otra = Hoja('Cuentas', [
        for (final t in const ['SUMA(Datos!A:A)', 'CONTAR.BLANCO(Datos!B:B)', 'CONTAR.SI(Datos!A:A;"<>2")', 'SUMAR.SI(Datos!B:B;"a";Datos!A:A)', 'SUMA(Datos!2:3)', 'Datos!IV20000*2', 'BUSCARV(2;Datos!A:B;2;FALSO)', 'FILAS(Datos!A:A)', 'CONTAR.SI.CONJUNTO(Datos!A:A;"";Datos!B:B;"")', 'COINCIDIR("b";Datos!B:B;0)', 'SUMAPRODUCTO(Datos!A1:A9;Datos!A1:A9)', 'CONTARA(Datos!A:IV)']) ['=$t']
      ]);
      File('$s/grande.xlsx').writeAsBytesSync(Libro([g, otra]).xlsx());
    }
    // Se escriben como se leen, y poner filas no las rompe.
    for (final t in ['=SUMA(A:C)', r'=SUMA($A:B)', '=SUMA(2:5)', "=SUMA('Otra hoja'!A:A)"]) {
      expect(Hoja.limpia(t), t);
      expect(Nodo.lee(Nodo.lee(t)!.escrita(ingles: true), ingles: true)!.escrita(ingles: false), t.substring(1));
    }
    expect(Hoja.mueve('=SUMA(A:A)', true, 0, 5), '=SUMA(A:A)');
    expect(Hoja.mueve('=SUMA(A:B)', false, 0, 1), '=SUMA(B:C)');
    expect(Hoja.lleva('=SUMA(A:A)', 3, 2), '=SUMA(C:C)');
    // Un archivo cita hasta su última fila: es la columna entera. Fuera de la hoja no hay nada.
    expect(Hoja.limpia(r'=SUMA(A1:A1048576)+SUMA($B$2:$XFD$3)+SUMA(A2:XFD2)'), r'=SUMA(A:A) + SUMA($B$2:$XFD$3) + SUMA(2:2)');
    expect(Zona.lee('B1:B1048576'), const Zona(0, 1, _f, 1));
    expect(Zona.lee('C5:XFD1048576'), const Zona(4, 2, _f, _c));
    expect((Zona.lee('A20001'), Hoja('x', [['=XFD1048576']]).valor(0, 0)), (null, 0.0));
    expect(Hoja.lleva('=A20000', 1, 0), '=#¡REF!');
    expect((Zona.lee('B:C')!.nombre, Zona.lee('3:5')!.nombre), ('B:C', '3:5'));
  });

  test('formato, tamaño y listas de columnas, filas y hoja enteras, también en el archivo', () {
    var h = Hoja('x', [
      ['a', 'b', 'c'],
      ['1', '2', '3'],
    ])
        .formatea(const Zona(0, 1, _f, 1), (_) => _rojo)
        .formatea(const Zona(1, 0, 1, _c), (_) => _azul)
        .formatea(const Zona.celda(15000, 5), (_) => _rojo);
    h = h.con(
        listas: h.listas.cambia(const Zona(0, 2, _f, 2), (_) => ['sí', 'no']),
        anchos: h.anchos.pon(0, _c, 60),
        altos: h.altos.pon(10, 18000, 40),
        filasOcultas: h.filasOcultas.pon(20, 29, true));
    void mira(Hoja x) {
      expect([x.formato(0, 1), x.formato(_f, 1), x.formato(1, 1), x.formato(1, _c)], [_rojo, _rojo, _azul, _azul]);
      expect([x.formato(0, 0), x.formato(15000, 5), x.formato(15001, 5)], [FormatoCelda.liso, _rojo, FormatoCelda.liso]);
      expect(x.listas.en(18000, 2), ['sí', 'no']);
      expect(x.anchoDe(_c), closeTo(60, 1));
      expect((x.altoDe(15000), x.altoDe(18001)), (40.0, 28.0));
      expect((x.seVe(20), x.seVe(30)), (false, true));
      final s = x.sitiosFilas;
      expect(s.inicio(19001), (19001 - 17991) * 28 + (17991 - 10) * 40.0);
      for (final i in [0, 9, 19, 30, 17999, 18001, _f]) {
        expect(s.en(s.inicio(i) + 1), i);
      }
      expect((s.otra(19, 1), s.otra(30, -1), s.otra(_f, 1)), (30, 19, _f));
    }

    mira(h);
    final bytes = Libro([h.con(altos: h.altos.pon(10, 18000, null).pon(10, 2000, 40))]).xlsx();
    expect(bytes.length, lessThan(60000));
    final y = Libro.abrir(bytes, 'x').hoja;
    expect([y.formato(_f, 1), y.formato(1, _c), y.formato(1, 1), y.listas.en(_f, 2)], [_rojo, _azul, _azul, ['sí', 'no']]);
    expect(y.anchos.uniforme, isTrue);
    expect((y.altoDe(2000), y.altoDe(2001), y.seVe(25)), (40.0, 28.0, false));
    // Toda la hoja: la base del archivo, no un millón de filas.
    final t = Hoja('t', [['1']])
        .formatea(Zona.toda, (_) => _azul)
        .con(altos: h.altos.pon(0, _f, 50));
    final z = _vuelve(Libro([t])).hoja;
    expect((z.formato(_f, _c), z.altoDe(_f), z.altos.uniforme), (_azul, 50.0, true));
    // Poner y quitar líneas lo mueve todo a la vez.
    final p = h.pone(true, 1, 2).pone(false, 0);
    expect([p.formato(3, 2), p.formato(0, 2), p.formato(15002, 6), p.formato(1, 1)], [_azul, _rojo, _rojo, FormatoCelda.liso]);
    expect([p.seVe(21), p.seVe(22), p.listas.en(5, 3)], [true, false, ['sí', 'no']]);
    final q = p.quita(true, 1, 2).quita(false, 0);
    expect(q.formatos, h.formatos);
    expect(q.altoDe(18000), 40);
  });

  test('copiar y pegar columnas enteras', () {
    final h = Hoja('x', [
      ['1', '=A1*2'],
      ['2', '=A2*2'],
    ]).formatea(const Zona(0, 1, _f, 1), (_) => _rojo);
    final r = h.pega(h.recorta(const Zona(0, 0, _f, 1)), const Zona.celda(0, 3));
    expect(r.celdas.tabla.last, ['2', '=A2*2', '', '2', '=D2 * 2']);
    expect(r.formato(_f, 4), _rojo);
    expect(h.recorta(const Zona(0, 0, _f, 0)).texto, '1\n2');
    // Una fila entera, girada, no pasa de la última columna.
    expect(Hoja.alPegar(h.recorta(const Zona.celda(0, 0)), const Zona(0, 5, _f, 5)), maxFilasHoja);
    expect(h.une(const Zona(5, 0, 5, _c)).unionDe(5, 200), const Zona(5, 0, 5, _c));
  });

  test('archivos que llegan más allá de la hoja', () {
    Uint8List xlsx(String hoja) {
      final z = Archive();
      void pon(String n, String t) => z.addFile(ArchiveFile.string(n, t));
      const r = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships', m = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
      pon('xl/workbook.xml', '<workbook xmlns="$m" xmlns:r="$r"><sheets><sheet name="D" sheetId="1" r:id="r1"/></sheets></workbook>');
      pon('xl/_rels/workbook.xml.rels',
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="r1" Type="$r/worksheet" Target="worksheets/sheet1.xml"/></Relationships>');
      pon('xl/worksheets/sheet1.xml', '<worksheet xmlns="$m">$hoja</worksheet>');
      return Uint8List.fromList(ZipEncoder().encode(z));
    }

    // Lo vacío de más allá no estorba, y lo que abarca hasta el final sigue abarcándolo.
    final h = Libro.abrir(
            xlsx('<cols><col min="3" max="16384" width="20" customWidth="1"/></cols><sheetData>'
                '<row r="1"><c r="A1"><v>4</v></c><c r="B1"><f>SUM(A1:A1048576)</f><v>4</v></c></row>'
                '<row r="1048576"><c r="XFD1048576" s="0"/></row></sheetData><mergeCells count="1"><mergeCell ref="A3:XFD3"/></mergeCells>'
                '<dataValidations count="1"><dataValidation type="list" sqref="A2:A1048576"><formula1>"sí,no"</formula1></dataValidation></dataValidations>'),
            'x')
        .hoja;
    expect((h.filas, h.valor(0, 1)), (1, 4.0));
    expect(h.anchos[_c], isNotNull);
    expect(h.listas.en(_f, 0), ['sí', 'no']);
    expect(h.unionDe(2, 9), const Zona(2, 0, 2, _c));
    // Con datos más allá se dice, en vez de abrirla sin ellos.
    expect(() => Libro.abrir(xlsx('<sheetData><row r="20001"><c r="A20001"><v>1</v></c></row></sheetData>'), 'x'),
        throwsA(isA<DocumentoIlegible>().having((e) => e.toString(), 'aviso', contains('20000 filas y 256'))));
  });

  test('todas las filas: abrir, sumar, escribir, ordenar y guardar', () {
    final h = _mide('hacer', () => Hoja('Datos', [
          ['n', 'texto', 'valor'],
          for (var i = 1; i < 19990; i++) ['$i', 'fila $i', '${i % 1000},5'],
        ]));
    var x = _mide('escribir', () => h.escribe(0, 4, '=SUMA(A:A)').escribe(1, 4, '=CONTAR.SI(C:C;">900")'));
    expect(_mide('primera suma', () => x.valor(0, 4)), 199790055.0);
    expect(_mide('primer contar', () => x.valor(1, 4)), 1990.0);
    x = _mide('escribir otra vez', () => x.escribe(500, 0, '0'));
    expect(_mide('suma otra vez', () => x.valor(0, 4)), 199790055.0 - 500);
    _mide('sitios y letra', () => x.formatea(const Zona(0, 1, _f, 1), (f) => f.con(ajusta: true)).sitiosFilas.total);
    final p = _mide('poner una fila', () => x.pone(true, 10));
    expect(p.texto(999, 0), '998');
    final o = _mide('ordenar', () => x.ordena(const Zona(0, 0, 19989, 2), [(0, false)]));
    expect(o.texto(1, 0), '19989');
    final b = _mide('guardar', () => Libro([x]).xlsx());
    final y = _mide('abrir', () => Libro.abrir(b, 'x').hoja);
    expect((y.filas, y.texto(19989, 1), y.valor(1, 4)), (19990, 'fila 19989', 1990.0));
    final c = _mide('guardar csv', () => Uint8List.fromList(Libro([x]).csv()));
    expect(_mide('abrir csv', () => Libro.deCsv(c, 'x').hoja.filas), 19990);
    // Llena, no cabe otra fila: no se pierde la última.
    final llena = h.escribe(_f, 0, 'fin');
    expect(llena.pone(true, 10).texto(_f, 0), 'fin');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
