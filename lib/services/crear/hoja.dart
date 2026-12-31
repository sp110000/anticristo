// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/hoja.dart
//
// Una hoja de cálculo. Cada celda guarda lo que se escribió; lo que se ve se
// calcula aquí. El modelo no escribe referencias (se equivoca de celda): nombra
// las columnas y las fórmulas se ponen en este archivo.
//
//   título: Gastos de enero
//   columnas: Concepto | Precio | Cantidad | Importe = Precio * Cantidad
//   fila: Luz | 40 € | 2
//   total: Importe suma

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../code/gramatica_code.dart';
import '../documentos/lector_office.dart';
import 'formula.dart';
import 'obra.dart';

class Hoja extends Obra {
  @override
  final String titulo;

  /// Rectangular. La primera fila es la de los nombres de columna.
  final List<List<String>> celdas;
  @override
  final List<String> avisos;
  Hoja._(this.titulo, this.celdas, [this.avisos = const []]);

  factory Hoja(String titulo, List<List<String>> filas,
      [List<String> avisos = const []]) {
    final n = filas
        .fold(1, (m, f) => math.max(m, f.length))
        .clamp(1, maxColumnasHoja);
    return Hoja._(
        titulo,
        [
          for (final f in filas.take(maxFilasHoja))
            [for (var c = 0; c < n; c++) c < f.length ? f[c].trim() : '']
        ],
        avisos);
  }

  factory Hoja.vacia() => Hoja('Hoja', List.filled(12, List.filled(5, '')));

  int get filas => celdas.length;
  int get columnas => celdas.first.length;

  static const instrucciones = '''
Escribes hojas de cálculo. Usa el idioma de la petición. Responde solo con este formato, sin nada más:

título: <título>
columnas: <nombre> | <nombre> | <nombre> = <cuenta con los nombres de otras columnas>
fila: <valor> | <valor>
total: <nombre de columna> suma

En «columnas», pon primero las que se rellenan y al final las que se calculan. En cada fila escribe solo los valores de las que se rellenan. No calcules tú nada: una media, un total o una diferencia es siempre una columna con su cuenta.
Las cuentas usan + - * / y paréntesis. En total vale suma, promedio, máximo, mínimo o cuenta.
Usa los datos que te den. Si faltan, pon ejemplos razonables o deja el valor vacío.

Ejemplo:
título: Compra de la semana
columnas: Producto | Precio | Cantidad | Importe = Precio * Cantidad | Con IVA = Importe * 1.21
fila: Manzanas | 2.40 € | 3
fila: Pan | 1.10 € | 5
total: Importe suma
total: Con IVA suma''';

  static const gramatica = '''
root ::= pienso? "título: " texto "\\n" "columnas: " celda (sep celda){1,9} "\\n" fila{1,40} total{0,4}
fila ::= "fila: " valor (sep valor){0,9} "\\n"
total ::= "total: " texto "\\n"
sep ::= " "? "|" " "?
texto ::= [^ |\\n] [^|\\n]{0,80}
celda ::= [^ |\\n] [^|\\n]{0,80}
valor ::= [^|\\n]{0,80}
${GramaticaCode.pienso}
''';

  static const _totales = {
    'suma': ('SUM', 'Total'), 'promedio': ('AVERAGE', 'Promedio'),
    'maximo': ('MAX', 'Máximo'), //
    'minimo': ('MIN', 'Mínimo'), 'cuenta': ('COUNTA', 'Cuenta'),
  };

  static String _llano(String s) {
    const de = 'áéíóúü', a = 'aeiouu';
    var r = s.toLowerCase();
    for (var i = 0; i < de.length; i++) {
      r = r.replaceAll(de[i], a[i]);
    }
    return r.trim();
  }

  /// Lee el guion, también a medias. `null` si todavía no hay columnas.
  static Hoja? leer(String guion) {
    var titulo = '';
    List<String>? cabecera;
    final cuentas = <int, String>{};
    final datos = <List<String>>[];
    final totales = <(int, String)>[];
    final avisos = <String>[];
    for (final cruda in guion.split('\n')) {
      final l = cruda.replaceAll('**', '').trim();
      final m = RegExp(
              r'^[-#*\s]*(t[ií]tulo|columnas|fila|total)(?:\s+\d+)?\s*:\s*(.*)$',
              caseSensitive: false)
          .firstMatch(l);
      if (m == null) continue;
      final resto = m[2]!;
      switch (_llano(m[1]!)) {
        case 'titulo':
          if (titulo.isEmpty) titulo = resto.trim();
        case 'columnas' when cabecera == null:
          final nombres = <String>[];
          for (final c in resto.split('|')) {
            final i = c.indexOf('=');
            if (i > 0) cuentas[nombres.length] = c.substring(i + 1).trim();
            nombres.add((i > 0 ? c.substring(0, i) : c).trim());
          }
          cabecera = nombres;
        case 'fila' when cabecera != null:
          final cab = cabecera;
          final v = resto.split('|').map((c) => c.trim()).toList();
          final aMano = [
            for (var c = 0; c < cab.length; c++)
              if (!cuentas.containsKey(c)) c
          ];
          final fila = List.filled(cab.length, '');
          // Con todas las celdas, también las calculadas, cada una va en su sitio.
          final donde = v.length > aMano.length
              ? [for (var c = 0; c < cab.length; c++) c]
              : aMano;
          for (var i = 0; i < v.length && i < donde.length; i++) {
            if (!cuentas.containsKey(donde[i])) fila[donde[i]] = v[i];
          }
          if (datos.length < maxFilasHoja - 10) datos.add(fila);
        case 'total' when cabecera != null:
          final t = _llano(resto);
          final f = _totales.keys
                  .where((k) => RegExp('\\b$k').hasMatch(t))
                  .firstOrNull ??
              'suma';
          final c = _masLarga(cabecera, t);
          if (c != null && !totales.contains((c, f))) totales.add((c, f));
      }
    }
    if (cabecera == null || cabecera.every((c) => c.isEmpty)) return null;
    final cab = cabecera;
    final r = [cab, ...datos];
    // Los nombres largos primero: «Precio total» antes que «Precio».
    final nombres = [for (var i = 0; i < cab.length; i++) i]
      ..sort((a, b) => cab[b].length.compareTo(cab[a].length));
    for (final e in cuentas.entries) {
      Nodo? en(int fila) {
        final llana = _llano(e.value);
        final b = StringBuffer();
        for (var i = 0; i < llana.length;) {
          final c = nombres
              .where((c) =>
                  c != e.key &&
                  cab[c].isNotEmpty &&
                  llana.startsWith(_llano(cab[c]), i) &&
                  (i == 0 || !RegExp(r'[a-z0-9ñ]').hasMatch(llana[i - 1])) &&
                  !RegExp(r'^[a-z0-9ñ]')
                      .hasMatch(llana.substring(i + _llano(cab[c]).length)))
              .firstOrNull;
          if (c == null) {
            b.write(llana[i++]);
          } else {
            b.write('${letraColumna(c)}${fila + 1}');
            i += _llano(cab[c]).length;
          }
        }
        return Nodo.lee('$b');
      }

      if (en(1) == null) {
        avisos.add(
            'No se entiende la cuenta de «${cab[e.key]}» (${e.value}). Escríbela en su primera celda y cópiala hacia abajo.');
        continue;
      }
      for (var f = 1; f < r.length; f++) {
        r[f][e.key] = '=${en(f)!.escrita(ingles: false)}';
      }
    }
    // Un modelo que calcula de cabeza se equivoca, y en una tabla no se nota.
    for (var c = 0; c < cab.length; c++) {
      if (cuentas.containsKey(c) ||
          !RegExp(r'\b(total|subtotal|media|promedio|importe|diferencia|resto|saldo)\b')
              .hasMatch(_llano(cab[c]))) {
        continue;
      }
      if (datos.any((f) => leerNumero(f[c]) != null)) {
        avisos.add(
            '«${cab[c]}» trae números escritos, no una cuenta. Compruébalos o cámbialos por una fórmula.');
      }
    }
    if (datos.isNotEmpty) {
      for (final f in _totales.keys) {
        final cols = [
          for (final (c, g) in totales)
            if (g == f) c
        ];
        if (cols.isEmpty) continue;
        final fila = List.filled(cab.length, '');
        for (final c in cols) {
          fila[c] = '=${Funcion(_totales[f]!.$1, [
                Rango(Ref(1, c), Ref(datos.length, c))
              ]).escrita(ingles: false)}';
        }
        if (fila.first.isEmpty) fila[0] = _totales[f]!.$2;
        r.add(fila);
      }
    }
    return Hoja(titulo.isEmpty ? 'Hoja' : titulo, r, avisos);
  }

  static int? _masLarga(List<String> nombres, String en) {
    int? r;
    for (var i = 0; i < nombres.length; i++) {
      final n = _llano(nombres[i]);
      if (n.isNotEmpty &&
          en.startsWith(n) &&
          (r == null || n.length > nombres[r].length)) {
        r = i;
      }
    }
    return r;
  }

  /// El guion que da esta misma hoja: las columnas con la misma cuenta en todas las
  /// filas, por su nombre; lo demás, celda a celda.
  @override
  String get guion {
    var ultima = filas - 1;
    while (ultima > 0 && celdas[ultima].every((c) => c.isEmpty)) {
      ultima--;
    }
    // Las filas de totales, desde abajo.
    final totales = <String>[];
    while (ultima > 1) {
      final f = celdas[ultima];
      final suyos = <String>[];
      var vale = true;
      for (var c = 0; c < columnas && vale; c++) {
        final n = nodo(ultima, c);
        if (n case Funcion(:final nombre, args: [Rango(:final a, :final b)])
            when a.columna == c &&
                b.columna == c &&
                a.fila == 1 &&
                b.fila < ultima &&
                b.fila >= ultima - _totales.length) {
          final k =
              _totales.entries.where((e) => e.value.$1 == nombre).firstOrNull;
          vale = k != null && celdas[0][c].isNotEmpty;
          if (vale) suyos.add('total: ${celdas[0][c]} ${k.key}');
        } else {
          vale = f[c].isEmpty ||
              (c == 0 && _totales.values.any((t) => t.$2 == f[c]));
        }
      }
      if (!vale || suyos.isEmpty) break;
      totales.insertAll(0, suyos);
      ultima--;
    }
    final cuentas = <int, String>{};
    for (var c = 0; c < columnas; c++) {
      String? comun;
      for (var f = 1; f <= ultima; f++) {
        final n = nodo(f, c);
        if (n == null ||
            n.dentro.any((x) =>
                x is Rango ||
                x is Ref && (x.fila != f || celdas[0][x.columna].isEmpty))) {
          comun = null;
          break;
        }
        final t = n
            .cambia((x) => x is Ref ? _Nombre(celdas[0][x.columna]) : x)
            .escrita(ingles: false);
        if (comun != null && comun != t) {
          comun = null;
          break;
        }
        comun = t;
      }
      if (comun != null) cuentas[c] = comun;
    }
    return [
      'título: $titulo',
      'columnas: ${[
        for (var c = 0; c < columnas; c++)
          cuentas.containsKey(c)
              ? '${celdas[0][c]} = ${cuentas[c]}'
              : celdas[0][c]
      ].join(' | ')}',
      for (var f = 1; f <= ultima; f++)
        'fila: ${[
          for (var c = 0; c < columnas; c++)
            if (!cuentas.containsKey(c)) celdas[f][c]
        ].join(' | ')}',
      ...totales,
    ].join('\n');
  }

  // ─────────────────────────────── Cálculo ───────────────────────────────

  final _nodos = <int, Nodo?>{};
  static const _sinLeer = Object();
  late final _valores = List<Object?>.filled(filas * columnas, _sinLeer);
  final _enCurso = <int>{};
  var _hondo = 0;

  /// La fórmula de una celda, o `null` si no lo es.
  Nodo? nodo(int f, int c) {
    final t = celdas[f][c];
    if (!t.startsWith('=')) return null;
    return _nodos.putIfAbsent(f * maxColumnasHoja + c, () => Nodo.lee(t));
  }

  /// Lo que vale: `null`, `double`, `String`, `bool` o [ErrorHoja].
  Object? valor(int f, int c) {
    if (f < 0 || c < 0) return ErrorHoja.ref;
    if (f >= filas || c >= columnas) return null;
    // Lo que no es fórmula también se guarda: una suma acumulada vuelve a leer
    // la columna entera en cada fila.
    final k = f * columnas + c;
    final ya = _valores[k];
    if (!identical(ya, _sinLeer)) return ya;
    final t = celdas[f][c];
    if (t.isEmpty) return _valores[k] = null;
    if (!t.startsWith('=')) return _valores[k] = leerNumero(t)?.valor ?? t;
    final n = nodo(f, c);
    if (n == null) return _valores[k] = ErrorHoja.formula;
    // Una cadena larguísima de celdas agotaría la pila.
    if (_hondo > 900 || !_enCurso.add(k)) return ErrorHoja.ciclo;
    _hondo++;
    final v = n.valor(valor);
    _hondo--;
    _enCurso.remove(k);
    return _valores[k] = v ?? 0.0;
  }

  /// € o %: el de la celda o el de la primera que usa su fórmula.
  String unidad(int f, int c, [int hondo = 0]) {
    if (f >= filas || c >= columnas || hondo > 20) return '';
    final n = nodo(f, c);
    if (n == null) return leerNumero(celdas[f][c])?.unidad ?? '';
    if (n.dentro.any((x) =>
        x is Funcion &&
        const {'COUNT', 'COUNTA', 'COUNTIF'}.contains(x.nombre))) {
      return '';
    }
    // Un cociente entre euros no son euros.
    if (n case Cuenta(op: '/', a: Ref a, b: Ref b)
        when unidad(a.fila, a.columna, hondo + 1) ==
            unidad(b.fila, b.columna, hondo + 1)) {
      return '';
    }
    for (final x in _refs(n)) {
      final u = unidad(x.fila, x.columna, hondo + 1);
      if (u.isNotEmpty && u != '%') return u;
    }
    return '';
  }

  static Iterable<Ref> _refs(Nodo n) => n.dentro.expand(
      (x) => switch (x) { Ref r => [r], Rango r => [r.a], _ => const <Ref>[] });

  /// Lo que se ve en la celda.
  String visto(int f, int c) {
    final t = celdas[f][c];
    if (!t.startsWith('=')) return t;
    final v = valor(f, c);
    return v is double ? escribirNumero(v, unidad: unidad(f, c)) : textoDe(v);
  }

  // ─────────────────────────────── Cambios ───────────────────────────────

  Hoja _con(List<List<String>> c, {String? titulo}) =>
      Hoja(titulo ?? this.titulo, c);
  List<List<String>> get _copia => [
        for (final f in celdas) [...f]
      ];

  Hoja conTitulo(String t) => _con(celdas, titulo: t);

  /// Escribe en una celda, y agranda la hoja si hace falta. Las fórmulas quedan
  /// escritas siempre igual.
  Hoja escribe(int f, int c, String texto) {
    var t = texto.trim();
    if (t.startsWith('=')) {
      final n = Nodo.lee(t);
      if (n != null) t = '=${n.escrita(ingles: false)}';
    }
    final r = _copia;
    while (r.length <= f && r.length < maxFilasHoja) {
      r.add(List.filled(columnas, '', growable: true));
    }
    if (f >= r.length || c >= maxColumnasHoja) return this;
    while (r[f].length <= c) {
      r[f].add('');
    }
    r[f][c] = t;
    return _con(r);
  }

  /// Cambia todas las fórmulas para que sigan apuntando a las mismas celdas.
  static String _mueve(String t, bool filas, int en, int cuanto,
      {bool alarga = false}) {
    if (!t.startsWith('=')) return t;
    final n = Nodo.lee(t);
    if (n == null) return t;
    int de(Ref r) => filas ? r.fila : r.columna;
    Ref a(Ref r, int v) => filas ? r.en(v, r.columna) : r.en(r.fila, v);
    const rota = Fijo(ErrorHoja.ref);
    return '=${n.cambia((x) {
      if (x is Ref) {
        if (cuanto < 0 && de(x) == en) return rota;
        return de(x) >= (cuanto < 0 ? en + 1 : en) ? a(x, de(x) + cuanto) : x;
      }
      if (x is Rango) {
        var i = de(x.a), j = de(x.b);
        if (cuanto > 0) {
          // Una fila nueva justo debajo de lo que se suma también se suma.
          final crece = j >= en || (alarga && j == en - 1 && j > i);
          return Rango(a(x.a, i >= en ? i + 1 : i), a(x.b, crece ? j + 1 : j));
        }
        if (i == en && j == en) return rota;
        if (i > en) i--;
        if (j >= en) j--;
        return Rango(a(x.a, i), a(x.b, j));
      }
      return x;
    }).escrita(ingles: false)}';
  }

  Hoja conFila(int en) {
    if (filas >= maxFilasHoja) return this;
    final r = [
      for (final f in celdas)
        [for (final c in f) _mueve(c, true, en, 1, alarga: true)]
    ];
    final nueva = List.filled(columnas, '');
    // Las columnas calculadas siguen calculándose en la fila nueva.
    for (var c = 0; en >= 2 && c < columnas; c++) {
      final n = nodo(en - 1, c);
      if (n == null ||
          n.dentro.any(
              (x) => x is Rango || x is Ref && !x.filaFija && x.fila != en - 1)) {
        continue;
      }
      nueva[c] =
          '=${n.cambia((x) => x is Ref && !x.filaFija ? x.en(en, x.columna) : x).escrita(ingles: false)}';
    }
    return _con(r..insert(en, nueva));
  }

  Hoja conColumna(int en) => columnas >= maxColumnasHoja
      ? this
      : _con([
          for (final f in celdas)
            [for (final c in f) _mueve(c, false, en, 1)]..insert(en, '')
        ]);

  Hoja sinFila(int f) => filas < 2
      ? this
      : _con([
          for (final (i, r) in celdas.indexed)
            if (i != f) [for (final c in r) _mueve(c, true, f, -1)]
        ]);

  Hoja sinColumna(int c) => columnas < 2
      ? this
      : _con([
          for (final r in celdas)
            [
              for (final (i, t) in r.indexed)
                if (i != c) _mueve(t, false, c, -1)
            ]
        ]);

  /// Copia una celda en las de debajo que estén vacías, mientras la fila tenga datos.
  Hoja copiaAbajo(int f, int c) {
    final r = _copia;
    final n = nodo(f, c);
    for (var i = f + 1; i < filas; i++) {
      if (celdas[i][c].isNotEmpty || celdas[i].every((t) => t.isEmpty)) break;
      Ref baja(Ref x) => x.filaFija ? x : x.en(x.fila + i - f, x.columna);
      r[i][c] = n == null
          ? celdas[f][c]
          : '=${n.cambia((x) => switch (x) {
                Ref x => baja(x),
                Rango x => Rango(baja(x.a), baja(x.b)),
                _ => x
              }).escrita(ingles: false)}';
    }
    return _con(r);
  }

  // ──────────────────────────────── XLSX ────────────────────────────────

  @override
  List<Formato> get formatos => [
        (extension: 'xlsx', boton: 'Guardar', bytes: xlsx),
        (extension: 'csv', boton: 'Guardar CSV', bytes: csv),
      ];

  /// Separado por «;», que es como lo abren las hojas de cálculo en español.
  Uint8List csv() {
    String campo(String s) =>
        s.contains(RegExp('[;"\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
    final filasTexto = [
      for (var f = 0; f < filas; f++)
        [for (var c = 0; c < columnas; c++) campo(visto(f, c))].join(';')
    ];
    // Con la marca del principio, se sabe que es UTF-8.
    return utf8.encode('\uFEFF${filasTexto.join('\r\n')}\r\n');
  }

  static const _estilos = {'': 0, '€': 2, r'$': 3, '£': 4, '%': 5};

  Uint8List xlsx() {
    const ns =
        'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"';
    final hoja = StringBuffer(
        '${Ooxml.cabecera}<worksheet $ns><sheetViews><sheetView workbookViewId="0">'
        '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><cols>');
    for (var c = 0; c < columnas; c++) {
      final ancho = [for (var f = 0; f < filas; f++) visto(f, c).length]
              .reduce(math.max)
              .clamp(8, 60) +
          2;
      hoja.write(
          '<col min="${c + 1}" max="${c + 1}" width="$ancho" customWidth="1"/>');
    }
    hoja.write('</cols><sheetData>');
    for (var f = 0; f < filas; f++) {
      hoja.write('<row r="${f + 1}">');
      for (var c = 0; c < columnas; c++) {
        final t = celdas[f][c];
        if (t.isEmpty) continue;
        final donde = 'r="${letraColumna(c)}${f + 1}"';
        final n = nodo(f, c);
        final v = valor(f, c);
        final s = f == 0 ? 1 : _estilos[unidad(f, c)] ?? 0;
        final formula =
            n == null ? '' : '<f>${Ooxml.texto(n.escrita(ingles: true))}</f>';
        hoja.write(switch (v) {
          double d => '<c $donde s="$s">$formula<v>$d</v></c>',
          bool b => '<c $donde s="$s" t="b">$formula<v>${b ? 1 : 0}</v></c>',
          _ when n != null =>
            '<c $donde s="$s"${v is ErrorHoja ? '' : ' t="str"'}>$formula'
                '${v is ErrorHoja ? '' : '<v>${Ooxml.texto('$v')}</v>'}</c>',
          _ =>
            '<c $donde s="$s" t="inlineStr"><is><t xml:space="preserve">${Ooxml.texto(t)}</t></is></c>',
        });
      }
      hoja.write('</row>');
    }
    hoja.write('</sheetData></worksheet>');
    var nombre = titulo.replaceAll(RegExp(r"[\[\]:*?/\\']"), ' ').trim();
    if (nombre.isEmpty) nombre = 'Hoja';
    if (nombre.length > 31) nombre = nombre.substring(0, 31).trim();
    String xf(int num, [int letra = 0, int relleno = 0]) =>
        '<xf numFmtId="$num" fontId="$letra" fillId="$relleno" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1"/>';
    const letra = '<sz val="11"/><name val="Calibri"/>';
    final f = {
      '_rels/.rels': Ooxml.relaciones([('officeDocument', 'xl/workbook.xml')]),
      'xl/workbook.xml':
          '${Ooxml.cabecera}<workbook $ns><sheets><sheet name="${Ooxml.texto(nombre)}" sheetId="1" r:id="rId1"/></sheets>'
              '<calcPr calcId="191029" fullCalcOnLoad="1"/></workbook>',
      'xl/_rels/workbook.xml.rels': Ooxml.relaciones(
          [('worksheet', 'worksheets/sheet1.xml'), ('styles', 'styles.xml')]),
      'xl/styles.xml': '${Ooxml.cabecera}<styleSheet $ns><numFmts count="3">'
          '${[
        for (final (i, m) in ['€', r'$', '£'].indexed)
          '<numFmt numFmtId="${164 + i}" formatCode="#,##0.00\\ &quot;$m&quot;"/>'
      ].join()}</numFmts>'
          '<fonts count="2"><font>$letra</font><font><b/>$letra</font></fonts>'
          '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
          '<fill><patternFill patternType="solid"><fgColor rgb="FFE8E8E8"/></patternFill></fill></fills>'
          '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
          '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
          '<cellXfs count="6">${xf(0)}${xf(0, 1, 2)}${xf(164)}${xf(165)}${xf(166)}${xf(10)}</cellXfs>'
          '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>',
      'xl/worksheets/sheet1.xml': '$hoja',
    };
    const tipo = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
    return Ooxml.empaqueta(
        f,
        (r) =>
            '$tipo.${r.contains('sheet1') ? 'worksheet' : r.contains('styles') ? 'styles' : 'sheet.main'}+xml');
  }

  /// Abre un XLSX. Lo que no sabemos calcular se queda con el valor que tenía.
  static Hoja abrir(Uint8List bytes, String nombre) {
    final z = ZipDocumento(bytes);
    final libro = z.xml('xl/workbook.xml')?.rootElement;
    if (libro == null) throw DocumentoIlegible('No es una hoja de cálculo.');
    final rel = z.relaciones('xl/workbook.xml');
    final hojas = libro.dentro('sheet').toList();
    String? id(XmlElement e) => e.attributes
        .where((a) => a.name.local == 'id' && a.name.prefix != null)
        .firstOrNull
        ?.value;
    final x =
        hojas.isEmpty ? null : z.xml(rel[id(hojas.first)] ?? '')?.rootElement;
    if (x == null) throw DocumentoIlegible('No se pudo leer la primera hoja.');
    final cadenas = [
      for (final s in z.xml('xl/sharedStrings.xml')?.rootElement.hijos('si') ??
          const <XmlElement>[])
        [for (final t in s.dentro('t')) t.innerText].join()
    ];
    final est = z.xml('xl/styles.xml')?.rootElement;
    final propios = {
      for (final f in est?.dentro('numFmt') ?? const <XmlElement>[])
        int.tryParse(f.at('numFmtId') ?? '') ?? -1: f.at('formatCode') ?? ''
    };
    final formatos = [
      for (final f in est?.hijo('cellXfs')?.hijos('xf') ?? const <XmlElement>[])
        int.tryParse(f.at('numFmtId') ?? '') ?? 0
    ];
    final desde1904 = libro
        .dentro('workbookPr')
        .any((e) => const {'1', 'true'}.contains(e.at('date1904')));
    final r = <List<String>>[];
    final compartidas = <String, (Nodo, int, int)>{};
    var sinCalcular = 0;
    for (final fila in x.dentro('row')) {
      final f = (int.tryParse(fila.at('r') ?? '') ?? r.length + 1) - 1;
      var c = -1;
      for (final e in fila.hijos('c')) {
        final m = RegExp(r'^([A-Z]+)').firstMatch(e.at('r') ?? '');
        c = m == null ? c + 1 : columnaDe(m[1]!);
        final v = e.hijo('v')?.innerText ?? '';
        final n = double.tryParse(v);
        final s = int.tryParse(e.at('s') ?? '') ?? 0;
        final codigo = s < formatos.length ? formatos[s] : 0;
        final formato = propios[codigo] ?? '';
        String constante() {
          switch (e.at('t') ?? 'n') {
            case 's':
              final i = int.tryParse(v) ?? -1;
              return i >= 0 && i < cadenas.length ? cadenas[i] : '';
            case 'inlineStr':
              return [for (final t in e.dentro('t')) t.innerText].join();
            case 'b':
              return v == '1' ? 'VERDADERO' : 'FALSO';
            case 'n' when n != null:
              final t = formatoNumero(n, codigo, formato, desde1904: desde1904);
              if (t.contains(RegExp('[/:]'))) return t;
              final unidad = t.contains('%')
                  ? '%'
                  : ['€', '£', r'$'].where(formato.contains).firstOrNull ?? '';
              // Tal cual, sin redondear a los decimales que se ven.
              final exacto = unidad == '%'
                  ? double.parse((n * 100).toStringAsPrecision(12))
                  : n;
              var limpio =
                  exacto == exacto.roundToDouble() && exacto.abs() < 1e15
                      ? '${exacto.toInt()}'
                      : '$exacto';
              if (unidad.isNotEmpty &&
                  unidad != '%' &&
                  double.parse(exacto.toStringAsFixed(2)) == exacto) {
                limpio = exacto.toStringAsFixed(2);
              }
              return '${limpio.replaceFirst('.', ',')}${unidad.isEmpty ? '' : ' $unidad'}';
          }
          return v;
        }

        var texto = constante();
        if (e.hijo('f') case final fx?) {
          Nodo? nodo = Nodo.lee(fx.innerText);
          if (fx.at('t') == 'shared') {
            final si = fx.at('si') ?? '';
            if (nodo != null) {
              compartidas[si] = (nodo, f, c);
            } else if (compartidas[si] case (final n, final f0, final c0)?) {
              Ref lleva(Ref x) => x.en(x.filaFija ? x.fila : x.fila + f - f0,
                  x.columnaFija ? x.columna : x.columna + c - c0);
              nodo = n.cambia((x) => switch (x) {
                    Ref x => lleva(x),
                    Rango x => Rango(lleva(x.a), lleva(x.b)),
                    _ => x
                  });
            }
          }
          if (nodo != null && fx.at('t') != 'array') {
            texto = '=${nodo.escrita(ingles: false)}';
          } else {
            sinCalcular++;
          }
        } else if (texto.startsWith('=')) {
          texto = "'$texto";
        }
        if (texto.isEmpty) continue;
        // Cortarla y guardarla encima perdería datos.
        if (f >= maxFilasHoja || c >= maxColumnasHoja) {
          throw DocumentoIlegible(
              'La hoja es demasiado grande: el máximo son $maxFilasHoja filas y $maxColumnasHoja columnas.');
        }
        while (r.length <= f) {
          r.add([]);
        }
        while (r[f].length <= c) {
          r[f].add('');
        }
        r[f][c] = texto;
      }
    }
    if (r.isEmpty) r.add(['']);
    return Hoja(nombre, r, [
      if (hojas.length > 1)
        'El archivo tiene ${hojas.length} hojas y se ha abierto la primera. Guárdala con otro nombre para no perder las demás.',
      if (sinCalcular > 0)
        '$sinCalcular fórmulas usan algo que LILI no calcula y se han quedado con su valor.',
      'Los colores, gráficos y bordes del original no se conservan.',
    ]);
  }
}

/// Un nombre de columna en lugar de una celda, para escribir el guion.
class _Nombre extends Nodo {
  final String n;
  const _Nombre(this.n);
  @override
  Object? valor(Lector celda) => null;
  @override
  String escrita({required bool ingles}) => n;
}
