// Lo que hace una hoja de cálculo completa: funciones, fechas, varias hojas, formato,
// ordenar, filtrar, rellenar, gráficos, y que todo vuelva igual del archivo.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lili/services/crear/estilo.dart';
import 'package:lili/services/crear/formato_numero.dart';
import 'package:lili/services/crear/formula.dart';
import 'package:lili/services/crear/funciones.dart';
import 'package:lili/services/crear/grafico.dart';
import 'package:lili/services/crear/hoja.dart';
import 'package:lili/services/crear/libro.dart';

void main() {
  const datos = [
    ['Nombre', 'Zona', 'Ventas', 'Fecha'],
    ['Ana', 'Norte', '100', '15/01/2026'],
    ['Luis', 'Sur', '250,5', '31/01/2026'],
    ['Eva', 'Norte', '75', '02/03/2026'],
    ['Pau', 'Este', '300', '29/12/2025'],
  ];
  Hoja h([List<List<String>> d = datos]) => Hoja('Datos', d);
  String ve(String f) => h([...datos, [f]]).visto(5, 0);

  test('las funciones nuevas dan lo que tienen que dar', () {
    const casos = {
      '=BUSCARV("Eva"; A2:C5; 3; FALSO)': '75',
      '=BUSCARV("Zoe"; A2:C5; 3; FALSO)': '#N/D',
      '=BUSCARX("Luis"; A2:A5; C2:C5)': '250,5',
      '=BUSCARX("Zoe"; A2:A5; C2:C5; "nadie")': 'nadie',
      '=INDICE(A2:C5; COINCIDIR("Pau"; A2:A5; 0); 2)': 'Este',
      '=BUSCARH("Ventas"; A1:D5; 2; 0)': '100',
      '=SUMAR.SI.CONJUNTO(C2:C5; B2:B5; "Norte"; C2:C5; ">80")': '100',
      '=CONTAR.SI.CONJUNTO(B2:B5; "Norte"; C2:C5; "<80")': '1',
      '=PROMEDIO.SI(B2:B5; "Norte"; C2:C5)': '87,5',
      '=MAX.SI.CONJUNTO(C2:C5; B2:B5; "Norte")': '100',
      '=CONTAR.SI(A2:A5; "*a*")': '3',
      '=SUMAPRODUCTO(C2:C3; C2:C3)': '72.750,25',
      '=K.ESIMO.MAYOR(C2:C5; 2)': '250,5',
      '=JERARQUIA(75; C2:C5)': '4',
      '=REDONDEAR(DESVEST(C2:C5); 2)': '110,74',
      '=CUARTIL(C2:C5; 1)': '93,75',
      '=REDONDEAR.MAS(2,1; 0)': '3',
      '=MULTIPLO.SUPERIOR(7; 5)': '10',
      '=M.C.D(12; 18)': '6',
      // La coma entre dos cifras es decimal, salvo que en la fórmula ya separe.
      '=ABS(-2,5)': '2,5',
      '=REDONDEAR(2,5)': '3',
      '=ROUND(2,5)': '2',
      '=SUMA(1,2,3)': '6',
      '=SUMA(C2,5)': '105',
      '=HALLAR("b?a"; "abcabca")': '2',
      '=HALLAR("~?"; "ab?")': '3',
      '=1="1"': 'FALSO',
      '=Z9=0': 'VERDADERO',
      '=Z9=""': 'VERDADERO',
      '=DIAS.LAB(FECHA(2026;1;1); FECHA(2026;1;31); FECHA(2026;1;6))': '21',
      '=NUMERO.ROMANO(2026)': 'MMXXVI',
      '=IZQUIERDA(A2; 2) & DERECHA(A2; 1)': 'Ana',
      '=EXTRAE("abcdef"; 2; 3)': 'bcd',
      '=NOMPROPIO("maría josé")': 'María José',
      '=SUSTITUIR("a-b-c"; "-"; "+"; 2)': 'a-b+c',
      '=HALLAR("B"; "abc")': '2',
      '=UNIRCADENAS(", "; 1; A2:A3)': 'Ana, Luis',
      '=TEXTO(1234,5; "#.##0,00")': '1.234,50',
      '=TEXTO(D2; "dd/mm/aaaa")': '15/01/2026',
      '=SI.CONJUNTO(C2>200; "alto"; C2>50; "medio")': 'medio',
      '=CAMBIAR(B2; "Sur"; 1; "Norte"; 2; 0)': '2',
      '=SI.ND(BUSCARV("x"; A2:B5; 2; 0); "no")': 'no',
      '=ESBLANCO(F9)': 'VERDADERO',
      '=FILA()': '6',
      '=FILAS(A1:A5)': '5',
      '=ELEGIR(2; "a"; "b")': 'b',
      // Fechas
      '=D2+30': '14/02/2026',
      '=D3-D2': '16',
      '=AÑO(D2)': '2026',
      '=MES(D4)': '3',
      '=DIASEM(D2; 2)': '4',
      '=FECHA(2026; 2; 31)': '03/03/2026',
      '=FIN.MES(D2; 1)': '28/02/2026',
      '=FECHA.MES(D3; 1)': '28/02/2026',
      '=SIFECHA(D5; D4; "m")': '2',
      '=DIAS.LAB(D2; D3)': '12',
      '=DIA.LAB(D3; 1)': '02/02/2026',
      '=ISO.NUM.DE.SEMANA(D5)': '1',
      '=MAX(D2:D5)': '02/03/2026',
      // Dinero: una hipoteca de 100.000 al 3 % a 20 años.
      '=REDONDEAR(PAGO(0,03/12; 240; 100000); 2)': '-554,6',
      '=REDONDEAR(NPER(0,03/12; -554,6; 100000); 0)': '240',
      '=REDONDEAR(TASA(240; -554,6; 100000)*12; 4)': '0,03',
      '=REDONDEAR(VF(0,05; 10; -100); 2)': '1257,79',
    };
    casos.forEach((f, v) {
      expect(ve(f), v, reason: f);
    });
    expect(h([['-100'], ['60'], ['60'], ['=TIR(A1:A3)']]).valor(3, 0), closeTo(.1307, 1e-4));
  });

  test('todas las funciones del buscador se leen y se escriben en los dos idiomas', () {
    for (final e in funciones.entries) {
      final arg = List.filled(e.value.min, 'A1').join(';');
      final n = Nodo.lee('${e.value.es}($arg)');
      expect(n, isNotNull, reason: e.value.es);
      expect(Nodo.lee(n!.escrita(ingles: true))!.escrita(ingles: false), n.escrita(ingles: false));
      // Ninguna se cae con lo que sea que haya en la celda.
      for (final v in ['', 'x', '-3', '1e99', '0']) {
        h([[v], ['=${e.value.es}($arg)']]).visto(1, 0);
      }
      expect(h([['5'], ['=${e.value.es}($arg)']]).visto(1, 0), isNot('#FÓRMULA'), reason: e.key);
    }
  });

  test('los formatos de número se ven como en cualquier hoja', () {
    const casos = [
      (1234.5, '#,##0.00', '1.234,50'), (-1234.5, '#,##0.00;[Red](#,##0.00)', '(1.234,50)'),
      (.256, '0%', '26%'), (.256, '0.0%', '25,6%'), (1234.5, r'#,##0.00\ "€"', '1.234,50 €'),
      (1234.5, r'#,##0.00\ [$€-C0A]', '1.234,50 €'), (7.0, '000', '007'), (1.5, '0.##', '1,5'),
      (1500000.0, '0.0,,"M"', '1,5M'), (46037.0, 'dddd, d "de" mmmm "de" yyyy', 'jueves, 15 de enero de 2026'),
      (1.26, '[h]:mm', '30:14'), (.604166667, 'h:mm AM/PM', '2:30 p. m.'), (12345.0, '0.00E+00', '1,23E+04'),
      (0.0, '#,##0;-#,##0;"-"', '-'), (-.001, '0.00', '0,00'),
    ];
    for (final (v, c, s) in casos) {
      expect(conFormato(v, c), s, reason: c);
    }
    expect(conDecimales('#,##0.00 "€"', 1), '#,##0.000 "€"');
    expect(conDecimales('0.0%', -1), '0%');
    expect(leerFecha('31/02/2026'), isNull);
  });

  test('rellenar sigue la serie', () {
    final x = h([
      ['1', 'lunes', '01/01/2026', 'Sala 1', 'Ene', '=A1*2', '5'],
      ['3', '', '', '', '', '', '5'],
    ]);
    final y = x
        .rellena(const Zona(0, 0, 1, 0), const Zona(0, 0, 4, 0))
        .rellena(const Zona(0, 1, 0, 5), const Zona(0, 1, 4, 5));
    expect([for (var f = 0; f < 5; f++) y.celdas.tabla[f][0]], ['1', '3', '5', '7', '9']);
    expect(y.celdas.tabla[4].sublist(1, 6), ['viernes', '05/01/2026', 'Sala 5', 'May', '=A5 * 2']);
    expect(x.rellena(const Zona(0, 0, 0, 0), const Zona(0, 0, 0, 2)).celdas.tabla[0].take(3), ['1', '1', '1']);
  });

  test('ordenar, quitar repetidas, filtrar y copiar', () {
    final x = h([
      ['n', 'v', 'doble'],
      ['b', '2', '=B2*2'],
      ['', '', ''],
      ['a', '10', '=B4*2'],
      ['b', '2', '=B5*2'],
    ]).formatea(const Zona.celda(3, 0), (f) => f.con(fondo: 0xFF0000));
    final o = x.ordena(const Zona(0, 0, 4, 2), [(1, false)]);
    expect([for (final f in o.celdas.tabla) f.join('|')], ['n|v|doble', 'a|10|=B2 * 2', 'b|2|=B3 * 2', 'b|2|=B4 * 2']);
    expect(o.formato(1, 0).fondo, 0xFF0000);
    expect(o.sinRepetidas(const Zona(0, 0, 4, 2)).filas, 3);
    final f = x.con(filtro: const Zona(0, 0, 4, 2), filtrados: {0: {'b', ''}});
    expect([for (var i = 0; i < 4; i++) if (f.seVe(i)) i], [0, 3]);
    expect(f.recorta(const Zona(0, 0, 4, 1)).texto, 'n\tv\na\t10');
    final p = x.pega(x.recorta(const Zona(1, 1, 1, 2)), const Zona.celda(5, 3));
    expect(p.celdas.tabla[5][4], '=D6 * 2');
    expect(x.pega(x.recorta(const Zona(1, 2, 1, 2)), const Zona.celda(6, 0), que: 'valores').celdas.tabla[6][0], '4');
    expect(x.pega(x.recorta(const Zona(0, 0, 1, 1)), const Zona.celda(6, 0), gira: true).celdas.tabla[7], ['v', '2', '']);
    expect(x.pegaTexto('1\t2\n3\t4\n', 0, 0).celdas.tabla[1].take(2), ['3', '4']);
  });

  test('varias hojas: se citan, se renombran y al poner filas todo la sigue', () {
    var l = Libro([
      h(),
      Hoja('Mi resumen', [['=SUMA(Datos!C2:C5)', '=Datos!A2'], ["='Mi resumen'!A1+1"]])
    ], actual: 1);
    expect(l.hoja.visto(0, 0), '725,5');
    expect(l.hoja.visto(1, 0), '726,5');
    l = l.ver(0).lineas(true, 1, 2).ver(1);
    expect(l.hoja.celdas.tabla[0], ['=SUMA(Datos!C4:C7)', '=Datos!A4']);
    expect(l.hoja.visto(0, 1), 'Ana');
    l = l.ver(0).renombra('Ventas 2026');
    expect(l.hojas[1].celdas.tabla[0][1], "='Ventas 2026'!A4");
    expect(l.hojas[1].visto(0, 0), '725,5');
    expect(l.quita().hoja.visto(0, 0), '#¡REF!');
    final v = Libro.abrir(l.xlsx(), 'x');
    expect(v.hojas.map((x) => x.titulo), ['Ventas 2026', 'Mi resumen']);
    expect(v.hojas[1].visto(0, 0), '725,5');
    final r = l.reemplaza('norte', 'Oeste', soloHoja: false);
    expect(r.cuantas, 2);
    expect(r.libro.hojas[0].celdas.tabla[3][1], 'Oeste');
  });

  test('quitar varias filas ajusta uniones, formatos, filtro y rangos', () {
    final x = h()
        .formatea(const Zona.celda(4, 0), (f) => f.con(fondo: 1))
        .une(const Zona(2, 0, 4, 1))
        .con(filasFijas: 1, condiciones: const [Condicion(Zona(1, 2, 4, 2), Regla.mayor, '90', '', 0xFFCC80)])
        .quita(true, 1, 2);
    expect(x.filas, 3);
    expect(x.uniones, [const Zona(1, 0, 2, 1)]);
    expect(x.formato(2, 0).fondo, 1);
    expect(x.condiciones.single.zona, const Zona(1, 2, 2, 2));
    expect(x.pintado(2, 2).fondo, 0xFFCC80);
    expect(x.pintado(1, 2).fondo, isNull);
    expect(x.filasFijas, 1);
  });

  test('todo vuelve igual del archivo', () {
    const azul = FormatoCelda(
        letra: Letra(negrita: true, cursiva: true, subrayado: true, tachado: true, color: 0x1565C0, familia: 'Arial', cuerpo: 16),
        fondo: 0xFFF3E0, alinea: Alinea.centro, vertical: 0, ajusta: true, numero: '#,##0.00 "€"', bordes: 15, grosor: 2, colorBorde: 0xC62828);
    final x = h([
      for (final f in datos) [...f, ''],
      ["'007", '20 %', '1.234.567', '=C2/3', '14:30'],
    ])
        .formatea(const Zona.celda(1, 2), (_) => azul)
        .une(const Zona(6, 0, 7, 2))
        .con(
            anchos: Tramos<double?>.todo(maxColumnasHoja, null).pon(0, 0, 180),
            altos: Tramos<double?>.todo(maxFilasHoja, null).pon(2, 2, 60),
            notas: {Hoja.clave(1, 0): 'Una nota & más'},
            listas: Capa<List<String>?>(null).cambia(const Zona.celda(1, 1), (_) => ['Norte', 'Sur']),
            filasFijas: 1,
            columnasFijas: 1,
            colorPestana: 0x2E7D32,
            columnasOcultas: Tramos.todo(maxColumnasHoja, false).pon(4, 4, true),
            filtro: const Zona(0, 0, 4, 3),
            filtrados: {1: {'Sur'}},
            condiciones: const [
          Condicion(Zona(1, 2, 4, 2), Regla.entre, '80', '200', 0xD5EFD7),
          Condicion(Zona(1, 2, 4, 2), Regla.escala, '', '', 0x81C784),
          Condicion(Zona(1, 0, 4, 0), Regla.contiene, 'an', '', 0xF9C9C9),
        ], graficos: [
      const GraficoHoja(Zona(0, 0, 4, 2), Grafico(TipoGrafico.columnas, [], [], titulo: 'Por persona', ejeY: 'Euros'), x: 300, y: 90, ancho: 500, alto: 300),
    ]);
    // Las categorías y la serie no van juntas (Zona está en medio): se usa solo la última.
    final conJuntos = x.con(graficos: [x.graficos.single.con(datos: const Zona(0, 1, 4, 2))]);
    final l = Libro([conJuntos, Hoja('Otra', [['1']])]);
    final bytes = l.xlsx();
    if (Platform.environment['CREAR_SALIDA'] case final s?) File('$s/completa.xlsx').writeAsBytesSync(bytes);
    final y = Libro.abrir(bytes, 'x').hojas.first;
    expect(y.avisos, isEmpty);
    expect(y.formato(1, 2), azul);
    expect(y.uniones, conJuntos.uniones);
    expect(y.anchos[0], closeTo(180, 1));
    expect(y.altos[2], closeTo(60, 1));
    expect(y.notas, conJuntos.notas);
    expect([y.listas.en(1, 1), y.listas.en(0, 1), y.listas.en(2, 1)], [['Norte', 'Sur'], null, null]);
    expect((y.filasFijas, y.columnasFijas, y.colorPestana), (1, 1, 0x2E7D32));
    expect(y.columnasOcultas, conJuntos.columnasOcultas);
    expect(y.filasOcultas.uniforme, isTrue);
    expect(y.filtrados, {1: {'Sur'}});
    expect(y.seVe(2), isFalse);
    expect([for (final c in y.condiciones) (c.zona, c.regla, c.a, c.b, c.color)],
        [for (final c in conJuntos.condiciones) (c.zona, c.regla, c.a, c.b, c.color)]);
    final g = y.graficos.single;
    expect((g.datos, g.estilo.tipo, g.estilo.titulo, g.estilo.ejeY), (const Zona(0, 1, 4, 2), TipoGrafico.columnas, 'Por persona', 'Euros'));
    expect(g.x, closeTo(300, 2));
    for (var f = 0; f < 6; f++) {
      expect([for (var c = 0; c < 5; c++) y.visto(f, c)], [for (var c = 0; c < 5; c++) conJuntos.visto(f, c)]);
    }
    expect(y.valor(5, 0), '007');
    expect(y.valor(5, 4), closeTo(14.5 / 24, 1e-6));
    // Guardar lo abierto da lo mismo otra vez.
    final z = Libro.abrir(Libro.abrir(bytes, 'x').xlsx(), 'x').hojas.first;
    expect(z.formatos, y.formatos);
    expect(z.celdas.tabla, y.celdas.tabla);
  });

  test('un CSV se abre con su separador y no ejecuta nada', () {
    final l = Libro.deCsv(utf8.encode('a;b\r\n"x;y ""z""";=1+1\r\n2,5;'), 'd');
    expect(l.hoja.celdas.tabla[1], ['x;y "z"', "'=1+1"]);
    expect(l.hoja.visto(1, 1), '=1+1');
    expect(l.hoja.valor(2, 0), 2.5);
  });
}
