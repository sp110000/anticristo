// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/xlsx.dart
//
// Un libro en XLSX, al guardar y al abrir: hojas, fórmulas, formatos, gráficos, notas,
// filtros y condiciones.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../documentos/lector_office.dart';
import 'estilo.dart';
import 'formato_numero.dart';
import 'formula.dart';
import 'grafico.dart';
import 'hoja.dart';
import 'libro.dart';
import 'obra.dart';

const _ns = 'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"';
const _dibujo =
    'xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" '
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart"';
const _emu = 9525;

/// Los estilos distintos del libro, cada uno con su número.
class _Estilos {
  final fuentes = <String>[], rellenos = <String>[], bordes = <String>[];
  final xfs = <String>[], codigos = <String>[], dxfs = <String>[];
  final _ya = <(FormatoCelda, String), int>{};

  _Estilos() {
    fuentes.add(_fuente(const Letra()));
    rellenos.addAll([
      '<fill><patternFill patternType="none"/></fill>',
      '<fill><patternFill patternType="gray125"/></fill>'
    ]);
    bordes.add('<border><left/><right/><top/><bottom/><diagonal/></border>');
    de(FormatoCelda.liso, '');
  }

  static String _fuente(Letra l) =>
      '<font>${l.esNegrita ? '<b/>' : ''}${l.cursiva ? '<i/>' : ''}'
      '${l.tachado ? '<strike/>' : ''}${l.subrayado ? '<u/>' : ''}<sz val="${l.cuerpo ?? 11}"/>'
      '${l.color == null ? '' : '<color rgb="FF${hex(l.color!)}"/>'}<name val="${Ooxml.texto(l.familia ?? 'Calibri')}"/></font>';

  static int _pon(List<String> l, String x) {
    final i = l.indexOf(x);
    if (i >= 0) return i;
    l.add(x);
    return l.length - 1;
  }

  int de(FormatoCelda f, String codigo) => _ya.putIfAbsent((f, codigo), () {
        final fuente = _pon(fuentes, _fuente(f.letra));
        final relleno = f.fondo == null
            ? 0
            : _pon(rellenos,
                '<fill><patternFill patternType="solid"><fgColor rgb="FF${hex(f.fondo!)}"/><bgColor indexed="64"/></patternFill></fill>');
        String lado(String n, int bit) => f.bordes & bit == 0
            ? '<$n/>'
            : '<$n style="${f.grosor > 1 ? 'medium' : 'thin'}"><color rgb="FF${hex(f.colorBorde ?? 0x111111)}"/></$n>';
        final borde = f.bordes == 0
            ? 0
            : _pon(bordes,
                '<border>${lado('left', 8)}${lado('right', 2)}${lado('top', 1)}${lado('bottom', 4)}<diagonal/></border>');
        final num = codigo.isEmpty
            ? 0
            : codigo == '@'
                ? 49
                : 164 + _pon(codigos, codigo);
        final alinea = f.alinea == null && f.vertical == 1 && !f.ajusta
            ? ''
            : '<alignment${f.alinea == null ? '' : ' horizontal="${f.alinea == Alinea.justificado ? 'justify' : f.alinea!.w}"'}'
                '${f.vertical == 1 ? '' : ' vertical="${f.vertical == 0 ? 'center' : 'top'}"'}${f.ajusta ? ' wrapText="1"' : ''}/>';
        xfs.add(
            '<xf numFmtId="$num" fontId="$fuente" fillId="$relleno" borderId="$borde" xfId="0" '
            'applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"${alinea.isEmpty ? '/>' : ' applyAlignment="1">$alinea</xf>'}');
        return xfs.length - 1;
      });

  int dxf(int color) => _pon(dxfs,
      '<dxf><font><color rgb="FF${hex(tintaSobre(color))}"/></font><fill><patternFill patternType="solid"><fgColor rgb="FF${hex(color)}"/><bgColor rgb="FF${hex(color)}"/></patternFill></fill></dxf>');

  String get xml {
    String l(String n, List<String> x) =>
        '<$n count="${x.length}">${x.join()}</$n>';
    return '${Ooxml.cabecera}<styleSheet $_ns>'
        '${codigos.isEmpty ? '' : '<numFmts count="${codigos.length}">${codigos.indexed.map((e) => '<numFmt numFmtId="${164 + e.$1}" formatCode="${Ooxml.texto(e.$2)}"/>').join()}</numFmts>'}'
        '${l('fonts', fuentes)}${l('fills', rellenos)}${l('borders', bordes)}'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '${l('cellXfs', xfs)}<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
        '${l('dxfs', dxfs)}</styleSheet>';
  }
}

String _fija(Zona z, [String? hoja]) {
  final p = z.texto.split(':').map((x) => x.replaceFirstMapped(
      RegExp(r'^([A-Z]+)(\d+)$'), (m) => '\$${m[1]}\$${m[2]}'));
  return '${Ref.prefijo(hoja)}${p.join(':')}';
}

/// Los nombres de hoja no pasan de 31 letras ni llevan ciertos signos.
List<String> _nombres(Libro l) {
  final r = <String>[];
  for (final h in l.hojas) {
    var n = h.titulo.replaceAll(RegExp(r"[\[\]:*?/\\']"), ' ').trim();
    if (n.isEmpty) n = 'Hoja';
    if (n.length > 31) n = n.substring(0, 31).trim();
    final base = n;
    for (var i = 2; r.any((x) => x.toLowerCase() == n.toLowerCase()); i++) {
      n = '${base.substring(0, math.min(27, base.length))} $i';
    }
    r.add(n);
  }
  return r;
}

Uint8List guardaXlsx(Libro libro) {
  final est = _Estilos();
  final f = <String, Object>{};
  final nombres = _nombres(libro);
  // Una fórmula mira otra hoja por su nombre: si al guardar cambia, en la fórmula también.
  final cambio = {
    for (final (i, h) in libro.hojas.indexed)
      if (h.titulo != nombres[i]) h.titulo.toLowerCase(): nombres[i]
  };
  String formula(Nodo n) => (cambio.isEmpty
          ? n
          : n.cambia((x) {
              Ref r(Ref x) => cambio.containsKey(x.hoja?.toLowerCase())
                  ? x.deHoja(cambio[x.hoja!.toLowerCase()])
                  : x;
              return switch (x) {
                Ref x => r(x),
                Rango x => Rango(r(x.a), x.b),
                _ => x
              };
            }))
      .escrita(ingles: true);

  var graficos = 0;
  for (final (i, h) in libro.hojas.indexed) {
    final n = i + 1;
    final rel = <(String, String)>[];
    final b = StringBuffer('${Ooxml.cabecera}<worksheet $_ns>');
    if (h.colorPestana != null || h.filtro != null) {
      b.write(
          '<sheetPr${h.filtrados.isEmpty ? '' : ' filterMode="1"'}>${h.colorPestana == null ? '' : '<tabColor rgb="FF${hex(h.colorPestana!)}"/>'}</sheetPr>');
    }
    b.write(
        '<sheetViews><sheetView workbookViewId="0"${i == libro.actual ? ' tabSelected="1"' : ''}>');
    if (h.filasFijas > 0 || h.columnasFijas > 0) {
      final lado = h.filasFijas > 0 && h.columnasFijas > 0
          ? 'bottomRight'
          : h.filasFijas > 0
              ? 'bottomLeft'
              : 'topRight';
      b.write(
          '<pane${h.columnasFijas > 0 ? ' xSplit="${h.columnasFijas}"' : ''}${h.filasFijas > 0 ? ' ySplit="${h.filasFijas}"' : ''}'
          ' topLeftCell="${letraColumna(h.columnasFijas)}${h.filasFijas + 1}" activePane="$lado" state="frozen"/>');
    }
    b.write('</sheetView></sheetViews>');
    _escribeCeldas(b, h, est, formula);
    if (h.filtro case final z?) {
      b.write('<autoFilter ref="${z.texto}">');
      for (final e in h.filtrados.entries) {
        if (e.value.isEmpty) continue;
        final si = {
          for (var r = z.f1 + 1; r <= math.min(z.f2, h.filas - 1); r++)
            h.visto(r, e.key),
          if (z.f2 >= h.filas) ''
        }..removeAll(e.value);
        b.write(
            '<filterColumn colId="${e.key - z.c1}"><filters${si.remove('') ? ' blank="1"' : ''}>'
            '${si.map((v) => '<filter val="${Ooxml.texto(v)}"/>').join()}</filters></filterColumn>');
      }
      b.write('</autoFilter>');
    }
    if (h.uniones.isNotEmpty) {
      b.write(
          '<mergeCells count="${h.uniones.length}">${h.uniones.map((z) => '<mergeCell ref="${z.texto}"/>').join()}</mergeCells>');
    }
    for (final (k, c) in h.condiciones.indexed) {
      String lado(String s) {
        if (s.startsWith('=')) {
          return Ooxml.texto(Nodo.lee(s)?.escrita(ingles: true) ?? '0');
        }
        final v = leerNumero(s)?.valor ?? leerFecha(s)?.valor;
        return v == null ? Ooxml.texto('"${s.replaceAll('"', '""')}"') : '$v';
      }

      final p = 'priority="${k + 1}"',
          d = c.regla == Regla.escala ? '' : 'dxfId="${est.dxf(c.color)}"';
      b.write('<conditionalFormatting sqref="${c.zona.texto}">');
      b.write(switch (c.regla) {
        Regla.escala =>
          '<cfRule type="colorScale" $p><colorScale><cfvo type="min"/><cfvo type="max"/><color rgb="FFFFFFFF"/><color rgb="FF${hex(c.color)}"/></colorScale></cfRule>',
        Regla.repetido => '<cfRule type="duplicateValues" $d $p/>',
        Regla.contiene =>
          '<cfRule type="containsText" $d $p operator="containsText" text="${Ooxml.texto(c.a)}">'
              '<formula>NOT(ISERROR(SEARCH(${Ooxml.texto('"${c.a.replaceAll('"', '""')}"')},${letraColumna(c.zona.c1)}${c.zona.f1 + 1})))</formula></cfRule>',
        _ =>
          '<cfRule type="cellIs" $d $p operator="${c.regla.xml}"><formula>${lado(c.a)}</formula>${c.regla == Regla.entre ? '<formula>${lado(c.b)}</formula>' : ''}</cfRule>',
      });
      b.write('</conditionalFormatting>');
    }
    // Las celdas con las mismas opciones, juntas.
    final por = <String, List<String>>{};
    for (final (z, v) in h.listas.trozos(Zona.toda)) {
      if (v == null) continue;
      (por[v.map((x) => x.replaceAll(',', ' ')).join(',')] ??= []).add(z.texto);
    }
    if (por.isNotEmpty) {
      b.write('<dataValidations count="${por.length}">');
      por.forEach((v, k) => b.write(
          '<dataValidation type="list" allowBlank="1" showErrorMessage="1" sqref="${k.join(' ')}">'
          '<formula1>"${Ooxml.texto(v.replaceAll('"', '""'))}"</formula1></dataValidation>'));
      b.write('</dataValidations>');
    }
    b.write(
        '<pageMargins left="0.5" right="0.5" top="0.6" bottom="0.6" header="0.3" footer="0.3"/><pageSetup paperSize="9" orientation="landscape" fitToHeight="0"/>');
    if (h.graficos.isNotEmpty) {
      rel.add(('drawing', '../drawings/drawing$n.xml'));
      b.write('<drawing r:id="rId${rel.length}"/>');
      final d = StringBuffer('${Ooxml.cabecera}<xdr:wsDr $_dibujo>');
      final relD = <(String, String)>[];
      for (final (k, g) in h.graficos.indexed) {
        graficos++;
        relD.add(('chart', '../charts/chart$graficos.xml'));
        final sx = h.sitiosColumnas, sy = h.sitiosFilas;
        final c = sx.en(g.x), r = sy.en(g.y);
        final x = g.x - sx.inicio(c), y = g.y - sy.inicio(r);
        int e(double v) => (v * _emu).round();
        d.write(
            '<xdr:oneCellAnchor><xdr:from><xdr:col>$c</xdr:col><xdr:colOff>${e(x)}</xdr:colOff><xdr:row>$r</xdr:row><xdr:rowOff>${e(y)}</xdr:rowOff></xdr:from>'
            '<xdr:ext cx="${e(g.ancho)}" cy="${e(g.alto)}"/><xdr:graphicFrame macro=""><xdr:nvGraphicFramePr><xdr:cNvPr id="${k + 2}" name="Gráfico ${k + 1}"/><xdr:cNvGraphicFramePr/></xdr:nvGraphicFramePr>'
            '<xdr:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/></xdr:xfrm><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/chart">'
            '<c:chart r:id="rId${k + 1}"/></a:graphicData></a:graphic></xdr:graphicFrame><xdr:clientData/></xdr:oneCellAnchor>');
        final z = g.datos, t = g.enFilas, hn = nombres[i];
        final a1 = (t ? z.c1 : z.f1) + (g.cabecera ? 1 : 0),
            a2 = t ? z.c2 : z.f2;
        final b1 = t ? z.f1 : z.c1, b0 = b1 + (g.categorias ? 1 : 0);
        String tramo(int s) =>
            _fija(t ? Zona(s, a1, s, a2) : Zona(a1, s, a2, s), hn);
        f['xl/charts/chart$graficos.xml'] = h.graficoDe(g, entero: true).xml(
            val: (s) => tramo(b0 + s),
            cat: (_) => g.categorias ? tramo(b1) : '',
            nombre: (s) => !g.cabecera
                ? ''
                : _fija(t ? Zona.celda(b0 + s, z.c1) : Zona.celda(z.f1, b0 + s),
                    hn));
      }
      f['xl/drawings/drawing$n.xml'] = '$d</xdr:wsDr>';
      f['xl/drawings/_rels/drawing$n.xml.rels'] = Ooxml.relaciones(relD);
    }
    if (h.notas.isNotEmpty) {
      rel.add(('vmlDrawing', '../drawings/vmlDrawing$n.vml'));
      b.write('<legacyDrawing r:id="rId${rel.length}"/>');
      rel.add(('comments', '../comments$n.xml'));
      final k = h.notas.keys.toList()..sort();
      f['xl/comments$n.xml'] =
          '${Ooxml.cabecera}<comments $_ns><authors><author>LILI</author></authors><commentList>'
          '${k.map((x) => '<comment ref="${letraColumna(x % maxColumnasHoja)}${x ~/ maxColumnasHoja + 1}" authorId="0"><text><t xml:space="preserve">${Ooxml.texto(h.notas[x]!)}</t></text></comment>').join()}</commentList></comments>';
      f['xl/drawings/vmlDrawing$n.vml'] =
          '<xml xmlns:v="urn:schemas-microsoft-com:vml" xmlns:o="urn:schemas-microsoft-com:office:office" xmlns:x="urn:schemas-microsoft-com:office:excel">'
          '<v:shapetype id="_x0000_t202" coordsize="21600,21600" o:spt="202" path="m,l,21600r21600,l21600,xe"><v:stroke joinstyle="miter"/><v:path gradientshapeok="t" o:connecttype="rect"/></v:shapetype>'
          '${k.indexed.map((e) => '<v:shape id="_x0000_s${1025 + e.$1}" type="#_x0000_t202" style="position:absolute;width:140pt;height:60pt;visibility:hidden" fillcolor="#fffde7" o:insetmode="auto"><v:textbox/>'
              '<x:ClientData ObjectType="Note"><x:MoveWithCells/><x:SizeWithCells/><x:AutoFill>False</x:AutoFill><x:Row>${e.$2 ~/ maxColumnasHoja}</x:Row><x:Column>${e.$2 % maxColumnasHoja}</x:Column></x:ClientData></v:shape>').join()}</xml>';
    }
    f['xl/worksheets/sheet$n.xml'] = '$b</worksheet>';
    if (rel.isNotEmpty) {
      f['xl/worksheets/_rels/sheet$n.xml.rels'] = Ooxml.relaciones(rel);
    }
  }
  f['_rels/.rels'] = Ooxml.relaciones([('officeDocument', 'xl/workbook.xml')]);
  final filtros = [
    for (final (i, h) in libro.hojas.indexed)
      if (h.filtro case final z?)
        '<definedName name="_xlnm._FilterDatabase" localSheetId="$i" hidden="1">${Ooxml.texto(_fija(z, nombres[i]))}</definedName>'
  ];
  f['xl/workbook.xml'] =
      '${Ooxml.cabecera}<workbook $_ns><bookViews><workbookView activeTab="${libro.actual}"/></bookViews><sheets>'
      '${nombres.indexed.map((e) => '<sheet name="${Ooxml.texto(e.$2)}" sheetId="${e.$1 + 1}" r:id="rId${e.$1 + 1}"/>').join()}</sheets>'
      '${filtros.isEmpty ? '' : '<definedNames>${filtros.join()}</definedNames>'}<calcPr calcId="191029" fullCalcOnLoad="1"/></workbook>';
  f['xl/_rels/workbook.xml.rels'] = Ooxml.relaciones([
    for (var i = 1; i <= libro.hojas.length; i++)
      ('worksheet', 'worksheets/sheet$i.xml'),
    ('styles', 'styles.xml')
  ]);
  f['xl/styles.xml'] = est.xml;
  const tipo = 'application/vnd.openxmlformats-officedocument';
  return Ooxml.empaqueta(f, (r) {
    if (r.contains('/charts/')) return Grafico.tipoPieza;
    if (r.contains('/drawings/')) return '$tipo.drawing+xml';
    return '$tipo.spreadsheetml.${r.contains('/worksheets/') ? 'worksheet' : r.contains('comments') ? 'comments' : r.contains('styles') ? 'styles' : 'sheet.main'}+xml';
  });
}

// ──────────────────────────────── Abrir ────────────────────────────────

const _indexados = <int>[
  0x000000, 0xFFFFFF, 0xFF0000, 0x00FF00, 0x0000FF, 0xFFFF00, 0xFF00FF,
  0x00FFFF, //
  0x800000, 0x008000, 0x000080, 0x808000, 0x800080, 0x008080, 0xC0C0C0,
  0x808080,
  0x9999FF, 0x993366, 0xFFFFCC, 0xCCFFFF, 0x660066, 0xFF8080, 0x0066CC,
  0xCCCCFF,
  0x000080, 0xFF00FF, 0xFFFF00, 0x00FFFF, 0x800080, 0x800000, 0x008080,
  0x0000FF,
  0x00CCFF, 0xCCFFFF, 0xCCFFCC, 0xFFFF99, 0x99CCFF, 0xFF99CC, 0xCC99FF,
  0xFFCC99,
  0x3366FF, 0x33CCCC, 0x99CC00, 0xFFCC00, 0xFF9900, 0xFF6600, 0x666699,
  0x969696,
  0x003366, 0x339966, 0x003300, 0x333300, 0x993300, 0x993366, 0x333399,
  0x333333,
];

const _codigosFijos = {
  1: '0', 2: '0.00', 3: '#,##0', 4: '#,##0.00', 9: '0%', 10: '0.00%',
  11: '0.00E+00', //
  14: 'dd/mm/yyyy', 15: 'd-mmm-yy', 16: 'd-mmm', 17: 'mmm-yy', 18: 'h:mm AM/PM',
  19: 'h:mm:ss AM/PM', 20: 'hh:mm', 21: 'hh:mm:ss', 22: 'dd/mm/yyyy hh:mm',
  37: '#,##0;-#,##0', 38: '#,##0;[Red]-#,##0', 39: '#,##0.00;-#,##0.00',
  40: '#,##0.00;[Red]-#,##0.00', 45: 'mm:ss', 46: '[h]:mm:ss', 47: 'mm:ss',
  49: '@',
};

/// Los colores del tema de un archivo, en el orden en que los cita una hoja.
List<int> coloresTema(XmlElement? tema) {
  final e = tema?.dentro('clrScheme').firstOrNull;
  int c(String n) {
    final x = e?.hijo(n)?.childElements.firstOrNull;
    return deHex(x?.at('lastClr')) ?? deHex(x?.at('val')) ?? 0x111111;
  }

  return e == null
      ? const []
      : [
          for (final n in const [
            'lt1',
            'dk1',
            'lt2',
            'dk2',
            'accent1',
            'accent2',
            'accent3',
            'accent4',
            'accent5',
            'accent6',
            'hlink'
          ])
            c(n)
        ];
}

Libro abreXlsx(Uint8List bytes, String nombre) {
  final z = ZipDocumento(bytes, total: 900, pieza: 450);
  final libro = z.xml('xl/workbook.xml')?.rootElement;
  if (libro == null) throw DocumentoIlegible('No es una hoja de cálculo.');
  final rel = z.relaciones('xl/workbook.xml');
  String? id(XmlElement e) => e.attributes
      .where((a) => a.name.local == 'id' && a.name.prefix != null)
      .firstOrNull
      ?.value;
  final cadenas = [
    for (final s in z.xml('xl/sharedStrings.xml')?.rootElement.hijos('si') ??
        const <XmlElement>[])
      [
        for (final t in s.dentro('t'))
          if (t.parentElement?.n != 'rPh') t.innerText
      ].join()
  ];
  final tema = coloresTema(z
      .xml(z.nombres.where((n) => n.startsWith('xl/theme/')).firstOrNull ?? '')
      ?.rootElement);
  final est = z.xml('xl/styles.xml')?.rootElement;
  int? color(XmlElement? e) {
    if (e == null || e.at('auto') == '1') return null;
    int? c = deHex(e.at('rgb'));
    if (int.tryParse(e.at('theme') ?? '') case final i? when i < tema.length) {
      c = tema[i];
    }
    if (int.tryParse(e.at('indexed') ?? '') case final i? when i < 64) {
      c = _indexados[i < 8 ? i : i - 8];
    }
    final t = double.tryParse(e.at('tint') ?? '') ?? 0;
    return c == null || t == 0 ? c : mezcla(c, t > 0 ? 0xFFFFFF : 0, t.abs());
  }

  bool si(XmlElement? e) =>
      e != null && !const {'0', 'false', 'none'}.contains(e.at('val'));
  final propios = {
    for (final f
        in est?.hijo('numFmts')?.hijos('numFmt') ?? const <XmlElement>[])
      int.tryParse(f.at('numFmtId') ?? '') ?? -1: f.at('formatCode') ?? ''
  };
  List<XmlElement> lista(String n) =>
      est?.hijo(n)?.childElements.toList() ?? const [];
  Letra letra(XmlElement f) => Letra(
      negrita: si(f.hijo('b')) ? true : null,
      cursiva: si(f.hijo('i')),
      subrayado: si(f.hijo('u')),
      tachado: si(f.hijo('strike')),
      color: color(f.hijo('color')),
      familia: f.hijo('name')?.at('val'),
      cuerpo: double.tryParse(f.hijo('sz')?.at('val') ?? ''));
  final fuentes = [for (final f in lista('fonts')) letra(f)];
  // Lo que es igual que la letra normal del libro no se anota en cada celda.
  final normal = fuentes.firstOrNull ?? const Letra();
  for (var i = 0; i < fuentes.length; i++) {
    final f = fuentes[i];
    fuentes[i] = f.con(
        familia: f.familia == normal.familia ? null : f.familia,
        cuerpo: f.cuerpo == normal.cuerpo ? null : f.cuerpo,
        color: f.color == normal.color || f.color == 0 ? null : f.color);
  }
  final fondos = [
    for (final f in lista('fills'))
      switch (f.hijo('patternFill')) {
        final p?
            when !const {null, 'none', 'gray125'}
                .contains(p.at('patternType')) =>
          color(p.hijo('fgColor')) ?? color(p.hijo('bgColor')),
        _ => null
      }
  ];
  final bordes = [
    for (final b in lista('borders'))
      () {
        var n = 0, g = 1;
        int? c;
        for (final (lado, bit) in const [
          ('top', 1),
          ('right', 2),
          ('bottom', 4),
          ('left', 8),
          ('end', 2),
          ('start', 8)
        ]) {
          final e = b.hijo(lado), s = e?.at('style');
          if (s == null || s == 'none') continue;
          n |= bit;
          if (const {'medium', 'thick', 'double'}.contains(s)) g = 2;
          c ??= color(e!.hijo('color'));
        }
        return (n, g, c == 0 ? null : c);
      }()
  ];
  final formatos = [
    for (final x in lista('cellXfs'))
      () {
        int n(String a) => int.tryParse(x.at(a) ?? '') ?? 0;
        final al = x.hijo('alignment');
        final (b, g, cb) = n('borderId') < bordes.length
            ? bordes[n('borderId')]
            : (0, 1, null);
        final num = n('numFmtId');
        final codigo = propios[num] ?? _codigosFijos[num] ?? '';
        return FormatoCelda(
            letra: n('fontId') < fuentes.length
                ? fuentes[n('fontId')]
                : const Letra(),
            fondo: n('fillId') < fondos.length ? fondos[n('fillId')] : null,
            alinea: switch (al?.at('horizontal')) {
              'left' => Alinea.izquierda,
              'center' || 'centerContinuous' => Alinea.centro,
              'right' => Alinea.derecha,
              'justify' => Alinea.justificado,
              _ => null
            },
            vertical: switch (al?.at('vertical')) {
              'top' => -1,
              'center' => 0,
              _ => 1
            },
            ajusta: const {'1', 'true'}.contains(al?.at('wrapText')),
            numero: codigo.toLowerCase() == 'general' ? '' : codigo,
            bordes: b,
            grosor: g,
            colorBorde: cb);
      }()
  ];
  final dxfs = [
    for (final d in lista('dxfs'))
      color(d.dentro('bgColor').firstOrNull) ??
          color(d.dentro('fgColor').firstOrNull) ??
          0xFFCC80
  ];
  final desde1904 = libro
      .dentro('workbookPr')
      .any((e) => const {'1', 'true'}.contains(e.at('date1904')));

  var sinCalcular = 0, perdidos = 0, imagenes = 0;
  final hojas = <Hoja>[];
  for (final hoja in libro.dentro('sheet')) {
    final ruta = rel[id(hoja)] ?? '';
    if (z.tiene(ruta) && z.bytes(ruta) == null) {
      throw DocumentoIlegible(
          'La hoja «${hoja.at('name')}» es demasiado grande para abrirla.');
    }
    final (x, datos) = _sinDatos(z.texto(ruta) ?? '');
    if (x == null || x.n != 'worksheet') continue;
    final leidas = _leeCeldas(x, datos, cadenas, formatos, desde1904);
    var h = leidas.ponEn(hoja.at('name') ?? 'Hoja');
    sinCalcular += leidas.sinCalcular;

    Zona? zona(String? s) => s == null ? null : Zona.lee(s.trim());
    final relH = z.relaciones(ruta);
    final notas = <int, String>{};
    final rutaNotas = relH.values
        .where((v) => RegExp(r'comments\d*\.xml$').hasMatch(v))
        .firstOrNull;
    for (final c in z.xml(rutaNotas ?? '')?.rootElement.dentro('comment') ??
        const <XmlElement>[]) {
      final d = zona(c.at('ref'));
      if (d != null && d.c1 < maxColumnasHoja) {
        notas[Hoja.clave(d.f1, d.c1)] =
            [for (final t in c.dentro('t')) t.innerText].join();
      }
    }
    final condiciones = <Condicion>[];
    for (final c in x.hijos('conditionalFormatting')) {
      for (final e in c.hijos('cfRule')) {
        final regla = Regla.values
            .where((r) =>
                r.xml ==
                (e.at('type') == 'cellIs' ? e.at('operator') : e.at('type')))
            .firstOrNull;
        final fx = [
          for (final t in e.hijos('formula'))
            switch (Nodo.lee(t.innerText, ingles: true)) {
              Fijo(v: final String s) => s,
              Fijo(v: final double d) => escribirNumero(d),
              final n? => '=${n.escrita(ingles: false)}',
              _ => ''
            }
        ];
        final d = int.tryParse(e.at('dxfId') ?? '') ?? -1;
        for (final s in (c.at('sqref') ?? '').split(' ')) {
          final zn = zona(s);
          if (regla == null || zn == null) {
            perdidos++;
            continue;
          }
          condiciones.add(Condicion(
              zn,
              regla,
              regla == Regla.contiene
                  ? e.at('text') ?? ''
                  : fx.firstOrNull ?? '',
              fx.elementAtOrNull(1) ?? '',
              regla == Regla.escala
                  ? color(e.dentro('color').lastOrNull) ?? 0x81C784
                  : d >= 0 && d < dxfs.length
                      ? dxfs[d]
                      : 0xFFCC80));
        }
      }
    }
    var listas = h.listas;
    for (final d
        in x.dentro('dataValidation').where((e) => e.at('type') == 'list')) {
      final t = d.hijo('formula1')?.innerText ?? '';
      final op = switch (Nodo.lee(t, ingles: true)) {
        Fijo(v: final String s) => s.split(',').map((s) => s.trim()).toList(),
        Rango(:final a, :final b) when a.hoja == null => [
            for (final (f, c, _) in h
                .escritas(Zona.entre(a.fila, a.columna, b.fila, b.columna))
                .take(500))
              h.visto(f, c)
          ],
        _ => const <String>[]
      };
      if (op.isEmpty) continue;
      for (final s in (d.at('sqref') ?? '').split(' ')) {
        final zn = zona(s);
        if (zn != null) listas = listas.cambia(zn, (_) => op);
      }
    }
    final pane = x
        .dentro('pane')
        .where((e) => (e.at('state') ?? '').startsWith('frozen'))
        .firstOrNull;
    int fija(String a) => double.tryParse(pane?.at(a) ?? '')?.toInt() ?? 0;
    h = h.con(
        notas: notas,
        listas: listas,
        condiciones: condiciones,
        filasFijas: math.min(fija('ySplit'), 50),
        columnasFijas: math.min(fija('xSplit'), 20),
        colorPestana: color(x.hijo('sheetPr')?.hijo('tabColor')),
        uniones: [
          for (final e in x.hijo('mergeCells')?.hijos('mergeCell') ??
              const <XmlElement>[])
            if (zona(e.at('ref')) case final v?) v
        ]);
    // El filtro dice lo que se ve; aquí se guarda lo que no.
    if (x.hijo('autoFilter') case final a?) {
      if (zona(a.at('ref')) case final zf?) {
        final filtrados = <int, Set<String>>{};
        var otro = false;
        for (final fc in a.hijos('filterColumn')) {
          final c = zf.c1 + (int.tryParse(fc.at('colId') ?? '') ?? 0);
          final fs = fc.hijo('filters');
          if (fs == null || fs.hijo('dateGroupItem') != null) {
            otro = true;
            continue;
          }
          final ver = {
            for (final e in fs.hijos('filter')) e.at('val') ?? '',
            if (fs.at('blank') == '1') ''
          };
          filtrados[c] = {
            for (var f = zf.f1 + 1; f <= math.min(zf.f2, h.filas - 1); f++)
              h.visto(f, c),
            if (zf.f2 >= h.filas) ''
          }..removeAll(ver);
        }
        h = h.con(
            filtro: zf,
            filtrados: filtrados,
            filasOcultas:
                otro ? null : h.filasOcultas.pon(zf.f1 + 1, zf.f2, false));
      }
    }
    // Gráficos.
    final graficos = <GraficoHoja>[];
    final rutaD =
        relH.values.where((v) => v.contains('/drawings/drawing')).firstOrNull;
    if (z.xml(rutaD ?? '')?.rootElement case final d?) {
      final relD = z.relaciones(rutaD!);
      for (final a in d.childElements) {
        if (a.dentro('pic').isNotEmpty) imagenes++;
        final g = Grafico.lee(z
            .xml(relD[id(a.dentro('chart').firstOrNull ?? a)] ?? '')
            ?.rootElement);
        if (g == null) {
          if (a.dentro('graphicFrame').isNotEmpty) perdidos++;
          continue;
        }
        final de = _datosDe(g.refs, h.titulo);
        if (de == null) {
          perdidos++;
          continue;
        }
        double n(XmlElement? e, String k) =>
            double.tryParse(e?.hijo(k)?.innerText ?? '') ?? 0;
        (double, double) punto(XmlElement? e) {
          int en(String k, int tope) => n(e, k).clamp(0, tope - 1).toInt();
          return (
            h.sitiosColumnas.inicio(en('col', maxColumnasHoja)) +
                n(e, 'colOff') / _emu,
            h.sitiosFilas.inicio(en('row', maxFilasHoja)) +
                n(e, 'rowOff') / _emu
          );
        }

        final (px, py) = punto(a.hijo('from'));
        final ext = a.hijo('ext');
        var w = (double.tryParse(ext?.at('cx') ?? '') ?? 0) / _emu,
            al = (double.tryParse(ext?.at('cy') ?? '') ?? 0) / _emu;
        if (a.hijo('to') case final t?) {
          final (qx, qy) = punto(t);
          w = qx - px;
          al = qy - py;
        }
        graficos.add(GraficoHoja(de.zona, g.grafico,
            cabecera: de.cabecera,
            categorias: de.categorias,
            enFilas: de.enFilas,
            x: px,
            y: py,
            ancho: w < 80 ? 420 : w,
            alto: al < 60 ? 260 : al));
      }
    }
    hojas.add(h.con(graficos: graficos));
  }
  if (hojas.isEmpty) throw DocumentoIlegible('No se pudo leer ninguna hoja.');
  return Libro(hojas,
      actual: int.tryParse(
              libro.dentro('workbookView').firstOrNull?.at('activeTab') ??
                  '') ??
          0,
      titulo: nombre,
      avisos: [
        if (sinCalcular > 0)
          '$sinCalcular fórmulas usan algo que LILI no calcula y se han quedado con su valor.',
        if (imagenes > 0)
          'Las $imagenes imágenes del original no se conservan.',
        if (perdidos > 0)
          '$perdidos gráficos o condiciones del original no se conservan.',
        if (z.nombres.any((n) => n.contains('pivotTable')))
          'Las tablas dinámicas se quedan con sus valores.',
        if (z.nombres.any((n) => n.endsWith('vbaProject.bin')))
          'Las macros no se conservan.',
      ]);
}

/// Las columnas, las filas y las celdas. Un formato de columna o de fila entera va en
/// ella; en las celdas, solo lo que se aparta.
void _escribeCeldas(
    StringBuffer b, Hoja h, _Estilos est, String Function(Nodo) formula) {
  final altoBase = h.altos.ultimo, ocultaBase = h.filasTapadas.ultimo;
  b.write('<sheetFormatPr defaultColWidth="${_ancho(Hoja.anchoNormal)}" '
      'defaultRowHeight="${altoBase == null ? 15 : (altoBase * .75).toStringAsFixed(2)}"'
      '${altoBase == null ? '' : ' customHeight="1"'}${ocultaBase ? ' zeroHeight="1"' : ''}/>');

  final grupos = h.formatos.columnas.todos.toList();
  final columnas = Tramos.junta(
      Tramos.junta(
          Tramos.todo(maxColumnasHoja, Hoja.anchoNormal)
              .con({for (var c = 0; c < h.columnas; c++) c: h.anchoDe(c)}),
          Tramos.junta(
              h.anchos, h.columnasOcultas, (double? a, bool no) => (a, no)),
          (double a, (double?, bool) x) => (x.$1 ?? a, x.$2)),
      h.formatos.columnas,
      ((double, bool) a, Tramos<FormatoCelda> t) => (a.$1, a.$2, t.ultimo));
  final cols = StringBuffer();
  for (final (a, z, (w, no, fo)) in columnas.todos) {
    if (w == Hoja.anchoNormal && !no && fo == FormatoCelda.liso) continue;
    cols.write(
        '<col min="${a + 1}" max="${z + 1}" width="${_ancho(w)}" customWidth="1"'
        '${fo == FormatoCelda.liso ? '' : ' style="${est.de(fo, fo.numero)}"'}${no ? ' hidden="1"' : ''}/>');
  }
  if (cols.isNotEmpty) b.write('<cols>$cols</cols>');

  // Lo que hay en la última columna es de la fila entera.
  final deFila = grupos.last.$3;
  bool suya(int f) => deFila[f] != deFila.ultimo;
  final sueltos = [
    for (final g in grupos)
      if (!g.$3.uniforme || !deFila.uniforme) g
  ];
  Tramos<bool> o(Tramos<bool> a, Tramos<bool> b) =>
      Tramos.junta(a, b, (bool x, bool y) => x || y);
  var filas = Tramos.de(
      maxFilasHoja, false, h.celdas.todas.map((e) => (e.$1, e.$1, true)));
  for (final g in sueltos) {
    final t = g.$3;
    filas = o(filas, t.como((v) => v != t.ultimo));
  }
  filas = o(filas, h.altos.como((a) => a != altoBase));
  filas = o(filas, h.filasTapadas.como((x) => x != ocultaBase));

  b.write('<sheetData>');
  for (final (a, z, si) in filas.todos) {
    if (!si) continue;
    for (var f = a; f <= z; f++) {
      final fila = h.celdas.fila(f), entera = suya(f);
      final alto = h.altos[f] ??
          (altoBase != null || h.altoDe(f) > Hoja.altoNormal
              ? h.altoDe(f)
              : null);
      b.write('<row r="${f + 1}"');
      if (entera) {
        b.write(' s="${est.de(deFila[f], deFila[f].numero)}" customFormat="1"');
      }
      if (alto != null) {
        b.write(' ht="${(alto * .75).toStringAsFixed(2)}" customHeight="1"');
      }
      if (h.filasTapadas[f]) b.write(' hidden="1"');
      b.write('>');
      void celda(int c, String t) {
        final fo = h.formato(f, c);
        final s = est.de(fo, t.isEmpty ? fo.numero : h.codigoDeCelda(f, c));
        b.write('<c r="${letraColumna(c)}${f + 1}" s="$s"');
        if (t.isEmpty) return b.write('/>');
        final nodo = h.nodo(f, c), v = h.valor(f, c);
        final fx = nodo == null ? '' : '<f>${Ooxml.texto(formula(nodo))}</f>';
        b.write(switch (v) {
          double d => '>$fx<v>$d</v></c>',
          bool x => ' t="b">$fx<v>${x ? 1 : 0}</v></c>',
          ErrorHoja() when nodo != null => ' t="e">$fx<v>${v.clave}</v></c>',
          _ when nodo != null => ' t="str">$fx<v>${Ooxml.texto('$v')}</v></c>',
          _ =>
            ' t="inlineStr"><is><t xml:space="preserve">${Ooxml.texto(v is String ? v : t)}</t></is></c>',
        });
      }

      // Las celdas sin texto que no se ven como su fila o su columna.
      final aparte = [
        for (final (c1, c2, t) in sueltos)
          if (t[f] != (entera ? deFila[f] : t.ultimo)) (c1, c2)
      ];
      if (aparte.isEmpty) {
        for (final (c, t) in fila.todas) {
          celda(c, t);
        }
      } else {
        final cs = {
          for (final (c, _) in fila.todas) c,
          for (final (c1, c2) in aparte)
            for (var c = c1; c <= c2; c++) c
        }.toList()
          ..sort();
        for (final c in cs) {
          celda(c, fila[c]);
        }
      }
      b.write('</row>');
    }
  }
  b.write('</sheetData>');
}

String _ancho(double w) => ((w - 5) / 7).toStringAsFixed(2);

/// La hoja sin sus celdas, que van aparte: un millón de filas no cabe en memoria como árbol.
(XmlElement?, String) _sinDatos(String t) {
  var datos = '';
  final m = RegExp(r'<((?:\w+:)?)sheetData(?:\s[^>]*)?(/?)>').firstMatch(t);
  if (m != null && m[2] != '/') {
    final fin = t.indexOf('</${m[1]}sheetData', m.end);
    if (fin > 0) {
      datos = t.substring(m.end, fin);
      t = t.replaceRange(m.end, fin, '');
    }
  }
  try {
    return (
      XmlDocument.parse(t.startsWith('\uFEFF') ? t.substring(1) : t)
          .rootElement,
      datos
    );
  } on XmlException {
    return (null, '');
  }
}

/// Recorre las etiquetas de un XML una a una, sin guardar nada.
class _Etiquetas {
  final String s;
  int _i = 0, _a = 0, _b = 0;
  _Etiquetas(this.s);

  /// Lo que hay entre la etiqueta de antes y esta, y su nombre sin prefijo.
  String texto = '', nombre = '';
  bool cierra = false, vacia = false;

  bool sigue() {
    final t = StringBuffer();
    while (true) {
      final j = s.indexOf('<', _i);
      if (j < 0) return false;
      t.write(_sin(s.substring(_i, j)));
      if (s.startsWith('<!--', j)) {
        _i = _tras('-->', j);
      } else if (s.startsWith('<![CDATA[', j)) {
        _i = _tras(']]>', j);
        t.write(s.substring(j + 9, math.max(j + 9, _i - 3)));
      } else if (s.startsWith('<?', j)) {
        _i = _tras('?>', j);
      } else {
        _i = j;
        break;
      }
    }
    texto = '$t';
    var k = _i + 1;
    cierra = k < s.length && s.codeUnitAt(k) == 0x2F;
    if (cierra) k++;
    var n = k;
    for (; k < s.length; k++) {
      final u = s.codeUnitAt(k);
      if (u == 0x3A) n = k + 1;
      if (u <= 0x20 || u == 0x3E || u == 0x2F) break;
    }
    nombre = s.substring(n, k);
    _a = k;
    var comilla = 0;
    for (; k < s.length; k++) {
      final u = s.codeUnitAt(k);
      if (comilla != 0) {
        if (u == comilla) comilla = 0;
      } else if (u == 0x22 || u == 0x27) {
        comilla = u;
      } else if (u == 0x3E) {
        break;
      }
    }
    _b = k;
    vacia = !cierra && k > 0 && s.codeUnitAt(k - 1) == 0x2F;
    _i = math.min(k + 1, s.length);
    return k < s.length;
  }

  int _tras(String que, int de) {
    final k = s.indexOf(que, de);
    return k < 0 ? s.length : k + que.length;
  }

  String? at(String n) {
    var k = _a;
    while (k < _b) {
      while (k < _b && s.codeUnitAt(k) <= 0x20) {
        k++;
      }
      final d = k;
      while (k < _b && s.codeUnitAt(k) != 0x3D) {
        k++;
      }
      final esta = k - d == n.length && s.startsWith(n, d);
      while (k < _b && s.codeUnitAt(k) != 0x22 && s.codeUnitAt(k) != 0x27) {
        k++;
      }
      if (k >= _b) return null;
      final fin = s.indexOf(s[k], k + 1);
      if (esta) return _sin(s.substring(k + 1, fin));
      k = fin + 1;
    }
    return null;
  }

  static String _sin(String t) => !t.contains('&')
      ? t
      : t.replaceAllMapped(RegExp(r'&(?:#(\d+)|#x([0-9A-Fa-f]+)|(\w+));'), (m) {
          final n = m[1] != null
              ? int.tryParse(m[1]!)
              : m[2] != null
                  ? int.tryParse(m[2]!, radix: 16)
                  : null;
          if (n != null) return n <= 0x10FFFF ? String.fromCharCode(n) : '';
          return const {
                'lt': '<', 'gt': '>', 'amp': '&', 'quot': '"', 'apos': "'" //
              }[m[3]] ??
              m[0]!;
        });
}

/// Lo que se va leyendo de una hoja.
class _Leidas {
  final filas = <(int, FilaCeldas)>[];
  var sinCalcular = 0;

  /// Por columnas: el formato de sus celdas, en tramos de filas.
  final celdas = <int, List<(int, int, FormatoCelda)>>{};
  final deFila = <(int, int, FormatoCelda?)>[];
  final altos = <(int, int, double?)>[];
  final ocultas = <int, bool>{};
  double? altoBase;
  var ocultaBase = false, desorden = false;
  Tramos<double?> anchos = Tramos.todo(maxColumnasHoja, null);
  Tramos<bool> columnasOcultas = Tramos.todo(maxColumnasHoja, false);
  Tramos<FormatoCelda> deColumna =
      Tramos.todo(maxColumnasHoja, FormatoCelda.liso);

  void formato(int f, int c, FormatoCelda fo) {
    final l = celdas[c] ??= [];
    if (l.isNotEmpty && l.last.$2 == f - 1 && l.last.$3 == fo) {
      l.last = (l.last.$1, f, fo);
    } else {
      l.add((f, f, fo));
    }
  }

  Hoja ponEn(String nombre) {
    if (desorden) {
      filas.sort((a, b) => a.$1 - b.$1);
      deFila.sort((a, b) => a.$1 - b.$1);
      altos.sort((a, b) => a.$1 - b.$1);
      for (final l in celdas.values) {
        l.sort((a, b) => a.$1 - b.$1);
      }
    }
    final porFila = Tramos<FormatoCelda?>.de(maxFilasHoja, null, deFila);
    var capa = deColumna.como((v) => porFila.como((x) => x ?? v));
    capa = capa.con({
      for (final e in celdas.entries)
        e.key: Tramos.junta(
            capa[e.key],
            Tramos<FormatoCelda?>.de(maxFilasHoja, null, e.value),
            (FormatoCelda a, FormatoCelda? b) => b ?? a)
    });
    // Las filas que faltan llevan la base; las que están, lo suyo.
    return Hoja.celdas(nombre, Celdas.de(filas)).con(
        formatos: Capa.por(capa, FormatoCelda.liso),
        anchos: anchos,
        columnasOcultas: columnasOcultas,
        altos: Tramos.de(maxFilasHoja, altoBase, altos),
        filasOcultas: Tramos.todo(maxFilasHoja, ocultaBase).con(ocultas));
  }
}

_Leidas _leeCeldas(XmlElement x, String datos, List<String> cadenas,
    List<FormatoCelda> formatos, bool desde1904) {
  final r = _Leidas();
  FormatoCelda estilo(String? s) {
    final i = int.tryParse(s ?? '') ?? 0;
    return i >= 0 && i < formatos.length ? formatos[i] : FormatoCelda.liso;
  }

  final base = x.hijo('sheetFormatPr');
  double? alto(String? ht) => switch (double.tryParse(ht ?? '')) {
        final h? => (h / .75).clamp(8.0, 800.0),
        _ => null
      };
  bool si(String? v) => v == '1' || v == 'true';
  if (si(base?.at('customHeight'))) {
    r.altoBase = alto(base?.at('defaultRowHeight'));
  }
  r.ocultaBase = si(base?.at('zeroHeight'));
  for (final c in x.hijo('cols')?.hijos('col') ?? const <XmlElement>[]) {
    final a = (int.tryParse(c.at('min') ?? '') ?? 1) - 1;
    final b = (int.tryParse(c.at('max') ?? '') ?? 1) - 1;
    if (a < 0) continue;
    final w = double.tryParse(c.at('width') ?? '');
    if (w != null && w > 0) {
      r.anchos = r.anchos.pon(a, b, (w * 7 + 5).clamp(20.0, 900.0));
    }
    if (si(c.at('hidden'))) {
      r.columnasOcultas = r.columnasOcultas.pon(a, b, true);
    }
    if (c.at('style') case final s?) {
      r.deColumna = r.deColumna.pon(a, b, estilo(s));
    }
  }

  final compartidas = <String, (String, int, int)>{};
  final t = _Etiquetas(datos);
  var f = -1, c = -1;
  var fila = <(int, String)>[];
  void acaba() {
    if (fila.isNotEmpty) r.filas.add((f, FilaCeldas.de(fila)));
    fila = [];
  }

  while (t.sigue()) {
    if (t.nombre == 'row') {
      acaba();
      if (t.cierra) continue;
      final antes = f;
      f = (int.tryParse(t.at('r') ?? '') ?? f + 2) - 1;
      if (f <= antes) r.desorden = true;
      c = -1;
      if (f < 0 || f >= maxFilasHoja) continue;
      final no = si(t.at('hidden'));
      if (no != r.ocultaBase) r.ocultas[f] = no;
      final suyo = si(t.at('customHeight')) ? alto(t.at('ht')) : null;
      if (suyo != null) r.altos.add((f, f, suyo));
      if (si(t.at('customFormat'))) r.deFila.add((f, f, estilo(t.at('s'))));
      continue;
    }
    if (t.nombre != 'c' || t.cierra) continue;
    // Una celda, con su fórmula, su valor o su texto.
    final en = t.at('r') ?? '';
    var col = 0, k = 0;
    for (; k < en.length; k++) {
      final u = en.codeUnitAt(k);
      if (u < 65 || u > 90) break;
      col = col * 26 + u - 64;
    }
    c = k == 0 ? c + 1 : col - 1;
    final fo = estilo(t.at('s')), tipo = t.at('t') ?? 'n';
    var v = '', dentro = '';
    String? formula, si0, clase;
    if (!t.vacia) {
      var fonetica = false;
      while (t.sigue() && !(t.cierra && t.nombre == 'c')) {
        if (t.nombre == 'f') {
          if (t.cierra) {
            formula = t.texto;
          } else {
            formula = '';
            clase = t.at('t');
            si0 = t.at('si');
          }
        } else if (t.nombre == 'v' && t.cierra) {
          v = t.texto;
        } else if (t.nombre == 'rPh') {
          fonetica = !t.cierra;
        } else if (t.nombre == 't' && t.cierra && !fonetica) {
          dentro += t.texto;
        }
      }
    }
    final n = double.tryParse(v);
    String constante() {
      switch (tipo) {
        case 's':
          final i = int.tryParse(v) ?? -1;
          return i >= 0 && i < cadenas.length ? cadenas[i] : '';
        case 'inlineStr':
          return dentro;
        case 'b':
          return v == '1' ? 'VERDADERO' : 'FALSO';
        case 'n' when n != null:
          if (esFormatoFecha(fo.numero)) {
            final d = desde1904 ? n + 1462 : n;
            final hora = d != d.floorToDouble();
            return conFormato(
                    d,
                    d < 1
                        ? 'hh:mm:ss'
                        : hora
                            ? 'dd/mm/yyyy hh:mm:ss'
                            : 'dd/mm/yyyy')!
                .replaceFirst(RegExp(r'(?<=:\d\d):00$'), '');
          }
          final t =
              n == n.roundToDouble() && n.abs() < 1e15 ? '${n.toInt()}' : '$n';
          // En una celda con % se escribe «20 %», no «0,2».
          if (fo.numero.contains('%')) {
            return '${escribirNumero(double.parse((n * 100).toStringAsPrecision(12))).replaceAll('.', '')} %';
          }
          return t.replaceFirst('.', ',');
      }
      return v;
    }

    var texto = constante();
    if (formula != null) {
      if (clase == 'shared') {
        final clave = si0 ?? '';
        if (formula.isNotEmpty) {
          compartidas[clave] = (
            Nodo.lee(formula, ingles: true)?.escrita(ingles: false) ?? '',
            f,
            c
          );
        } else if (compartidas[clave] case (final t, final f0, final c0)?
            when t.isNotEmpty) {
          formula = Nodo.lee(Hoja.lleva('=$t', f - f0, c - c0))!
              .escrita(ingles: true);
        }
      }
      final nodo = formula.isEmpty ? null : Nodo.lee(formula, ingles: true);
      if (nodo != null && clase != 'array') {
        texto = '=${nodo.escrita(ingles: false)}';
      } else {
        r.sinCalcular++;
      }
    } else if (const {'s', 'inlineStr', 'str'}.contains(tipo) &&
        texto.isNotEmpty &&
        fo.numero != '@' &&
        (texto.startsWith('=') ||
            texto.startsWith("'") ||
            leerNumero(texto) != null ||
            leerFecha(texto) != null)) {
      // Un texto que parece un número sigue siendo texto.
      texto = "'$texto";
    }
    // Cortarla y guardarla encima perdería datos.
    if (f < 0 || f >= maxFilasHoja || c >= maxColumnasHoja) {
      if (texto.isEmpty) continue;
      throw DocumentoIlegible(
          'La hoja es demasiado grande: el máximo son $maxFilasHoja filas y $maxColumnasHoja columnas.');
    }
    r.formato(f, c, fo);
    texto = texto.trim();
    if (texto.isNotEmpty) fila.add((c, texto));
  }
  acaba();
  return r;
}

/// La zona de la que sale un gráfico, si sus series están juntas.
({Zona zona, bool cabecera, bool categorias, bool enFilas})? _datosDe(
    List<(String?, String?, String?)> refs, String hoja) {
  Zona? lee(String? s) {
    if (s == null) return null;
    final n = Nodo.lee(s, ingles: true);
    final h = switch (n) { Ref r => r.hoja, Rango r => r.a.hoja, _ => null };
    if (h != null && h.toLowerCase() != hoja.toLowerCase()) return null;
    return switch (n) {
      Ref r => Zona.celda(r.fila, r.columna),
      Rango r => Zona.entre(r.a.fila, r.a.columna, r.b.fila, r.b.columna),
      _ => null
    };
  }

  final v = [for (final r in refs) lee(r.$3)];
  if (v.isEmpty || v.any((z) => z == null)) return null;
  final a = v.first!;
  final filas = a.alto == 1 && a.ancho > 1;
  var z = a;
  for (final (i, x) in v.indexed) {
    final toca = filas
        ? x!.f1 == a.f1 + i && x.c1 == a.c1 && x.c2 == a.c2 && x.alto == 1
        : x!.c1 == a.c1 + i && x.f1 == a.f1 && x.f2 == a.f2 && x.ancho == 1;
    if (!toca) return null;
    z = z.con(x);
  }
  final cat = lee(refs.first.$2), nom = lee(refs.first.$1);
  final conCat = cat != null &&
      (filas
          ? cat.f1 == a.f1 - 1 && cat.c1 == a.c1
          : cat.c1 == a.c1 - 1 && cat.f1 == a.f1);
  final conNom =
      nom != null && (filas ? nom.c1 == a.c1 - 1 : nom.f1 == a.f1 - 1);
  // Unas categorías que están en otra parte no se pueden citar: mejor no perderlas en silencio.
  if (cat != null && !conCat) return null;
  if (conCat) {
    z = z.con(filas
        ? Zona(z.f1 - 1, z.c1, z.f2, z.c2)
        : Zona(z.f1, z.c1 - 1, z.f2, z.c2));
  }
  if (conNom) {
    z = z.con(filas
        ? Zona(z.f1, z.c1 - 1, z.f2, z.c2)
        : Zona(z.f1 - 1, z.c1, z.f2, z.c2));
  }
  return (zona: z, cabecera: conNom, categorias: conCat, enFilas: filas);
}
