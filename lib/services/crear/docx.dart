// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/docx.dart
//
// El documento en su archivo, y al revés.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../documentos/lector_office.dart';
import 'documento.dart';
import 'edicion.dart';
import 'estilo.dart';
import 'grafico.dart';
import 'hoja.dart';
import 'letras.dart';
import 'libro.dart';
import 'maqueta.dart';
import 'lienzo.dart';
import 'obra.dart';
import 'xlsx.dart';

const _ns =
    'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"';

int _tw(double pt) => (pt * 20).round();
int emu(double pt) => (pt * 12700).round();
String _w(String e, Object v) => '<w:$e w:val="$v"/>';

/// Los datos de un gráfico como hoja de cálculo, para poder cambiarlos en otro programa.
Uint8List libroDe(Grafico g) => Libro([Hoja('Hoja1', g.tabla)]).xlsx();

/// Los enlaces de una pieza que salen del archivo: id → dirección.
Map<String, String> enlacesDe(ZipDocumento z, String pieza) {
  final i = pieza.lastIndexOf('/');
  final x =
      z.xml('${pieza.substring(0, i)}/_rels/${pieza.substring(i + 1)}.rels');
  return {
    for (final r in x?.rootElement.childElements ?? const <XmlElement>[])
      if (r.getAttribute('TargetMode') == 'External')
        r.getAttribute('Id') ?? '': r.getAttribute('Target') ?? ''
  };
}

/// Solo se siguen los enlaces a páginas y correos.
bool enlaceSeguro(String? e) =>
    e != null &&
    RegExp(r'^(https?://|mailto:)', caseSensitive: false).hasMatch(e);

String _rpr(Letra l, {bool enlace = false}) {
  final b = StringBuffer();
  if (l.familia case final f?) {
    final n = Ooxml.texto(f);
    b.write('<w:rFonts w:ascii="$n" w:hAnsi="$n" w:cs="$n"/>');
  }
  if (l.negrita != null) b.write(l.negrita! ? '<w:b/>' : '<w:b w:val="0"/>');
  if (l.cursiva) b.write('<w:i/>');
  if (l.tachado) b.write('<w:strike/>');
  if (l.color ?? (enlace ? 0x1565C0 : null) case final c?) {
    b.write(_w('color', hex(c)));
  }
  if (l.cuerpo case final c?) b.write(_w('sz', (c * 2).round()));
  if (l.subrayado || enlace) b.write(_w('u', 'single'));
  if (l.resalte case final c?) {
    b.write('<w:shd w:val="clear" w:color="auto" w:fill="${hex(c)}"/>');
  }
  if (l.altura != 0) {
    b.write(_w('vertAlign', l.altura > 0 ? 'superscript' : 'subscript'));
  }
  return b.isEmpty ? '' : '<w:rPr>$b</w:rPr>';
}

Uint8List guardaDocx(Documento d) {
  final rel = <(String, String)>[
    ('styles', 'styles.xml'), ('numbering', 'numbering.xml'),
    ('settings', 'settings.xml') //
  ];
  final f = <String, Object>{};
  final imagenes = <Uint8List, int>{};
  var graficos = 0, dibujos = 0;
  int relacion(String tipo, String a) {
    final i = rel.indexOf((tipo, a));
    if (i >= 0) return i + 1;
    rel.add((tipo, a));
    return rel.length;
  }

  String trozos(Rico r, {bool negrita = false}) {
    final b = StringBuffer();
    for (final t in r.tramos) {
      final enlace = enlaceSeguro(t.letra.enlace) ? t.letra.enlace : null;
      final le = negrita && t.letra.negrita == null
          ? t.letra.con(negrita: true)
          : t.letra;
      final x = StringBuffer('<w:r>${_rpr(le, enlace: enlace != null)}');
      for (final m in RegExp(r'\n|\t|[^\n\t]+').allMatches(t.t)) {
        x.write(switch (m[0]) {
          '\n' => '<w:br/>',
          '\t' => '<w:tab/>',
          final s => '<w:t xml:space="preserve">${Ooxml.texto(s!)}</w:t>'
        });
      }
      x.write('</w:r>');
      b.write(enlace == null
          ? x
          : '<w:hyperlink r:id="rId${relacion('hyperlink', enlace)}">$x</w:hyperlink>');
    }
    return '$b';
  }

  String dibujo(double w, double h, String que, String uri, String nombre,
      String descripcion) {
    dibujos++;
    return '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent cx="${emu(w)}" cy="${emu(h)}"/>'
        '<wp:docPr id="$dibujos" name="$nombre $dibujos" descr="${Ooxml.texto(descripcion)}"/>'
        '<a:graphic><a:graphicData uri="$uri">$que</a:graphicData></a:graphic></wp:inline></w:drawing></w:r>';
  }

  final cuerpo = StringBuffer();
  // Cada lista numerada empieza en 1: la 1 es la de puntos.
  var listas = 1, enLista = false;
  final util = d.pagina.util;
  final nums = Maqueta.numeros(d.parrafos);
  for (final (i, p) in d.parrafos.indexed) {
    final forma =
        d.formas[p.tipo] ?? d.formas[TipoParrafo.texto] ?? const Forma(Letra());
    String ppr({int num = 0}) {
      final b = StringBuffer();
      if (p.tipo.estilo.isNotEmpty && p.tipo != TipoParrafo.texto) {
        b.write(_w('pStyle', p.tipo.estilo));
      }
      if (num > 0) {
        b.write('<w:numPr>${_w('ilvl', p.nivel)}${_w('numId', num)}</w:numPr>');
      }
      if (p.fondo case final c?) {
        b.write('<w:shd w:val="clear" w:color="auto" w:fill="${hex(c)}"/>');
      }
      if (p.antes != null || p.despues != null || p.interlinea != null) {
        b.write(
            '<w:spacing${p.antes == null ? '' : ' w:before="${_tw(p.antes!)}"'}${p.despues == null ? '' : ' w:after="${_tw(p.despues!)}"'}'
            '${p.interlinea == null ? '' : ' w:line="${(p.interlinea! * 240).round()}" w:lineRule="auto"'}/>');
      }
      if (num == 0 && p.nivel > 0) {
        b.write(
            '<w:ind w:left="${_tw((p.nivel + (p.tipo == TipoParrafo.cita ? 1 : 0)) * Maqueta.sangria)}"/>');
      }
      final al = p.alinea ??
          (p.tipo.conTexto
              ? null
              : p.tabla == null
                  ? Alinea.centro
                  : null);
      if (al != null && !(p.tipo.conTexto && al == forma.alinea)) {
        b.write(_w('jc', al.w));
      }
      return b.isEmpty ? '' : '<w:pPr>$b</w:pPr>';
    }

    switch (p.tipo) {
      case TipoParrafo.salto:
        cuerpo.write('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
      case TipoParrafo.indice:
        cuerpo.write(_indice(d));
      case TipoParrafo.imagen:
        final g = p.imagen!, w = (util - p.nivel * Maqueta.sangria) * p.ancho;
        final n = imagenes[g.bytes] ??= imagenes.length + 1;
        final ext = Ooxml.extension(g.bytes) ?? 'png';
        f['word/media/imagen$n.$ext'] = g.bytes;
        final r = relacion('image', 'media/imagen$n.$ext');
        cuerpo.write(
            '<w:p>${ppr()}${dibujo(w, w * g.proporcion, '<pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
                '<pic:nvPicPr><pic:cNvPr id="0" name="imagen$n"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip r:embed="rId$r"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
                '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="${emu(w)}" cy="${emu(w * g.proporcion)}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>', 'http://schemas.openxmlformats.org/drawingml/2006/picture', 'Imagen', g.descripcion)}</w:p>');
      case TipoParrafo.grafico:
        graficos++;
        final w = (util - p.nivel * Maqueta.sangria) * p.ancho;
        f['word/charts/chart$graficos.xml'] = p.grafico!.xml(libro: true);
        f['word/charts/_rels/chart$graficos.xml.rels'] =
            Ooxml.relaciones([('package', '../embeddings/hoja$graficos.xlsx')]);
        f['word/embeddings/hoja$graficos.xlsx'] = libroDe(p.grafico!);
        final r = relacion('chart', 'charts/chart$graficos.xml');
        cuerpo.write(
            '<w:p>${ppr()}${dibujo(w, w * .6, '<c:chart xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" r:id="rId$r"/>', 'http://schemas.openxmlformats.org/drawingml/2006/chart', 'Gráfico', p.grafico!.titulo)}</w:p>');
      case TipoParrafo.tabla:
        final t = p.tabla!, margen = p.nivel * Maqueta.sangria;
        final w = [for (final a in t.anchos) _tw(a * (util - margen))];
        cuerpo.write(
            '<w:tbl><w:tblPr><w:tblW w:w="${w.fold(0, (a, b) => a + b)}" w:type="dxa"/>'
            '${margen > 0 ? '<w:tblInd w:w="${_tw(margen)}" w:type="dxa"/>' : ''}'
            '<w:tblBorders>${[
          'top',
          'left',
          'bottom',
          'right',
          'insideH',
          'insideV'
        ].map((l) => t.borde == null ? '<w:$l w:val="nil"/>' : '<w:$l w:val="single" w:sz="4" w:space="0" w:color="${hex(t.borde!)}"/>').join()}</w:tblBorders>'
            '<w:tblLayout w:type="fixed"/><w:tblCellMar><w:left w:w="100" w:type="dxa"/><w:right w:w="100" w:type="dxa"/></w:tblCellMar></w:tblPr>'
            '<w:tblGrid>${w.map((x) => '<w:gridCol w:w="$x"/>').join()}</w:tblGrid>');
        for (final (k, fila) in t.filas.indexed) {
          final cab = k == 0 && t.cabecera;
          cuerpo.write('<w:tr>${cab ? '<w:trPr><w:tblHeader/></w:trPr>' : ''}');
          var col = 0;
          for (final c in fila) {
            final cw = w.skip(col).take(c.columnas).fold(0, (a, b) => a + b);
            col += c.columnas;
            cuerpo.write(
                '<w:tc><w:tcPr><w:tcW w:w="$cw" w:type="dxa"/>${c.columnas > 1 ? _w('gridSpan', c.columnas) : ''}'
                '${c.fondo == null ? '' : '<w:shd w:val="clear" w:color="auto" w:fill="${hex(c.fondo!)}"/>'}</w:tcPr>'
                '<w:p><w:pPr><w:spacing w:before="40" w:after="40" w:line="240" w:lineRule="auto"/>${c.alinea == null ? '' : _w('jc', c.alinea!.w)}</w:pPr>${trozos(c.rico, negrita: cab)}</w:p></w:tc>');
          }
          cuerpo.write('</w:tr>');
        }
        cuerpo.write('</w:tbl>');
        // El formato necesita un párrafo entre dos tablas y al final.
        if (i + 1 >= d.parrafos.length || !d.parrafos[i + 1].tipo.conTexto) {
          cuerpo.write('<w:p><w:pPr><w:spacing w:after="0"/></w:pPr></w:p>');
        }
      default:
        if (p.tipo == TipoParrafo.numero && nums[i] == 1 && p.nivel == 0) {
          listas++;
          enLista = true;
        } else if (!p.tipo.esLista) {
          enLista = false;
        } else if (p.tipo == TipoParrafo.numero && !enLista) {
          listas++;
          enLista = true;
        }
        final num = switch (p.tipo) {
          TipoParrafo.punto => 1,
          TipoParrafo.numero => listas,
          _ => 0
        };
        cuerpo.write('<w:p>${ppr(num: num)}${trozos(p.rico)}</w:p>');
    }
  }

  // ── Estilos ──
  final normal =
      d.formas[TipoParrafo.texto] ?? formasNormales[TipoParrafo.texto]!;
  String estilo(TipoParrafo t, String nombre) {
    final x = d.formas[t] ?? formasNormales[t]!;
    final base = t == TipoParrafo.texto;
    // Solo lo que cambia respecto al normal.
    var le = x.letra;
    if (!base) {
      le = le.con(
          familia: le.familia == normal.letra.familia ? null : le.familia,
          cuerpo: le.cuerpo == normal.letra.cuerpo ? null : le.cuerpo);
    }
    return '<w:style w:type="paragraph"${base ? ' w:default="1"' : ''} w:styleId="${t.estilo}"><w:name w:val="$nombre"/>'
        '${base ? '' : '<w:basedOn w:val="Normal"/><w:next w:val="${t.esLista || t == TipoParrafo.cita ? t.estilo : 'Normal'}"/>'}<w:qFormat/>'
        '<w:pPr>${(t.nivel ?? 0) > 0 ? '<w:keepNext/>' : ''}<w:spacing w:before="${_tw(x.antes)}" w:after="${_tw(x.despues)}" w:line="${(x.interlinea * 240).round()}" w:lineRule="auto"/>'
        '${t == TipoParrafo.cita ? '<w:ind w:left="${_tw(Maqueta.sangria)}"/>' : ''}${x.alinea == Alinea.izquierda ? '' : _w('jc', x.alinea.w)}'
        '${(t.nivel ?? 0) > 0 ? _w('outlineLvl', t.nivel! - 1) : ''}</w:pPr>${_rpr(le)}</w:style>';
  }

  String nivel(int n, bool numeros) =>
      '<w:lvl w:ilvl="$n"><w:start w:val="1"/><w:numFmt w:val="${numeros ? const [
          'decimal',
          'lowerLetter',
          'lowerRoman'
        ][n % 3] : 'bullet'}"/>'
      '<w:lvlText w:val="${numeros ? '%${n + 1}.' : Maqueta.vinetas[n % 3]}"/><w:lvlJc w:val="left"/>'
      '<w:pPr><w:ind w:left="${_tw((n + 1) * Maqueta.sangria)}" w:hanging="${_tw(18)}"/></w:pPr></w:lvl>';
  String abstracta(int id, bool numeros) =>
      '<w:abstractNum w:abstractNumId="$id"><w:multiLevelType w:val="hybridMultilevel"/>${[
        for (var n = 0; n < 9; n++) nivel(n, numeros)
      ].join()}</w:abstractNum>';

  String repetido(String t, Alinea a) {
    final b = StringBuffer();
    for (final m in RegExp(r'\{página\}|\{páginas\}|\{|[^{]+')
        .allMatches(t.replaceAll('{título}', d.titulo))) {
      b.write(switch (m[0]) {
        '{página}' =>
          '<w:fldSimple w:instr=" PAGE "><w:r><w:t>1</w:t></w:r></w:fldSimple>',
        '{páginas}' =>
          '<w:fldSimple w:instr=" NUMPAGES "><w:r><w:t>1</w:t></w:r></w:fldSimple>',
        final s =>
          '<w:r><w:t xml:space="preserve">${Ooxml.texto(s!)}</w:t></w:r>'
      });
    }
    return '<w:p><w:pPr><w:spacing w:after="0"/>${_w('jc', a.w)}<w:rPr>${_w('color', '666666')}${_w('sz', 18)}</w:rPr></w:pPr>$b</w:p>';
  }

  final g = d.pagina;
  var refs = '';
  if (g.cabecera.isNotEmpty) {
    f['word/header1.xml'] =
        '${Ooxml.cabecera}<w:hdr $_ns>${repetido(g.cabecera, g.alineaCabecera)}</w:hdr>';
    refs +=
        '<w:headerReference w:type="default" r:id="rId${relacion('header', 'header1.xml')}"/>';
  }
  if (g.pie.isNotEmpty) {
    f['word/footer1.xml'] =
        '${Ooxml.cabecera}<w:ftr $_ns>${repetido(g.pie, g.alineaPie)}</w:ftr>';
    refs +=
        '<w:footerReference w:type="default" r:id="rId${relacion('footer', 'footer1.xml')}"/>';
  }
  f.addAll({
    '_rels/.rels': Ooxml.relaciones([('officeDocument', 'word/document.xml')]),
    'word/document.xml':
        '${Ooxml.cabecera}<w:document $_ns><w:body>$cuerpo<w:sectPr>$refs'
            '<w:pgSz w:w="${_tw(g.ancho)}" w:h="${_tw(g.alto)}"${g.tumbada ? ' w:orient="landscape"' : ''}/>'
            '<w:pgMar w:top="${_tw(g.arriba)}" w:right="${_tw(g.derecha)}" w:bottom="${_tw(g.abajo)}" w:left="${_tw(g.izquierda)}" w:header="${_tw(math.max(10, g.arriba / 2 - 5))}" w:footer="${_tw(math.max(10, g.abajo / 2 - 5))}" w:gutter="0"/></w:sectPr></w:body></w:document>',
    'word/settings.xml':
        '${Ooxml.cabecera}<w:settings $_ns><w:defaultTabStop w:val="720"/><w:compat><w:compatSetting w:name="compatibilityMode" w:uri="http://schemas.microsoft.com/office/word" w:val="15"/></w:compat></w:settings>',
    'word/styles.xml':
        '${Ooxml.cabecera}<w:styles $_ns><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Calibri"/>'
            '<w:sz w:val="22"/><w:lang w:val="es-ES"/></w:rPr></w:rPrDefault></w:docDefaults>'
            '${const {
      TipoParrafo.texto: 'Normal', TipoParrafo.titulo: 'Title',
      TipoParrafo.subtitulo: 'Subtitle', //
      TipoParrafo.apartado: 'heading 1', TipoParrafo.subapartado: 'heading 2',
      TipoParrafo.menor: 'heading 3',
      TipoParrafo.cita: 'Quote', TipoParrafo.punto: 'List Bullet',
      TipoParrafo.numero: 'List Number'
    }.entries.map((e) => estilo(e.key, e.value)).join()}</w:styles>',
    'word/numbering.xml':
        '${Ooxml.cabecera}<w:numbering $_ns>${abstracta(0, false)}${abstracta(1, true)}'
            '${[
      for (var i = 1; i <= listas; i++)
        '<w:num w:numId="$i"><w:abstractNumId w:val="${i == 1 ? 0 : 1}"/>'
            '${i == 1 ? '' : '<w:lvlOverride w:ilvl="0"><w:startOverride w:val="1"/></w:lvlOverride>'}</w:num>'
    ].join()}</w:numbering>',
    'word/_rels/document.xml.rels': Ooxml.relaciones(rel),
  });
  const tipo = 'application/vnd.openxmlformats-officedocument.wordprocessingml';
  return Ooxml.empaqueta(f, (r) {
    if (r.contains('/charts/')) return Grafico.tipoPieza;
    final n = RegExp(r'word/([a-z]+)\d*\.xml').firstMatch(r)?[1];
    return '$tipo.${n == 'document' ? 'document.main' : n}+xml';
  });
}

/// El índice con sus páginas ya puestas; otro programa puede actualizarlo.
String _indice(Documento d) {
  final m = d.maqueta(const _Mide());
  final t = [
    for (final (i, p) in d.parrafos.indexed)
      if ((p.tipo.nivel ?? 0) > 0 && !p.rico.esVacio)
        (p, m.renglonDe(Sitio(i, 0))!.pagina + 1)
  ];
  final b = StringBuffer(
      '<w:sdt><w:sdtPr><w:docPartObj><w:docPartGallery w:val="Table of Contents"/><w:docPartUnique/></w:docPartObj></w:sdtPr><w:sdtContent>');
  const abre =
      '<w:r><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:instrText xml:space="preserve"> TOC \\o "1-3" \\h \\z \\u </w:instrText></w:r><w:r><w:fldChar w:fldCharType="separate"/></w:r>';
  const cierra = '<w:r><w:fldChar w:fldCharType="end"/></w:r>';
  if (t.isEmpty) b.write('<w:p>$abre$cierra</w:p>');
  for (final (i, (p, n)) in t.indexed) {
    b.write(
        '<w:p><w:pPr><w:tabs><w:tab w:val="right" w:leader="dot" w:pos="${_tw(d.pagina.util)}"/></w:tabs><w:spacing w:after="40"/><w:ind w:left="${_tw((p.tipo.nivel! - 1) * 16)}"/></w:pPr>'
        '${i == 0 ? abre : ''}<w:r><w:t xml:space="preserve">${Ooxml.texto(p.texto.replaceAll('\n', ' '))}</w:t></w:r><w:r><w:tab/></w:r><w:r><w:t>$n</w:t></w:r>${i == t.length - 1 ? cierra : ''}</w:p>');
  }
  b.write('</w:sdtContent></w:sdt>');
  return '$b';
}

/// Para saber en qué página cae cada título sin una pantalla: anchuras aproximadas.
class _Mide extends Lienzo {
  const _Mide();
  @override
  double ancho(String t, Letra l) =>
      t.length * (l.cuerpo ?? Lienzo.cuerpoBase) * (l.esNegrita ? .52 : .49);
  @override
  void girado(double cx, double cy, double grados, void Function() f) {}
  @override
  void imagen(Uint8List bytes, double x, double y, double w, double h,
      {double opaco = 1}) {}
  @override
  void poligono(List<Punto> p,
      {int? relleno,
      int? borde,
      double grueso = 1,
      bool cerrado = true,
      bool aRayas = false,
      double opaco = 1}) {}
  @override
  void recortado(double x, double y, double w, double h, void Function() f) {}
  @override
  void texto(String t, double x, double y, Letra l) {}
}

// ───────────────────────────────── Abrir ─────────────────────────────────

class _Estilo {
  final String nombre;
  final int? nivel;
  final String? lista;
  final int nivelLista;
  final Letra letra;
  final double? antes, despues, interlinea;
  final Alinea? alinea;
  const _Estilo(this.nombre, this.nivel, this.lista, this.nivelLista,
      this.letra, this.antes, this.despues, this.interlinea, this.alinea);
}

Alinea? _alinea(String? v) => switch (v) {
      'center' => Alinea.centro,
      'right' || 'end' => Alinea.derecha,
      'both' || 'distribute' => Alinea.justificado,
      'left' || 'start' => Alinea.izquierda,
      _ => null
    };

Documento abreDocx(Uint8List bytes, String nombre) {
  final z = ZipDocumento(bytes);
  final raiz = z.xml('word/document.xml')?.rootElement;
  final cuerpo = raiz?.hijo('body');
  if (cuerpo == null) {
    throw DocumentoIlegible('No es un documento de texto (.docx).');
  }
  final rel = z.relaciones('word/document.xml'),
      fuera = enlacesDe(z, 'word/document.xml');
  final tema = z
      .xml(
          z.nombres.where((n) => n.startsWith('word/theme/')).firstOrNull ?? '')
      ?.rootElement;
  final colores = coloresTema(tema);
  final perdido = <String>{};

  String? familia(XmlElement? r) {
    if (r == null) return null;
    final t = r.at('asciiTheme');
    if (t != null) {
      final f = tema
          ?.dentro(t.startsWith('major') ? 'majorFont' : 'minorFont')
          .firstOrNull
          ?.hijo('latin')
          ?.at('typeface');
      if (f != null && f.isNotEmpty) return f;
    }
    return r.at('ascii');
  }

  bool? si(XmlElement? pr, String que) {
    final e = pr?.hijo(que);
    return e == null
        ? null
        : !const {'0', 'false', 'none', 'off'}.contains(e.at('val'));
  }

  double? num(String? s, [double entre = 20]) =>
      switch (double.tryParse(s ?? '')) { final v? => v / entre, _ => null };

  int? color(XmlElement? e) {
    if (e == null) return null;
    final v = deHex(e.at('val'));
    if (v != null) return v;
    const nombres = [
      'background1',
      'text1',
      'background2',
      'text2',
      'accent1',
      'accent2',
      'accent3',
      'accent4',
      'accent5',
      'accent6'
    ];
    final i = nombres.indexOf(e.at('themeColor') ?? '');
    return i >= 0 && i < colores.length ? colores[i] : null;
  }

  const resaltes = {
    'yellow': 0xFFFF00, 'green': 0x00FF00, 'cyan': 0x00FFFF,
    'magenta': 0xFF00FF, 'blue': 0x0000FF, //
    'red': 0xFF0000, 'darkBlue': 0x000080, 'darkCyan': 0x008080,
    'darkGreen': 0x008000, 'darkMagenta': 0x800080,
    'darkRed': 0x800000, 'darkYellow': 0x808000, 'darkGray': 0x808080,
    'lightGray': 0xC0C0C0, 'black': 0x000000
  };

  /// [pr] encima de [b]. Lo que apaga una cursiva heredada también cuenta.
  Letra letra(XmlElement? pr, Letra b) {
    if (pr == null) return b;
    final negrita = si(pr, 'b'), sub = pr.hijo('u')?.at('val');
    final altura = pr.hijo('vertAlign')?.at('val');
    final fondo = pr.hijo('shd')?.at('fill');
    return b.con(
        negrita: negrita ?? b.negrita,
        cursiva: si(pr, 'i') ?? b.cursiva,
        tachado: si(pr, 'strike') ?? si(pr, 'dstrike') ?? b.tachado,
        subrayado: sub == null ? b.subrayado : sub != 'none',
        color: color(pr.hijo('color')) ?? b.color,
        resalte: resaltes[pr.hijo('highlight')?.at('val')] ??
            deHex(fondo) ??
            b.resalte,
        familia: familia(pr.hijo('rFonts')) ?? b.familia,
        cuerpo: num(pr.hijo('sz')?.at('val'), 2) ?? b.cuerpo,
        altura: altura == 'superscript'
            ? 1
            : altura == 'subscript'
                ? -1
                : altura == null
                    ? b.altura
                    : 0);
  }

  // ── Estilos, cada uno con lo que hereda ──
  final xEst = z.xml('word/styles.xml')?.rootElement;
  final crudos = {
    for (final e in xEst?.hijos('style') ?? const <XmlElement>[])
      e.at('styleId') ?? '': e
  };
  final defecto = xEst?.hijo('docDefaults');
  final base =
      letra(defecto?.hijo('rPrDefault')?.hijo('rPr'), const Letra(cuerpo: 10));
  final sp0 = defecto?.hijo('pPrDefault')?.hijo('pPr')?.hijo('spacing');
  double? linea(XmlElement? s) =>
      s?.at('line') == null || !const {null, 'auto'}.contains(s!.at('lineRule'))
          ? null
          : num(s.at('line'), 240);
  final raizE = _Estilo('', null, null, 0, base, num(sp0?.at('before')),
      num(sp0?.at('after')), linea(sp0), null);
  final estilos = <String, _Estilo>{};
  _Estilo estilo(String? id, [int hondo = 0]) {
    final e = crudos[id];
    if (e == null || hondo > 20) return raizE;
    return estilos[id!] ??= () {
      final b = estilo(e.hijo('basedOn')?.at('val'), hondo + 1);
      final n = e.hijo('name')?.at('val')?.toLowerCase() ?? '';
      final pp = e.hijo('pPr'), s = pp?.hijo('spacing');
      final esquema = int.tryParse(pp?.hijo('outlineLvl')?.at('val') ?? '');
      final nivel = int.tryParse(RegExp(r'^(?:heading|título|encabezado) (\d)')
                  .firstMatch(n)?[1] ??
              '') ??
          (esquema != null && esquema < 6 ? esquema + 1 : null);
      return _Estilo(
          n,
          n == 'title' ? 0 : nivel ?? (b.nivel == 0 ? null : b.nivel),
          pp?.hijo('numPr')?.hijo('numId')?.at('val') ?? b.lista,
          int.tryParse(pp?.hijo('numPr')?.hijo('ilvl')?.at('val') ?? '') ??
              b.nivelLista,
          letra(e.hijo('rPr'), b.letra),
          num(s?.at('before')) ?? b.antes,
          num(s?.at('after')) ?? b.despues,
          linea(s) ?? b.interlinea,
          _alinea(pp?.hijo('jc')?.at('val')) ?? b.alinea);
    }();
  }

  final normal = crudos.entries
      .where((e) =>
          e.value.at('default') == '1' && e.value.at('type') == 'paragraph')
      .firstOrNull
      ?.key;

  // ── Listas: cuáles llevan números ──
  final xNum = z.xml('word/numbering.xml')?.rootElement;
  final abstractas = {
    for (final a in xNum?.hijos('abstractNum') ?? const <XmlElement>[])
      a.at('abstractNumId'): a
  };
  final deQue = {
    for (final n in xNum?.hijos('num') ?? const <XmlElement>[])
      n.at('numId'): abstractas[n.hijo('abstractNumId')?.at('val')]
  };
  bool? conNumero(String lista, int nivel) {
    final a = deQue[lista];
    if (a == null) return null;
    final l =
        a.hijos('lvl').where((l) => l.at('ilvl') == '$nivel').firstOrNull ??
            a.hijos('lvl').firstOrNull;
    final v = l?.hijo('numFmt')?.at('val');
    return v == 'none' ? null : v != null && v != 'bullet';
  }

  // ── Medidas de la página ──
  final sec = cuerpo.hijo('sectPr') ?? cuerpo.dentro('sectPr').lastOrNull;
  final tam = sec?.hijo('pgSz'), mar = sec?.hijo('pgMar');
  String repetido(String cual) {
    final r =
        sec?.hijos(cual).where((e) => e.at('type') == 'default').firstOrNull;
    final x = r == null ? null : z.xml(rel[r.at('id')] ?? '')?.rootElement;
    if (x == null) return '';
    final b = StringBuffer();
    var instr = '', hondo = 0, puesto = false;
    void pon(String i) {
      final k = i.trim().toUpperCase();
      b.write(k.startsWith('NUMPAGES')
          ? '{páginas}'
          : k.startsWith('PAGE')
              ? '{página}'
              : '');
      puesto = k.startsWith('PAGE') || k.startsWith('NUMPAGES');
    }

    void ve(XmlElement e) {
      switch (e.n) {
        case 'fldSimple':
          pon(e.at('instr') ?? '');
          if (!puesto) e.childElements.forEach(ve);
        case 'fldChar':
          final t = e.at('fldCharType');
          if (t == 'begin') {
            hondo++;
            instr = '';
            puesto = false;
          }
          if (t == 'separate' || t == 'end' && !puesto && instr.isNotEmpty) {
            pon(instr);
          }
          if (t == 'end') {
            hondo--;
            puesto = false;
            instr = '';
          }
        case 'instrText':
          instr += e.innerText;
        case 't':
          if (hondo == 0 || !puesto) b.write(e.innerText);
        case 'tab':
          b.write('   ');
        case 'p':
          if (b.isNotEmpty) b.write(' ');
          e.childElements.forEach(ve);
        case 'drawing' || 'pict' || 'pPr' || 'rPr' || 'AlternateContent':
          break;
        default:
          e.childElements.forEach(ve);
      }
    }

    x.childElements.forEach(ve);
    return '$b'.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  Alinea? alineaDe(String cual) {
    final r =
        sec?.hijos(cual).where((e) => e.at('type') == 'default').firstOrNull;
    final x = z.xml(rel[r?.at('id')] ?? '')?.rootElement;
    return _alinea(x?.dentro('jc').firstOrNull?.at('val'));
  }

  double medida(XmlElement? e, String que, double si) {
    final v = num(e?.at(que));
    return v == null || v <= 0 || v > 4000 ? si : v;
  }

  const p0 = Pagina();
  var pagina = Pagina(
      ancho: medida(tam, 'w', p0.ancho),
      alto: medida(tam, 'h', p0.alto),
      arriba: medida(mar, 'top', p0.arriba),
      derecha: medida(mar, 'right', p0.derecha),
      abajo: medida(mar, 'bottom', p0.abajo),
      izquierda: medida(mar, 'left', p0.izquierda),
      cabecera: repetido('headerReference'),
      pie: repetido('footerReference'),
      alineaCabecera: alineaDe('headerReference') ?? Alinea.izquierda,
      alineaPie: alineaDe('footerReference') ?? Alinea.izquierda);
  if (pagina.util < 60) {
    pagina = Pagina(
        ancho: pagina.ancho, alto: pagina.alto, izquierda: 36, derecha: 36);
  }

  // ── Contenido ──
  final out = <(int?, Parrafo, _Estilo)>[];
  var hayIndice = false;

  /// El texto de un párrafo y, aparte, los objetos y saltos que lleva dentro.
  (Rico, List<Parrafo>, List<Parrafo>, bool) lee(XmlElement p, Letra le) {
    final t = <Tramo>[];
    final antes = <Parrafo>[], despues = <Parrafo>[];
    var instr = '', indice = false, hondo = 0, resultado = true;
    String? enlace;
    void objeto(Parrafo x) =>
        (t.every((x) => x.t.trim().isEmpty) ? antes : despues).add(x);
    void dibujo(XmlElement e) {
      final w = num(e.dentro('extent').firstOrNull?.at('cx'), 12700);
      final fr = w == null ? 1.0 : (w / pagina.util).clamp(.05, 1.0);
      if (e.dentro('chart').firstOrNull case final c?) {
        final g = Grafico.lee(z.xml(rel[c.at('id')] ?? '')?.rootElement);
        g == null
            ? perdido.add('algún gráfico')
            : objeto(Parrafo.grafico(g.grafico, ancho: fr));
        return;
      }
      var hay = false;
      for (final b in e.dentro('blip')) {
        final bytes = z.bytes(rel[b.at('embed')] ?? '');
        final alt = e.dentro('docPr').firstOrNull?.at('descr') ?? '';
        final i = bytes == null ? null : Imagen.de(bytes, alt);
        if (i == null) {
          perdido.add('alguna imagen');
          continue;
        }
        hay = true;
        final h = num(e.dentro('extent').firstOrNull?.at('cy'), 12700);
        objeto(Parrafo.imagen(
            Imagen(
                i.bytes,
                w == null || h == null || w <= 0 || h <= 0
                    ? i.proporcion
                    : h / w,
                alt),
            ancho: fr));
      }
      // Un cuadro de texto: su texto, detrás.
      final caja = e.dentro('txbxContent').firstOrNull;
      if (caja != null) {
        for (final q in caja.hijos('p')) {
          final (r, a, d, _) = lee(q, le);
          despues.addAll(
              [...a, if (!r.esVacio) Parrafo.rico(TipoParrafo.texto, r), ...d]);
        }
        perdido.add('el sitio de los cuadros de texto');
      } else if (!hay && e.dentro('blip').isEmpty) {
        perdido.add('algún dibujo');
      }
    }

    void ve(XmlElement e, Letra le) {
      switch (e.n) {
        case 't':
          if (resultado) t.add(Tramo(e.innerText, le.con(enlace: enlace)));
        case 'tab':
          t.add(Tramo('\t', le));
        case 'noBreakHyphen':
          t.add(Tramo('-', le));
        case 'sym':
          final c = int.tryParse(e.at('char') ?? '', radix: 16);
          if (c != null) {
            t.add(Tramo(c >= 0xF000 ? '•' : String.fromCharCode(c), le));
          }
        case 'br' || 'cr':
          if (e.at('type') == 'page') {
            objeto(const Parrafo.vacio(TipoParrafo.salto));
          } else {
            t.add(Tramo('\n', le));
          }
        case 'del' ||
              'Fallback' ||
              'pPr' ||
              'rPr' ||
              'moveFrom' ||
              'commentReference':
          if (e.n == 'commentReference') perdido.add('los comentarios');
        case 'footnoteReference' || 'endnoteReference':
          perdido.add('las notas al pie');
        case 'oMath' || 'oMathPara':
          t.add(Tramo([for (final x in e.dentro('t')) x.innerText].join(),
              le.con(cursiva: true)));
          perdido.add('la forma de las fórmulas');
        case 'fldChar':
          final k = e.at('fldCharType');
          if (k == 'begin') {
            hondo++;
            instr = '';
          }
          if (k == 'separate') {
            if (RegExp(r'^\s*TOC\b').hasMatch(instr)) indice = true;
            final h = RegExp(r'HYPERLINK\s+"([^"]+)"').firstMatch(instr)?[1];
            if (enlaceSeguro(h)) enlace = h;
          }
          if (k == 'end') {
            if (RegExp(r'^\s*TOC\b').hasMatch(instr)) indice = true;
            hondo--;
            if (hondo <= 0) enlace = null;
          }
        case 'instrText':
          instr += e.innerText;
        case 'drawing' || 'pict' || 'object':
          dibujo(e);
        case 'hyperlink':
          final antes = enlace, u = fuera[e.at('id')];
          if (enlaceSeguro(u)) enlace = u;
          for (final h in e.childElements) {
            ve(h, le);
          }
          enlace = antes;
        case 'r':
          final pr = e.hijo('rPr');
          final rs = pr?.hijo('rStyle')?.at('val');
          if (si(pr, 'vanish') == true) return;
          var x = le;
          // El estilo de letra «Hipervínculo» lo pone ya el enlace.
          if (crudos[rs] case final s? when enlace == null) {
            x = letra(s.hijo('rPr'), x);
          }
          x = letra(pr, x);
          if (enlace != null) x = x.con(subrayado: false, color: null);
          for (final h in e.childElements) {
            ve(h, x);
          }
        default:
          for (final h in e.childElements) {
            ve(h, le);
          }
      }
    }

    for (final h in p.childElements) {
      ve(h, le);
    }
    return (Rico(t), antes, despues, indice);
  }

  /// Lo que la letra tiene de más respecto a la de su tipo de párrafo.
  Letra resta(Letra l, Letra b) => Letra(
      negrita: l.esNegrita == b.esNegrita ? null : l.esNegrita,
      cursiva: l.cursiva && !b.cursiva,
      subrayado: l.subrayado,
      tachado: l.tachado,
      color: l.color == b.color ? null : l.color ?? 0x111111,
      resalte: l.resalte,
      familia: l.familia == b.familia ? null : l.familia,
      cuerpo: l.cuerpo == b.cuerpo ? null : l.cuerpo,
      altura: l.altura,
      enlace: l.enlace);
  Rico quita(Rico r, Letra b) =>
      Rico([for (final t in r.tramos) Tramo(t.t, resta(t.letra, b))]);

  void bloques(XmlElement de) {
    for (final e in de.childElements) {
      switch (e.n) {
        case 'p':
          final pr = e.hijo('pPr');
          final es = estilo(pr?.hijo('pStyle')?.at('val') ?? normal);
          if (RegExp(r'^(toc|tdc) \d').hasMatch(es.nombre)) {
            if (!hayIndice) {
              out.add((null, const Parrafo.vacio(TipoParrafo.indice), es));
            }
            hayIndice = true;
            continue;
          }
          final (r, antes, despues, indice) = lee(e, es.letra);
          if (indice) {
            if (!hayIndice) {
              out.add((null, const Parrafo.vacio(TipoParrafo.indice), es));
            }
            hayIndice = true;
            continue;
          }
          if (si(pr, 'pageBreakBefore') == true && out.isNotEmpty) {
            out.add((null, const Parrafo.vacio(TipoParrafo.salto), es));
          }
          final al = _alinea(pr?.hijo('jc')?.at('val')) ?? es.alinea;
          for (final o in antes) {
            out.add((
              null,
              o.imagen == null && o.grafico == null
                  ? o
                  : o.con(alinea: al ?? Alinea.izquierda),
              es
            ));
          }
          final np = pr?.hijo('numPr');
          final lista = np?.hijo('numId')?.at('val') ?? es.lista;
          final ilvl =
              int.tryParse(np?.hijo('ilvl')?.at('val') ?? '') ?? es.nivelLista;
          final numeros = lista == null || lista == '0' || es.nivel != null
              ? null
              : conNumero(lista, ilvl);
          // Un párrafo que solo llevaba una imagen o un salto no deja otro vacío detrás.
          if (!(r.esVacio && (antes.isNotEmpty || despues.isNotEmpty))) {
            final s = pr?.hijo('spacing'), ind = pr?.hijo('ind');
            final izq = num(ind?.at('left') ?? ind?.at('start')) ?? 0;
            final cita = const {
              'quote',
              'intense quote',
              'cita',
              'cita destacada'
            }.contains(es.nombre);
            final tipo = numeros != null
                ? (numeros ? TipoParrafo.numero : TipoParrafo.punto)
                : es.nombre == 'subtitle'
                    ? TipoParrafo.subtitulo
                    : cita
                        ? TipoParrafo.cita
                        : TipoParrafo.texto;
            out.add((
              es.nivel,
              Parrafo.rico(tipo, r,
                  alinea: al,
                  antes: num(s?.at('before')) ?? es.antes ?? 0,
                  despues: num(s?.at('after')) ?? es.despues ?? 0,
                  interlinea: linea(s) ?? es.interlinea ?? 1,
                  fondo: deHex(pr?.hijo('shd')?.at('fill')),
                  nivel: numeros != null
                      ? ilvl.clamp(0, 8)
                      : (izq / Maqueta.sangria).round().clamp(0, 8)),
              es
            ));
          }
          for (final o in despues) {
            out.add((
              null,
              o.imagen == null && o.grafico == null
                  ? o
                  : o.con(alinea: al ?? Alinea.izquierda),
              es
            ));
          }
        case 'tbl':
          final es = estilo(normal);
          final objetos = <Parrafo>[];
          final filas = <List<CeldaTexto>>[];
          for (final r in e.hijos('tr')) {
            final fila = <CeldaTexto>[];
            for (final c in [
              ...r.hijos('tc'),
              for (final s in r.hijos('sdt')) ...s.dentro('tc')
            ]) {
              final pr = c.hijo('tcPr');
              final partes = <Rico>[];
              Alinea? al;
              for (final p in c.dentro('p')) {
                final (t, a, d, _) = lee(
                    p,
                    estilo(p.hijo('pPr')?.hijo('pStyle')?.at('val') ?? normal)
                        .letra);
                objetos.addAll([...a, ...d]
                    .where((o) => o.imagen != null || o.grafico != null));
                partes.add(t);
                al ??= _alinea(p.hijo('pPr')?.hijo('jc')?.at('val'));
              }
              var t = Rico.vacio;
              for (final (i, x) in partes.indexed) {
                t = t + (i == 0 ? Rico.vacio : Rico.de('\n')) + x;
              }
              fila.add(CeldaTexto(quita(t, es.letra),
                  alinea: al == Alinea.izquierda ? null : al,
                  fondo: deHex(pr?.hijo('shd')?.at('fill')),
                  columnas:
                      (int.tryParse(pr?.hijo('gridSpan')?.at('val') ?? '') ?? 1)
                          .clamp(1, 60)));
            }
            if (fila.isNotEmpty) filas.add(fila);
          }
          if (filas.isEmpty) continue;
          final bordes = e.hijo('tblPr')?.hijo('tblBorders');
          final b = bordes?.childElements
              .where((x) => !const {'nil', 'none'}.contains(x.at('val')))
              .firstOrNull;
          final cab = e.hijos('tr').first;
          // La negrita de la cabecera la pone ya la tabla.
          final negra = filas.first.every((c) =>
              c.rico.esVacio ||
              c.rico.todo(0, c.rico.largo, (l) => l.esNegrita));
          final esCab = cab.hijo('trPr')?.hijo('tblHeader') != null ||
              filas.length > 1 &&
                  negra &&
                  filas.first.any((c) => !c.rico.esVacio);
          if (esCab) {
            filas.first = [
              for (final c in filas.first)
                c.con(
                    rico: c.rico.formatea(0, c.rico.largo,
                        (l) => l.con(negrita: l.esNegrita ? null : false)))
            ];
          }
          out.add((
            null,
            Parrafo.tabla(Tabla(filas,
                anchos: [
                  for (final g in e.hijo('tblGrid')?.hijos('gridCol') ??
                      const <XmlElement>[])
                    num(g.at('w')) ?? 0
                ],
                cabecera: esCab,
                borde: bordes != null && b == null
                    ? null
                    : deHex(b?.at('color')) ?? 0x999999)),
            es
          ));
          for (final o in objetos) {
            out.add((null, o, es));
          }
        case 'sdt' ||
              'sdtContent' ||
              'ins' ||
              'customXml' ||
              'smartTag' ||
              'moveTo':
          if (e.n == 'sdt' &&
              (e
                          .hijo('sdtPr')
                          ?.dentro('docPartGallery')
                          .firstOrNull
                          ?.at('val') ??
                      '')
                  .contains('Contents')) {
            if (!hayIndice) {
              out.add((null, const Parrafo.vacio(TipoParrafo.indice), raizE));
            }
            hayIndice = true;
            continue;
          }
          bloques(e);
      }
    }
  }

  bloques(cuerpo);
  if (raiz!.dentro('ins').isNotEmpty || raiz.dentro('del').isNotEmpty) {
    perdido.add('las marcas de revisión (se dan por aceptadas)');
  }

  // El título es el que lleva ese estilo o, si no hay, un nivel 1 solo y al principio.
  final niveles = [
    for (final (n, _, _) in out)
      if (n != null) n
  ];
  final cero = niveles.contains(0) ||
      (out.firstOrNull?.$1 == 1 &&
          niveles.where((n) => n == 1).length == 1 &&
          niveles.length > 1);
  final alto = niveles.contains(0) ? 0 : 1;
  final primero = niveles.where((n) => !cero || n > alto).fold(9, math.min);
  var visto = false;
  final parrafos = <(Parrafo, _Estilo)>[
    for (final (n, p, e) in out)
      if (n == null)
        (p, e)
      else if (cero && n == alto && !visto && (visto = true))
        (p.con(tipo: TipoParrafo.titulo), e)
      else
        (
          p.con(
              tipo: switch (n - primero) {
            <= 0 => TipoParrafo.apartado,
            1 => TipoParrafo.subapartado,
            _ => TipoParrafo.menor
          }),
          e
        )
  ];

  // Cómo se ve cada tipo, del estilo con el que más aparece.
  final formas = {...formasNormales};
  final texto = estilo(normal);
  Forma deEstilo(_Estilo e) => Forma(
      e.letra.con(
          cursiva: e.letra.cursiva,
          subrayado: false,
          tachado: false,
          resalte: null),
      antes: e.antes ?? 0,
      despues: e.despues ?? 0,
      interlinea: e.interlinea ?? 1,
      alinea: e.alinea ?? Alinea.izquierda);
  final n0 = deEstilo(texto);
  for (final t in formasNormales.keys) {
    final cuenta = <_Estilo, int>{};
    for (final (p, e) in parrafos) {
      if (p.tipo == t) cuenta[e] = (cuenta[e] ?? 0) + 1;
    }
    if (t == TipoParrafo.texto) {
      formas[t] = n0;
      continue;
    }
    if (cuenta.isEmpty) {
      final f = formasNormales[t]!;
      formas[t] = Forma(
          f.letra.con(
              familia: texto.letra.familia,
              cuerpo:
                  f.letra.cuerpo == 11 ? texto.letra.cuerpo : f.letra.cuerpo),
          antes: f.antes,
          despues: f.despues,
          interlinea: f.interlinea);
      continue;
    }
    formas[t] = deEstilo(
        cuenta.entries.reduce((a, b) => b.value > a.value ? b : a).key);
  }

  final listos = <Parrafo>[
    for (final (p, _) in parrafos)
      if (!p.tipo.conTexto)
        p
      else if (formas[p.tipo]! case final f)
        p.con(
            rico: quita(p.rico, f.letra),
            alinea: p.alinea == null || p.alinea == f.alinea ? null : p.alinea,
            antes: p.antes == f.antes ? null : p.antes,
            despues: p.despues == f.despues ? null : p.despues,
            interlinea: p.interlinea == f.interlinea ? null : p.interlinea)
  ];
  // El párrafo vacío obligatorio de detrás de una tabla no es de nadie.
  if (listos.length > 1 &&
      listos.last.tipo == TipoParrafo.texto &&
      listos.last.rico.esVacio &&
      listos[listos.length - 2].tabla != null) {
    listos.removeLast();
  }
  // La letra que tienen casi todos los equipos no hace falta decirla.
  final ajenas = {
    for (final f in formas.values) f.letra.familia,
    for (final p in listos)
      for (final t in p.rico.tramos) t.letra.familia
  }
      .whereType<String>()
      .where((f) => !familias.any((x) => x.archivo == f || x.nombre == f))
      .toSet();
  return Documento(listos.isEmpty ? const [Parrafo.vacio()] : listos,
      pagina: pagina,
      formas: formas,
      nombre: nombre,
      avisos: [
        if (perdido.isNotEmpty)
          'No se conserva: ${perdido.join(', ')}. Guárdalo con otro nombre.',
        if (ajenas.isNotEmpty)
          'Aquí se ve con otro tipo de letra parecido: ${ajenas.take(3).join(', ')}. En el archivo se guarda el suyo.',
      ]);
}
