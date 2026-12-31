// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/pptx.dart
//
// La presentación en su archivo, y al revés.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../documentos/lector_office.dart';
import 'docx.dart';
import 'estilo.dart';
import 'grafico.dart';
import 'lienzo.dart';
import 'maqueta.dart';
import 'obra.dart';
import 'presentacion.dart';
import 'xlsx.dart';

const _ns = 'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"';
const _tipo = 'application/vnd.openxmlformats-officedocument.presentationml';
const _cab = Ooxml.cabecera;
const _grupo =
    '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
    '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>';
const _nombreTema = 'LILI ';

int _mil(double v) => (v * 100000).round();

class _Escribe {
  final Presentacion d;
  final f = <String, Object>{};
  final _imagenes = <Uint8List, String>{};
  var _graficos = 0;

  /// El tema de lo que se escribe: el de la lámina, con su tinta.
  late Tema _t = d.tema;
  _Escribe(this.d);

  // Las relaciones de la pieza que se está escribiendo.
  var rel = <(String, String)>[];
  int relacion(String tipo, String a) {
    final i = rel.indexOf((tipo, a));
    if (i >= 0) return i + 1;
    rel.add((tipo, a));
    return rel.length;
  }

  int imagen(Uint8List b) => relacion(
      'image',
      _imagenes[b] ??= () {
        final n =
            'imagen${_imagenes.length + 1}.${Ooxml.extension(b) ?? 'png'}';
        f['ppt/media/$n'] = b;
        return '../media/$n';
      }());

  bool get _alReves => tintaSobre(d.tema.tinta) == 0x111111;

  /// Un color del tema va por su nombre: al cambiar el tema fuera, cambia.
  String color(int c, [double opaco = 1]) {
    final t = d.tema;
    final alfa = opaco >= 1 ? '' : '<a:alpha val="${_mil(opaco)}"/>';
    final i = t.acentos.indexOf(c);
    final n = c == t.tinta
        ? 'tx1'
        : c == t.fondo.color
            ? 'bg1'
            : i >= 0 && i < 6
                ? 'accent${i + 1}'
                : null;
    return n == null
        ? '<a:srgbClr val="${hex(c)}">$alfa</a:srgbClr>'
        : '<a:schemeClr val="$n">$alfa</a:schemeClr>';
  }

  String relleno(Fondo? r, [double opaco = 1]) {
    if (r == null) return '<a:noFill/>';
    if (r.imagen case final b?) {
      return '<a:blipFill><a:blip r:embed="rId${imagen(b)}"/><a:stretch><a:fillRect/></a:stretch></a:blipFill>';
    }
    if (r.hasta case final h?) {
      return '<a:gradFill rotWithShape="1"><a:gsLst><a:gs pos="0">${color(r.color, opaco)}</a:gs><a:gs pos="100000">${color(h, opaco)}</a:gs></a:gsLst>'
          '<a:lin ang="${(r.grados % 360 * 60000).round()}" scaled="0"/></a:gradFill>';
    }
    return '<a:solidFill>${color(r.color, opaco)}</a:solidFill>';
  }

  String fondo(Fondo r) =>
      '<p:bg><p:bgPr>${relleno(r)}<a:effectLst/></p:bgPr></p:bg>';

  String _letra(Letra l, String e, {bool base = false}) {
    final b = StringBuffer('<a:$e${e == 'rPr' ? ' lang="es"' : ''}');
    if (l.cuerpo case final c?) b.write(' sz="${(c * 100).round()}"');
    if (l.negrita != null) b.write(' b="${l.negrita! ? 1 : 0}"');
    if (l.cursiva) b.write(' i="1"');
    if (l.subrayado) b.write(' u="sng"');
    if (l.tachado) b.write(' strike="sngStrike"');
    if (l.altura != 0) b.write(' baseline="${l.altura > 0 ? 30000 : -25000}"');
    b.write('>');
    if (l.color case final c?) {
      b.write('<a:solidFill>${color(c)}</a:solidFill>');
    }
    if (l.resalte case final c?) {
      b.write('<a:highlight>${color(c)}</a:highlight>');
    }
    if (l.familia case final n?) {
      final t = d.tema;
      final v = !base
          ? Ooxml.texto(n)
          : n == t.familiaTitulo && n != t.familia
              ? '+mj-lt'
              : '+mn-lt';
      b.write('<a:latin typeface="$v"/>');
    }
    if (enlaceSeguro(l.enlace)) {
      b.write('<a:hlinkClick r:id="rId${relacion('hyperlink', l.enlace!)}"/>');
    }
    return '$b</a:$e>';
  }

  String _parrafo(Parrafo p, Forma f, {Alinea? alinea}) {
    final lista = p.tipo.esLista;
    final margen = (p.nivel + (lista ? 1 : 0)) * Maqueta.sangria;
    final al = p.alinea ?? alinea ?? f.alinea;
    final b = StringBuffer(
        '<a:p><a:pPr marL="${emu(margen)}" indent="${lista ? -emu(18) : 0}" lvl="${p.nivel}" algn="${al.a}">'
        '<a:lnSpc><a:spcPct val="${_mil(p.interlinea ?? f.interlinea)}"/></a:lnSpc>'
        '<a:spcBef><a:spcPts val="${((p.antes ?? f.antes) * 100).round()}"/></a:spcBef>'
        '<a:spcAft><a:spcPts val="${((p.despues ?? f.despues) * 100).round()}"/></a:spcAft>'
        '${switch (p.tipo) {
      TipoParrafo.punto =>
        '<a:buFont typeface="Arial"/><a:buChar char="${Maqueta.vinetas[p.nivel % 3]}"/>',
      TipoParrafo.numero =>
        '<a:buFont typeface="+mj-lt"/><a:buAutoNum type="${const [
          'arabicPeriod',
          'alphaLcPeriod',
          'romanLcPeriod'
        ][p.nivel % 3]}"/>',
      _ => '<a:buNone/>'
    }}</a:pPr>');
    for (final t in p.rico.tramos) {
      for (final (i, s) in t.t.split('\n').indexed) {
        if (i > 0) b.write('<a:br>${_letra(t.letra, 'rPr')}</a:br>');
        if (s.isEmpty) continue;
        b.write(
            '<a:r>${_letra(t.letra, 'rPr')}<a:t>${Ooxml.texto(s)}</a:t></a:r>');
      }
    }
    return '$b</a:p>';
  }

  String cuerpo(Pieza p) {
    final fs = _t.formasDe(p), base = fs[TipoParrafo.texto]!;
    final k =
        p.crece || !p.escrita ? 1.0 : Acomodo(const Aproximado(), p, _t).k;
    final niveles = StringBuffer();
    for (var i = 1; i <= 9; i++) {
      niveles.write(
          '<a:lvl${i}pPr algn="${base.alinea.a}">${_letra(base.letra, 'defRPr', base: true)}</a:lvl${i}pPr>');
    }
    final ps = p.texto.where((x) => x.tipo.conTexto).toList();
    return '<p:txBody><a:bodyPr wrap="square" lIns="${emu(p.margenX)}" tIns="${emu(p.margenY)}" rIns="${emu(p.margenX)}" bIns="${emu(p.margenY)}" anchor="${p.ancla.a}">'
        '${p.crece ? '<a:spAutoFit/>' : k < 1 ? '<a:normAutofit fontScale="${_mil(k)}"/>' : '<a:normAutofit/>'}</a:bodyPr><a:lstStyle>$niveles</a:lstStyle>'
        '${(ps.isEmpty ? const [
            Parrafo.vacio()
          ] : ps).map((x) => _parrafo(x, base)).join()}</p:txBody>';
  }

  String _sitio(Pieza p, String e) =>
      '<$e:xfrm${p.giro % 360 == 0 ? '' : ' rot="${(p.giro % 360 * 60000).round()}"'}${p.espejoH ? ' flipH="1"' : ''}${p.espejoV ? ' flipV="1"' : ''}>'
      '<a:off x="${emu(p.x)}" y="${emu(p.y)}"/><a:ext cx="${emu(math.max(0, p.w))}" cy="${emu(math.max(0, p.h))}"/></$e:xfrm>';

  String _linea(Pieza p) => p.borde == null
      ? '<a:ln><a:noFill/></a:ln>'
      : '<a:ln w="${emu(p.grueso)}"><a:solidFill>${color(p.borde!, p.opaco)}</a:solidFill>'
          '${p.rayas ? '<a:prstDash val="dash"/>' : ''}<a:round/>'
          '${p.puntaInicio ? '<a:headEnd type="triangle"/>' : ''}${p.puntaFin ? '<a:tailEnd type="triangle"/>' : ''}</a:ln>';

  String _aspecto(Pieza p) {
    final String forma;
    if (p.trazo case final t?) {
      final w = math.max(1, emu(p.w)), h = math.max(1, emu(p.h));
      String pt(Punto q) =>
          '<a:pt x="${(q.$1 * w).round()}" y="${(q.$2 * h).round()}"/>';
      forma =
          '<a:custGeom><a:avLst/><a:gdLst/><a:ahLst/><a:cxnLst/><a:rect l="0" t="0" r="r" b="b"/><a:pathLst><a:path w="$w" h="$h">'
          '<a:moveTo>${pt(t.first)}</a:moveTo>${t.skip(1).map((q) => '<a:lnTo>${pt(q)}</a:lnTo>').join()}'
          '${p.relleno == null ? '' : '<a:close/>'}</a:path></a:pathLst></a:custGeom>';
    } else {
      forma =
          '<a:prstGeom prst="${p.forma.prst.isEmpty ? 'rect' : p.forma.prst}"><a:avLst/></a:prstGeom>';
    }
    return '<p:spPr>${_sitio(p, 'a')}$forma'
        '${p.imagen != null || p.esLinea ? '' : relleno(p.relleno, p.opaco)}${p.imagen != null && p.borde == null ? '' : _linea(p)}'
        '${p.sombra ? '<a:effectLst><a:outerShdw blurRad="63500" dist="38100" dir="3600000" algn="tl" rotWithShape="0"><a:srgbClr val="000000"><a:alpha val="25000"/></a:srgbClr></a:outerShdw></a:effectLst>' : ''}</p:spPr>';
  }

  /// [ideas]: qué hueco del diseño es, si hay varios.
  String pieza(Pieza p, int id, {int ideas = 0}) {
    String nv(String que, String propio, [String mas = '', String alt = '']) =>
        '<p:nv${que}Pr><p:cNvPr id="$id" name="${p.nombre} $id"${alt.isEmpty ? '' : ' descr="${Ooxml.texto(alt)}"'}/>$propio<p:nvPr>$mas</p:nvPr></p:nv${que}Pr>';
    if (p.imagen case final i?) {
      final r = p.recorte;
      return '<p:pic>${nv('Pic', '<p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr>', '', i.descripcion)}'
          '<p:blipFill><a:blip r:embed="rId${imagen(i.bytes)}">${p.opaco < 1 ? '<a:alphaModFix amt="${_mil(p.opaco)}"/>' : ''}</a:blip>'
          '${r == null ? '' : '<a:srcRect l="${_mil(r.i)}" t="${_mil(r.a)}" r="${_mil(r.d)}" b="${_mil(r.b)}"/>'}<a:stretch><a:fillRect/></a:stretch></p:blipFill>${_aspecto(p)}</p:pic>';
    }
    String marco(String uri, String que, [String alt = '']) =>
        '<p:graphicFrame>${nv('GraphicFrame', '<p:cNvGraphicFramePr><a:graphicFrameLocks noGrp="1"/></p:cNvGraphicFramePr>', '', alt)}${_sitio(p, 'p')}'
        '<a:graphic><a:graphicData uri="$uri">$que</a:graphicData></a:graphic></p:graphicFrame>';
    if (p.grafico case final g?) {
      final n = ++_graficos;
      f['ppt/charts/chart$n.xml'] = g.xml(libro: true);
      f['ppt/charts/_rels/chart$n.xml.rels'] =
          Ooxml.relaciones([('package', '../embeddings/hoja$n.xlsx')]);
      f['ppt/embeddings/hoja$n.xlsx'] = libroDe(g);
      return marco(
          'http://schemas.openxmlformats.org/drawingml/2006/chart',
          '<c:chart xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" r:id="rId${relacion('chart', '../charts/chart$n.xml')}"/>',
          g.titulo);
    }
    if (p.tabla case final t?) return marco(_uriTabla, _tabla(p, t));
    if (p.esLinea) {
      return '<p:cxnSp>${nv('CxnSp', '<p:cNvCxnSpPr/>')}${_aspecto(p)}</p:cxnSp>';
    }
    final ph = p.papel == Papel.libre
        ? ''
        : '<p:ph type="${p.papel.ph}"${p.papel.esTitulo ? '' : ' idx="${1 + ideas}"'}/>';
    return '<p:sp>${nv('Sp', '<p:cNvSpPr${p.crece && ph.isEmpty ? ' txBox="1"' : ''}>${ph.isEmpty ? '' : '<a:spLocks noGrp="1"/>'}</p:cNvSpPr>', ph)}${_aspecto(p)}${cuerpo(p)}</p:sp>';
  }

  static const _uriTabla =
      'http://schemas.openxmlformats.org/drawingml/2006/table';
  String _tabla(Pieza p, Tabla t) {
    final f = _t.formasDe(p)[TipoParrafo.texto]!;
    final m = Acomodo(const Aproximado(), p, _t).m;
    final linea = ['L', 'R', 'T', 'B']
        .map((l) => t.borde == null
            ? '<a:ln$l w="0"><a:noFill/></a:ln$l>'
            : '<a:ln$l w="9525"><a:solidFill>${color(t.borde!)}</a:solidFill></a:ln$l>')
        .join();
    final b = StringBuffer(
        '<a:tbl><a:tblPr${t.cabecera ? ' firstRow="1"' : ''}/><a:tblGrid>${t.anchos.map((a) => '<a:gridCol w="${emu(a * p.w)}"/>').join()}</a:tblGrid>');
    for (final (i, fila) in t.filas.indexed) {
      final alto = m.cuadros
          .where((c) => c.y >= 0)
          .elementAt(t.filas.take(i).fold(0, (n, f) => n + f.length))
          .alto;
      b.write('<a:tr h="${emu(alto)}">');
      for (final c in fila) {
        final base =
            i == 0 && t.cabecera ? f.letra.con(negrita: true) : f.letra;
        final r = Rico(
            [for (final x in c.rico.tramos) Tramo(x.t, x.letra.sobre(base))]);
        b.write(
            '<a:tc${c.columnas > 1 ? ' gridSpan="${c.columnas}"' : ''}><a:txBody><a:bodyPr/><a:lstStyle/>'
            '${[
          for (final l in _lineas(r))
            _parrafo(Parrafo.rico(TipoParrafo.texto, l),
                const Forma(Letra(), despues: 0, interlinea: 1),
                alinea: c.alinea ?? Alinea.izquierda)
        ].join()}'
            '</a:txBody><a:tcPr marL="${emu(Maqueta.hueco)}" marR="${emu(Maqueta.hueco)}" marT="${emu(3)}" marB="${emu(3)}">$linea${c.fondo == null ? '<a:noFill/>' : '<a:solidFill>${color(c.fondo!)}</a:solidFill>'}</a:tcPr></a:tc>');
        for (var k = 1; k < c.columnas; k++) {
          b.write(
              '<a:tc hMerge="1"><a:txBody><a:bodyPr/><a:lstStyle/><a:p/></a:txBody><a:tcPr/></a:tc>');
        }
      }
      b.write('</a:tr>');
    }
    return '$b</a:tbl>';
  }

  static List<Rico> _lineas(Rico r) {
    final out = <Rico>[], t = r.texto;
    var a = 0;
    for (final m in '\n'.allMatches(t)) {
      out.add(r.corta(a, m.start));
      a = m.end;
    }
    return out..add(r.corta(a));
  }

  // ───────────────────────── Animaciones ─────────────────────────

  String animaciones(Lamina l) {
    final turnos = {
      for (final p in l.piezas)
        if (p.entrada != Entrada.ninguna) p.turno
    }.toList()
      ..sort();
    if (turnos.isEmpty) return '';
    var id = 2;
    final grupos = StringBuffer(), listas = StringBuffer();
    String efecto(Pieza p, int spid, int? parrafo, bool primero) {
      final que = parrafo == null
          ? '<p:spTgt spid="$spid"/>'
          : '<p:spTgt spid="$spid"><p:txEl><p:pRg st="$parrafo" end="$parrafo"/></p:txEl></p:spTgt>';
      final con = p.conTexto && p.tabla == null;
      String base(int dur, [String mas = '', String atr = '']) =>
          '<p:cBhvr$mas><p:cTn id="${++id}" dur="$dur"${dur == 1 ? ' fill="hold"' : ''}>${dur == 1 ? '<p:stCondLst><p:cond delay="0"/></p:stCondLst>' : ''}</p:cTn><p:tgtEl>$que</p:tgtEl>${atr.isEmpty ? '' : '<p:attrNameLst><p:attrName>$atr</p:attrName></p:attrNameLst>'}</p:cBhvr>';
      String mueve(String atr, String de, String a) =>
          '<p:anim calcmode="lin" valueType="num">${base(500, ' additive="base"', atr)}<p:tavLst><p:tav tm="0"><p:val><p:strVal val="$de"/></p:val></p:tav><p:tav tm="100000"><p:val><p:strVal val="$a"/></p:val></p:tav></p:tavLst></p:anim>';
      final cab =
          '<p:par><p:cTn id="${++id}" presetID="${p.entrada.preset}" presetClass="entr" presetSubtype="${const {
                Entrada.sube: 4,
                Entrada.barre: 8,
                Entrada.crece: 16
              }[p.entrada] ?? 0}" fill="hold"${con ? ' grpId="0"' : ''} nodeType="${primero ? 'clickEffect' : 'withEffect'}"><p:stCondLst><p:cond delay="0"/></p:stCondLst><p:childTnLst>';
      final ver =
          '<p:set>${base(1, '', 'style.visibility')}<p:to><p:strVal val="visible"/></p:to></p:set>';
      return '$cab$ver${switch (p.entrada) {
        Entrada.funde =>
          '<p:animEffect transition="in" filter="fade">${base(500)}</p:animEffect>',
        Entrada.barre =>
          '<p:animEffect transition="in" filter="wipe(left)">${base(500)}</p:animEffect>',
        Entrada.sube => mueve('ppt_x', '#ppt_x', '#ppt_x') +
            mueve('ppt_y', '1+#ppt_h/2', '#ppt_y'),
        Entrada.crece =>
          mueve('ppt_w', '0', '#ppt_w') + mueve('ppt_h', '0', '#ppt_h'),
        _ => ''
      }}</p:childTnLst></p:cTn></p:par>';
    }

    void toque(String Function() dentro) {
      final a = ++id, b = ++id;
      grupos.write(
          '<p:par><p:cTn id="$a" fill="hold"><p:stCondLst><p:cond delay="indefinite"/></p:stCondLst><p:childTnLst>'
          '<p:par><p:cTn id="$b" fill="hold"><p:stCondLst><p:cond delay="0"/></p:stCondLst><p:childTnLst>${dentro()}</p:childTnLst></p:cTn></p:par></p:childTnLst></p:cTn></p:par>');
    }

    for (final t in turnos) {
      final de = [
        for (final (i, p) in l.piezas.indexed)
          if (p.entrada != Entrada.ninguna && p.turno == t) (i + 2, p)
      ];
      final n = de.fold(
          1, (n, x) => x.$2.porParrafos ? math.max(n, x.$2.texto.length) : n);
      for (var k = 0; k < n; k++) {
        toque(() {
          final b = StringBuffer();
          for (final (s, p) in de) {
            if (p.porParrafos ? k >= p.texto.length : k > 0) continue;
            b.write(efecto(p, s, p.porParrafos ? k : null, b.isEmpty));
          }
          return '$b';
        });
      }
      for (final (s, p) in de) {
        if (p.conTexto && p.tabla == null) {
          listas.write(
              '<p:bldP spid="$s" grpId="0"${p.porParrafos ? ' build="p"' : p.relleno == null && p.borde == null ? '' : ' animBg="1"'}/>');
        }
      }
    }
    return '<p:timing><p:tnLst><p:par><p:cTn id="1" dur="indefinite" restart="never" nodeType="tmRoot"><p:childTnLst>'
        '<p:seq concurrent="1" nextAc="seek"><p:cTn id="2" dur="indefinite" nodeType="mainSeq"><p:childTnLst>$grupos</p:childTnLst></p:cTn>'
        '<p:prevCondLst><p:cond evt="onPrev" delay="0"><p:tgtEl><p:sldTgt/></p:tgtEl></p:cond></p:prevCondLst>'
        '<p:nextCondLst><p:cond evt="onNext" delay="0"><p:tgtEl><p:sldTgt/></p:tgtEl></p:cond></p:nextCondLst></p:seq>'
        '</p:childTnLst></p:cTn></p:par></p:tnLst>${listas.isEmpty ? '' : '<p:bldLst>$listas</p:bldLst>'}</p:timing>';
  }

  String _abreGrupo(Lamina l, int k) {
    final de = l.piezas.skip(k).takeWhile((p) => p.grupo == l.piezas[k].grupo);
    final x = de.map((p) => p.x).reduce(math.min),
        y = de.map((p) => p.y).reduce(math.min);
    final w = de.map((p) => p.x + p.w).reduce(math.max) - x,
        h = de.map((p) => p.y + p.h).reduce(math.max) - y;
    final sitio = 'x="${emu(x)}" y="${emu(y)}"/>',
        medida = 'cx="${emu(w)}" cy="${emu(h)}"/>';
    return '<p:grpSp><p:nvGrpSpPr><p:cNvPr id="${1000 + k}" name="Grupo"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
        '<p:grpSpPr><a:xfrm><a:off $sitio<a:ext $medida<a:chOff $sitio<a:chExt $medida</a:xfrm></p:grpSpPr>';
  }

  // ───────────────────────── Todo junto ─────────────────────────

  String _tema() {
    final t = d.tema;
    String c(String n, int v) => '<a:$n><a:srgbClr val="${hex(v)}"/></a:$n>';
    final a = _alReves ? t.fondo.color : t.tinta,
        b = _alReves ? t.tinta : t.fondo.color;
    const ph = '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>';
    String letra(String n) =>
        '<a:latin typeface="${Ooxml.texto(n)}"/><a:ea typeface=""/><a:cs typeface=""/>';
    return '$_cab<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="$_nombreTema${Ooxml.texto(t.nombre)}"><a:themeElements>'
        '<a:clrScheme name="${Ooxml.texto(t.nombre)}">${c('dk1', a)}${c('lt1', b)}${c('dk2', _alReves ? t.fondo.medio : t.suave)}${c('lt2', _alReves ? t.suave : mezcla(t.fondo.color, t.tinta, .06))}'
        '${[
      for (var i = 0; i < 6; i++)
        c('accent${i + 1}', t.acentos[i % t.acentos.length])
    ].join()}'
        '${c('hlink', t.oscuro ? 0x90CAF9 : 0x1565C0)}${c('folHlink', t.suave)}</a:clrScheme>'
        '<a:fontScheme name="${Ooxml.texto(t.nombre)}"><a:majorFont>${letra(t.familiaTitulo)}</a:majorFont><a:minorFont>${letra(t.familia)}</a:minorFont></a:fontScheme>'
        '<a:fmtScheme name="LILI"><a:fillStyleLst>${ph * 3}</a:fillStyleLst><a:lnStyleLst>${'<a:ln w="9525">$ph</a:ln>' * 3}</a:lnStyleLst>'
        '<a:effectStyleLst>${'<a:effectStyle><a:effectLst/></a:effectStyle>' * 3}</a:effectStyleLst><a:bgFillStyleLst>${ph * 3}</a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>';
  }

  String _repetido(int n, int id) {
    final t = _t, w = d.ancho, h = d.alto;
    final b = StringBuffer();
    String caja(String ph, double x, double a, Alinea al, String que) =>
        '<p:sp><p:nvSpPr><p:cNvPr id="${id++}" name="$ph"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="$ph" sz="quarter" idx="${ph == 'ftr' ? 11 : 12}"/></p:nvPr></p:nvSpPr>'
        '<p:spPr><a:xfrm><a:off x="${emu(x)}" y="${emu(h * .935 - 3.6)}"/><a:ext cx="${emu(a)}" cy="${emu(22)}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr>'
        '<p:txBody><a:bodyPr tIns="${emu(3.6)}" bIns="0"/><a:lstStyle/><a:p><a:pPr algn="${al.a}"><a:buNone/></a:pPr>$que</a:p></p:txBody></p:sp>';
    final l =
        _letra(Letra(cuerpo: 12, color: t.suave, familia: t.familia), 'rPr');
    if (d.pie.isNotEmpty) {
      b.write(caja('ftr', w * .07, w * .6, Alinea.izquierda,
          '<a:r>$l<a:t>${Ooxml.texto(d.pie)}</a:t></a:r>'));
    }
    if (d.numeros) {
      b.write(caja('sldNum', w * .83, w * .1, Alinea.derecha,
          '<a:fld id="{B6F15528-21DE-4FAA-801E-634DDDAF4B2B}" type="slidenum">$l<a:t>$n</a:t></a:fld>'));
    }
    return '$b';
  }

  Uint8List todo() {
    final w = d.ancho, h = d.alto, t = d.tema;
    f['_rels/.rels'] =
        Ooxml.relaciones([('officeDocument', 'ppt/presentation.xml')]);
    f['ppt/theme/theme1.xml'] = _tema();
    f['ppt/theme/theme2.xml'] = _tema();

    // Un diseño por cada uno de los nuestros y por cada juego de adornos ajeno.
    final disenos = <(Diseno, List<Pieza>?)>[
      for (final x in Diseno.values) (x, null)
    ];
    int cual(Lamina l) {
      final k = l.decor == null
          ? l.diseno.index
          : disenos.indexWhere((x) =>
              x.$1 == l.diseno && x.$2 != null && _iguales(x.$2!, l.decor!));
      if (k >= 0) return k;
      disenos.add((l.diseno, l.decor));
      return disenos.length - 1;
    }

    final notas = <int>[];
    for (final (i, l) in d.laminas.indexed) {
      final n = i + 1;
      _t = d.temaDe(i);
      rel = [
        ('slideLayout', '../slideLayouts/slideLayout${cual(l) + 1}.xml'),
        if (l.notas.isNotEmpty)
          ('notesSlide', '../notesSlides/notesSlide$n.xml')
      ];
      var ideas = 0;
      final b = StringBuffer();
      final sueltas = {
        for (final p in l.piezas)
          if (p.entrada != Entrada.ninguna) p.grupo
      };
      for (final (k, p) in l.piezas.indexed) {
        final g = sueltas.contains(p.grupo) ? 0 : p.grupo;
        int de(int k) => k < 0 || k >= l.piezas.length ? 0 : l.piezas[k].grupo;
        if (g != 0 && de(k - 1) != g) b.write(_abreGrupo(l, k));
        b.write(pieza(p, k + 2, ideas: p.papel == Papel.ideas ? ideas++ : 0));
        if (g != 0 && de(k + 1) != g) b.write('</p:grpSp>');
      }
      if (l.diseno != Diseno.portada) {
        b.write(_repetido(n, l.piezas.length + 2));
      }
      final paso = l.transicion.xml.isEmpty && l.segundos == null
          ? ''
          : '<p:transition spd="med"${l.segundos == null ? '' : ' advTm="${(l.segundos! * 1000).round()}"'}>${l.transicion.xml}</p:transition>';
      f['ppt/slides/slide$n.xml'] =
          '$_cab<p:sld $_ns${l.oculta ? ' show="0"' : ''}><p:cSld>${l.fondo == null ? '' : fondo(l.fondo!)}<p:spTree>$_grupo$b</p:spTree></p:cSld>'
          '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>$paso${animaciones(l)}</p:sld>';
      f['ppt/slides/_rels/slide$n.xml.rels'] = Ooxml.relaciones(rel);
      if (l.notas.isEmpty) continue;
      notas.add(n);
      f['ppt/notesSlides/notesSlide$n.xml'] =
          '$_cab<p:notes $_ns><p:cSld><p:spTree>$_grupo'
          '<p:sp><p:nvSpPr><p:cNvPr id="2" name="Lámina"/><p:cNvSpPr><a:spLocks noGrp="1" noRot="1" noChangeAspect="1"/></p:cNvSpPr><p:nvPr><p:ph type="sldImg"/></p:nvPr></p:nvSpPr><p:spPr/></p:sp>'
          '<p:sp><p:nvSpPr><p:cNvPr id="3" name="Notas"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr><p:spPr/>'
          '<p:txBody><a:bodyPr/><a:lstStyle/>${l.notas.split('\n').map((x) => '<a:p>${x.isEmpty ? '' : '<a:r><a:rPr lang="es"/><a:t>${Ooxml.texto(x)}</a:t></a:r>'}</a:p>').join()}</p:txBody></p:sp>'
          '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:notes>';
      f['ppt/notesSlides/_rels/notesSlide$n.xml.rels'] = Ooxml.relaciones([
        ('notesMaster', '../notesMasters/notesMaster1.xml'),
        ('slide', '../slides/slide$n.xml')
      ]);
    }

    _t = d.tema;
    for (final (i, (de, decor)) in disenos.indexed) {
      rel = [('slideMaster', '../slideMasters/slideMaster1.xml')];
      var id = 2, ideas = 0;
      final b = StringBuffer();
      for (final p in decor ?? t.decor(de, w, h)) {
        b.write(pieza(p, id++));
      }
      for (final p in de.piezas(w, h)) {
        b.write(pieza(
            p.con(texto: [
              Parrafo(
                  p.papel == Papel.ideas
                      ? TipoParrafo.punto
                      : TipoParrafo.texto,
                  p.papel.pista)
            ]),
            id++,
            ideas: p.papel == Papel.ideas ? ideas++ : 0));
      }
      f['ppt/slideLayouts/slideLayout${i + 1}.xml'] =
          '$_cab<p:sldLayout $_ns preserve="1"><p:cSld name="${de.nombre}"><p:spTree>$_grupo$b</p:spTree></p:cSld>'
          '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>';
      f['ppt/slideLayouts/_rels/slideLayout${i + 1}.xml.rels'] =
          Ooxml.relaciones(rel);
    }

    final mapa =
        'bg1="${_alReves ? 'dk1' : 'lt1'}" tx1="${_alReves ? 'lt1' : 'dk1'}" bg2="${_alReves ? 'dk2' : 'lt2'}" tx2="${_alReves ? 'lt2' : 'dk2'}" accent1="accent1" accent2="accent2" '
        'accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"';
    const claro =
        'bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"';
    rel = [
      for (var i = 1; i <= disenos.length; i++)
        ('slideLayout', '../slideLayouts/slideLayout$i.xml'),
      ('theme', '../theme/theme1.xml')
    ];
    String niveles(Papel p) {
      final f = t.formasDe(Pieza(0, 0, 1, 1, papel: p))[TipoParrafo.texto]!;
      return [
        for (var i = 1; i <= 9; i++)
          '<a:lvl${i}pPr algn="l">${_letra(f.letra, 'defRPr', base: true)}</a:lvl${i}pPr>'
      ].join();
    }

    final modelo = [
      for (final (i, p) in Diseno.contenido.piezas(w, h).indexed)
        pieza(p.con(texto: [Parrafo(TipoParrafo.texto, p.papel.pista)]), i + 2)
    ].join();
    f['ppt/slideMasters/slideMaster1.xml'] =
        '$_cab<p:sldMaster $_ns><p:cSld>${fondo(t.fondo)}<p:spTree>$_grupo$modelo</p:spTree></p:cSld>'
        '<p:clrMap $mapa/><p:sldLayoutIdLst>${[
      for (var i = 1; i <= disenos.length; i++)
        '<p:sldLayoutId id="${2147483648 + i}" r:id="rId$i"/>'
    ].join()}</p:sldLayoutIdLst>'
        '<p:txStyles><p:titleStyle>${niveles(Papel.titulo)}</p:titleStyle><p:bodyStyle>${niveles(Papel.ideas)}</p:bodyStyle><p:otherStyle>${niveles(Papel.libre)}</p:otherStyle></p:txStyles></p:sldMaster>';
    f['ppt/slideMasters/_rels/slideMaster1.xml.rels'] = Ooxml.relaciones(rel);
    f['ppt/notesMasters/notesMaster1.xml'] =
        '$_cab<p:notesMaster $_ns><p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill><a:effectLst/></p:bgPr></p:bg><p:spTree>$_grupo'
        '<p:sp><p:nvSpPr><p:cNvPr id="2" name="Lámina"/><p:cNvSpPr><a:spLocks noGrp="1" noRot="1" noChangeAspect="1"/></p:cNvSpPr><p:nvPr><p:ph type="sldImg" idx="2"/></p:nvPr></p:nvSpPr><p:spPr><a:xfrm><a:off x="685800" y="1143000"/><a:ext cx="5486400" cy="3086100"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/><a:ln w="12700"><a:solidFill><a:srgbClr val="999999"/></a:solidFill></a:ln></p:spPr></p:sp>'
        '<p:sp><p:nvSpPr><p:cNvPr id="3" name="Notas"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="body" sz="quarter" idx="1"/></p:nvPr></p:nvSpPr><p:spPr><a:xfrm><a:off x="685800" y="4400550"/><a:ext cx="5486400" cy="3600450"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr>'
        '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:rPr lang="es"/><a:t>Notas</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld><p:clrMap $claro/>'
        '<p:notesStyle><a:lvl1pPr><a:defRPr sz="1200"><a:solidFill><a:srgbClr val="111111"/></a:solidFill></a:defRPr></a:lvl1pPr></p:notesStyle></p:notesMaster>';
    f['ppt/notesMasters/_rels/notesMaster1.xml.rels'] =
        Ooxml.relaciones([('theme', '../theme/theme2.xml')]);
    f['ppt/_rels/presentation.xml.rels'] = Ooxml.relaciones([
      ('slideMaster', 'slideMasters/slideMaster1.xml'),
      ('notesMaster', 'notesMasters/notesMaster1.xml'),
      for (var i = 1; i <= d.laminas.length; i++)
        ('slide', 'slides/slide$i.xml'),
      ('theme', 'theme/theme1.xml'),
    ]);
    f['ppt/presentation.xml'] =
        '$_cab<p:presentation $_ns><p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
        '<p:notesMasterIdLst><p:notesMasterId r:id="rId2"/></p:notesMasterIdLst><p:sldIdLst>${[
      for (var i = 0; i < d.laminas.length; i++)
        '<p:sldId id="${256 + i}" r:id="rId${i + 3}"/>'
    ].join()}</p:sldIdLst>'
        '<p:sldSz cx="${emu(w)}" cy="${emu(h)}"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>';
    return Ooxml.empaqueta(
        f,
        (r) => r == 'ppt/presentation.xml'
            ? '$_tipo.presentation.main+xml'
            : r.contains('/charts/')
                ? Grafico.tipoPieza
                : r.contains('/theme/')
                    ? 'application/vnd.openxmlformats-officedocument.theme+xml'
                    : '$_tipo.${r.split('/').last.replaceAll(RegExp(r'\d*\.xml$'), '')}+xml');
  }

  static bool _iguales(List<Pieza> a, List<Pieza> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }
}

Uint8List guardaPptx(Presentacion d) => _Escribe(d).todo();

// ───────────────────────────────── Abrir ─────────────────────────────────

const _colores = {
  'black': 0x000000, 'white': 0xFFFFFF, 'red': 0xFF0000, 'green': 0x008000, //
  'blue': 0x0000FF, 'yellow': 0xFFFF00, 'gray': 0x808080, 'orange': 0xFFA500,
  'lightGray': 0xD3D3D3, 'dkGray': 0xA9A9A9, 'purple': 0x800080,
};

/// Las formas que no tenemos, por la que más se parece.
const _parecidas = {
  'snip1Rect': 'rect', 'flowChartProcess': 'rect', 'bevel': 'rect', //
  'frame': 'rect', 'plaque': 'roundRect', 'round1Rect': 'roundRect',
  'round2SameRect': 'roundRect', 'round2DiagRect': 'roundRect',
  'flowChartAlternateProcess': 'roundRect',
  'flowChartTerminator': 'roundRect', 'flowChartDecision': 'diamond',
  'flowChartConnector': 'ellipse', 'donut': 'ellipse', 'cloud': 'ellipse',
  'cloudCallout': 'wedgeRoundRectCallout', 'octagon': 'hexagon',
  'wedgeRectCallout': 'wedgeRoundRectCallout',
  'wedgeEllipseCallout': 'wedgeRoundRectCallout', 'plus': 'mathPlus',
  'rtTriangle': 'triangle', 'flowChartInputOutput': 'parallelogram',
  'star4': 'star5', 'star6': 'star5', 'star8': 'star5',
  'upDownArrow': 'leftRightArrow', 'notchedRightArrow': 'rightArrow',
  'stripedRightArrow': 'rightArrow', 'flowChartDocument': 'rect',
  'foldedCorner': 'rect', 'can': 'roundRect', 'cube': 'rect',
};

typedef _Hueco = ({XmlElement? enDiseno, XmlElement? enModelo, String tipo});

class _Lee {
  final ZipDocumento z;
  final String nombre;
  final perdido = <String>{};
  _Lee(this.z, this.nombre);

  double _pt(String? s, [double si = 0]) =>
      (double.tryParse(s ?? '') ?? si * 12700) / 12700;

  // Lo del modelo de láminas en curso.
  late XmlElement? tema;
  late List<int> colores;
  late Map<String, String> mapa;
  XmlElement? modelo, diseno, textoBase;
  late Tema t;
  Map<String, String> rel = const {}, fuera = const {};

  int? color(XmlElement? padre, [int? ph]) {
    final e = padre?.childElements
        .where((e) => e.n.endsWith('Clr') && e.n != 'clrChange')
        .firstOrNull;
    return e == null ? null : _color(e, ph);
  }

  int? _color(XmlElement e, int? ph) {
    int? c;
    switch (e.n) {
      case 'srgbClr':
        c = deHex(e.at('val'));
      case 'sysClr':
        c = deHex(e.at('lastClr')) ??
            (e.at('val') == 'window' ? 0xFFFFFF : 0x111111);
      case 'prstClr':
        c = _colores[e.at('val')] ?? 0x808080;
      case 'scrgbClr':
        int v(String k) =>
            ((double.tryParse(e.at(k) ?? '') ?? 0) / 100000 * 255)
                .round()
                .clamp(0, 255);
        c = v('r') << 16 | v('g') << 8 | v('b');
      case 'schemeClr':
        final n = e.at('val') ?? '';
        if (n == 'phClr') {
          c = ph;
        } else {
          final i = const [
            'lt1', 'dk1', 'lt2', 'dk2', 'accent1', 'accent2', 'accent3', //
            'accent4', 'accent5', 'accent6', 'hlink'
          ].indexOf(mapa[n] ?? n);
          c = i >= 0 && i < colores.length ? colores[i] : null;
        }
    }
    if (c == null) return null;
    for (final m in e.childElements) {
      final v = (double.tryParse(m.at('val') ?? '') ?? 100000) / 100000;
      c = switch (m.n) {
        'lumMod' => _luz(c!, (l) => l * v),
        'lumOff' => _luz(c!, (l) => l + v),
        'tint' => mezcla(0xFFFFFF, c!, v),
        'shade' => mezcla(0, c!, v),
        _ => c
      };
    }
    return c;
  }

  /// Cambia la luminosidad sin tocar el tono.
  static int _luz(int c, double Function(double) f) {
    final r = (c >> 16 & 255) / 255,
        g = (c >> 8 & 255) / 255,
        b = (c & 255) / 255;
    final a = math.max(r, math.max(g, b)), i = math.min(r, math.min(g, b));
    final l = (a + i) / 2, d = a - i;
    final s = d == 0 ? 0.0 : d / (1 - (2 * l - 1).abs());
    final h = d == 0
        ? 0.0
        : a == r
            ? ((g - b) / d) % 6
            : a == g
                ? (b - r) / d + 2
                : (r - g) / d + 4;
    final n = f(l).clamp(0.0, 1.0);
    final x = (1 - (2 * n - 1).abs()) * s,
        y = x * (1 - (h % 2 - 1).abs()),
        m = n - x / 2;
    final (p, q, k) = switch (h.floor() % 6) {
      0 => (x, y, 0.0),
      1 => (y, x, 0.0),
      2 => (0.0, x, y),
      3 => (0.0, y, x),
      4 => (y, 0.0, x),
      _ => (x, 0.0, y)
    };
    int v(double w) => ((w + m) * 255).round().clamp(0, 255);
    return v(p) << 16 | v(q) << 8 | v(k);
  }

  double _alfa(XmlElement? e) {
    final a = e?.dentro('alpha').firstOrNull?.at('val');
    return a == null
        ? 1
        : ((double.tryParse(a) ?? 100000) / 100000).clamp(0, 1);
  }

  /// `(null,)`: dice que no lleva. `null`: no dice nada.
  (Fondo?,)? relleno(XmlElement? pr, {int? ph, Fondo? grupo}) {
    for (final e in pr?.childElements ?? const <XmlElement>[]) {
      switch (e.n) {
        case 'noFill':
          return (null,);
        case 'solidFill':
          return (switch (color(e, ph)) {  final c? => Fondo(c), _ => null},);
        case 'gradFill':
          final gs = e.hijo('gsLst')?.hijos('gs').toList() ?? [];
          gs.sort((a, b) => (int.tryParse(a.at('pos') ?? '') ?? 0)
              .compareTo(int.tryParse(b.at('pos') ?? '') ?? 0));
          final a = color(gs.firstOrNull, ph), b = color(gs.lastOrNull, ph);
          if (a == null) return (null,);
          return (
            Fondo(a,
                hasta: b,
                grados: (double.tryParse(e.hijo('lin')?.at('ang') ?? '') ??
                        5400000) /
                    60000),
          );
        case 'blipFill':
          final i = _bytes(e);
          if (i != null) return (Fondo(0xDDDDDD, imagen: i),);
          return null;
        case 'pattFill':
          final a = color(e.hijo('fgClr'), ph), b = color(e.hijo('bgClr'), ph);
          return (a == null ? null : Fondo(mezcla(b ?? 0xFFFFFF, a, .4)),);
        case 'grpFill':
          return (grupo,);
      }
    }
    return null;
  }

  Uint8List? _bytes(XmlElement e) {
    final r = e.dentro('blip').firstOrNull?.at('embed');
    final b = r == null ? null : z.bytes(rel[r] ?? '');
    if (b != null && Ooxml.medidas(b) != null) return b;
    if (r != null) perdido.add('alguna imagen');
    return null;
  }

  // ── Texto ──

  bool? _si(String? v) => v == null ? null : v == '1' || v == 'true';

  Letra letra(XmlElement? pr, Letra b) {
    if (pr == null) return b;
    final f = pr.hijo('latin')?.at('typeface');
    final alt = double.tryParse(pr.at('baseline') ?? '');
    final u = pr.at('u'), s = pr.at('strike');
    final r = relleno(pr);
    final enlace = fuera[pr.hijo('hlinkClick')?.at('id')];
    return b.con(
        cuerpo: switch (double.tryParse(pr.at('sz') ?? '')) {
          final v? => v / 100,
          _ => b.cuerpo
        },
        negrita: _si(pr.at('b')) ?? b.negrita,
        cursiva: _si(pr.at('i')) ?? b.cursiva,
        subrayado: u == null ? b.subrayado : u != 'none',
        tachado: s == null ? b.tachado : s != 'noStrike',
        color: r?.$1?.color ?? b.color,
        resalte: color(pr.hijo('highlight')) ?? b.resalte,
        familia: f == null || f.isEmpty
            ? b.familia
            : f.startsWith('+mj')
                ? t.familiaTitulo
                : f.startsWith('+')
                    ? t.familia
                    : f,
        altura: alt == null ? b.altura : alt.sign.toInt(),
        enlace: enlaceSeguro(enlace) ? enlace : null);
  }

  /// Los párrafos de [cuerpo] con lo que heredan. [listas]: de lo más general a lo suyo.
  List<Parrafo> parrafos(
      XmlElement cuerpo, List<XmlElement?> listas, Forma forma, Letra base,
      {int? tono, bool? fuerte}) {
    final out = <Parrafo>[];
    for (final p in cuerpo.hijos('p')) {
      final pr = p.hijo('pPr');
      final nivel = (int.tryParse(pr?.at('lvl') ?? '') ?? 0).clamp(0, 8);
      final cadena = [for (final l in listas) l?.hijo('lvl${nivel + 1}pPr'), pr]
          .nonNulls
          .toList();
      T? ult<T>(T? Function(XmlElement) f) {
        for (final e in cadena.reversed) {
          final v = f(e);
          if (v != null) return v;
        }
        return null;
      }

      var le = base;
      // El color de una forma o de una tabla manda sobre la letra general, no sobre la suya.
      final general = listas.firstOrNull == null
          ? null
          : listas.first!.hijo('lvl${nivel + 1}pPr');
      for (final e in cadena) {
        le = letra(e.hijo('defRPr'), le);
        if (identical(e, general)) {
          le = le.con(color: tono ?? le.color, negrita: fuerte ?? le.negrita);
        }
      }
      final trozos = <Tramo>[];
      for (final r in p.childElements) {
        switch (r.n) {
          case 'r' || 'fld':
            final x = letra(r.hijo('rPr'), le);
            trozos.add(Tramo(
                (r.hijo('t')?.innerText ?? '').replaceAll('\v', '\n'),
                x.enlace == null ? x : x.con(subrayado: false)));
          case 'br':
            trozos.add(Tramo('\n', letra(r.hijo('rPr'), le)));
        }
      }
      final vineta = ult((e) => e.childElements
          .where((x) =>
              const {'buNone', 'buChar', 'buAutoNum', 'buBlip'}.contains(x.n))
          .firstOrNull
          ?.n);
      final tipo = switch (vineta) {
        'buAutoNum' => TipoParrafo.numero,
        'buChar' || 'buBlip' => TipoParrafo.punto,
        _ => TipoParrafo.texto
      };
      double? espacio(String que) {
        final e = ult((e) => e.hijo(que));
        final pts = double.tryParse(e?.hijo('spcPts')?.at('val') ?? '');
        if (pts != null) return pts / 100;
        final pct = double.tryParse(e?.hijo('spcPct')?.at('val') ?? '');
        return pct == null ? null : pct / 100000 * (le.cuerpo ?? 18) * 1.2;
      }

      final ln = double.tryParse(
          ult((e) => e.hijo('lnSpc'))?.hijo('spcPct')?.at('val') ?? '');
      final al = switch (ult((e) => e.at('algn'))) {
        'ctr' => Alinea.centro,
        'r' => Alinea.derecha,
        'just' || 'dist' => Alinea.justificado,
        _ => Alinea.izquierda
      };
      final margen = _pt(ult((e) => e.at('marL')));
      final lista = tipo.esLista;
      // Con la viñeta de un párrafo vacío no hay nada que marcar.
      out.add(Parrafo.rico(
          tipo,
          Rico(
              [for (final x in trozos) Tramo(x.t, x.letra.menos(forma.letra))]),
          alinea: al == forma.alinea ? null : al,
          interlinea: _o((ln ?? 100000) / 100000, forma.interlinea),
          antes: _o(espacio('spcBef') ?? 0, forma.antes),
          despues: _o(espacio('spcAft') ?? 0, forma.despues),
          nivel:
              lista ? nivel : (margen / Maqueta.sangria).round().clamp(0, 8)));
    }
    return out;
  }

  static double? _o(double v, double si) => (v - si).abs() < .011 ? null : v;

  // ── Piezas ──

  static XmlElement? _ph(XmlElement e) => e.childElements
      .where((x) => x.n.startsWith('nv'))
      .firstOrNull
      ?.hijo('nvPr')
      ?.hijo('ph');

  XmlElement? _busca(
          XmlElement? raiz, bool Function(String tipo, String? idx) f) =>
      raiz?.hijo('cSld')?.hijo('spTree')?.childElements.where((e) {
        final ph = _ph(e);
        return ph != null && f(ph.at('type') ?? 'body', ph.at('idx'));
      }).firstOrNull;

  _Hueco? hueco(XmlElement e) {
    final ph = _ph(e);
    if (ph == null) return null;
    final idx = ph.at('idx'), t0 = ph.at('type');
    final d = (idx == null ? null : _busca(diseno, (_, i) => i == idx)) ??
        (t0 == null ? null : _busca(diseno, (t, _) => t == t0));
    final tipo = t0 ?? (d == null ? null : _ph(d)?.at('type')) ?? 'body';
    final general = const {
          'ctrTitle': 'title', 'subTitle': 'body', 'obj': 'body', //
          'tbl': 'body', 'chart': 'body', 'dgm': 'body', 'pic': 'body'
        }[tipo] ??
        tipo;
    return (
      enDiseno: d,
      enModelo: _busca(modelo, (t, _) => t == general || t == tipo),
      tipo: tipo
    );
  }

  /// [sitio] pasa las medidas de un grupo a las de la lámina.
  void lee(
      XmlElement e,
      List<(String, Pieza)> out,
      (double, double, double, double) Function(double, double, double, double)
          sitio,
      {double giro = 0,
      bool adorno = false,
      Fondo? grupo}) {
    switch (e.n) {
      case 'AlternateContent':
        final c = e.hijo('Fallback') ?? e.hijo('Choice');
        for (final x in c?.childElements ?? const <XmlElement>[]) {
          lee(x, out, sitio, giro: giro, adorno: adorno, grupo: grupo);
        }
        return;
      case 'grpSp':
        final pr = e.hijo('grpSpPr'), x = pr?.hijo('xfrm');
        final o = x?.hijo('off'), s = x?.hijo('ext');
        final co = x?.hijo('chOff'), cs = x?.hijo('chExt');
        final w = _pt(s?.at('cx')), h = _pt(s?.at('cy'));
        final cw = _pt(cs?.at('cx')), ch = _pt(cs?.at('cy'));
        final kx = cw <= 0 ? 1.0 : w / cw, ky = ch <= 0 ? 1.0 : h / ch;
        final g = (double.tryParse(x?.at('rot') ?? '') ?? 0) / 60000;
        final ox = _pt(o?.at('x')), oy = _pt(o?.at('y'));
        final a = g * math.pi / 180, mx = ox + w / 2, my = oy + h / 2;
        final desde = out.length;
        for (final k in e.childElements) {
          lee(k, out, (px, py, pw, ph) {
            var nx = ox + (px - _pt(co?.at('x'))) * kx,
                ny = oy + (py - _pt(co?.at('y'))) * ky;
            final nw = pw * kx, nh = ph * ky;
            if (g != 0) {
              final dx = nx + nw / 2 - mx, dy = ny + nh / 2 - my;
              nx = mx + dx * math.cos(a) - dy * math.sin(a) - nw / 2;
              ny = my + dx * math.sin(a) + dy * math.cos(a) - nh / 2;
            }
            return sitio(nx, ny, nw, nh);
          },
              giro: giro + g,
              adorno: adorno,
              grupo: relleno(pr, grupo: grupo)?.$1 ?? grupo);
        }
        // Un grupo dentro de otro es del de fuera.
        final n = out.fold(0, (m, x) => math.max(m, x.$2.grupo)) + 1;
        for (var i = desde; i < out.length; i++) {
          out[i] = (out[i].$1, out[i].$2.con(grupo: n));
        }
        return;
      case 'sp' || 'cxnSp' || 'pic' || 'graphicFrame':
        break;
      default:
        return;
    }
    final h = hueco(e);
    if (adorno && h != null) return;
    if (const {'sldNum', 'ftr', 'dt', 'hdr'}.contains(h?.tipo)) return;
    final nv = e.childElements.where((x) => x.n.startsWith('nv')).firstOrNull;
    final cnv = nv?.hijo('cNvPr');
    if (_si(cnv?.at('hidden')) == true) return;
    final id = cnv?.at('id') ?? '', alt = cnv?.at('descr') ?? '';
    final sp = e.hijo('spPr');
    final xf = sp?.hijo('xfrm') ??
        e.hijo('xfrm') ??
        h?.enDiseno?.hijo('spPr')?.hijo('xfrm') ??
        h?.enModelo?.hijo('spPr')?.hijo('xfrm');
    if (xf == null) return;
    final (x, y, w, alto) = sitio(
        _pt(xf.hijo('off')?.at('x')),
        _pt(xf.hijo('off')?.at('y')),
        _pt(xf.hijo('ext')?.at('cx')),
        _pt(xf.hijo('ext')?.at('cy')));
    final g = (giro + (double.tryParse(xf.at('rot') ?? '') ?? 0) / 60000) % 360;
    final estilo = e.hijo('style');
    int? delEstilo(String que) {
      final r = estilo?.hijo(que);
      return r == null || r.at('idx') == '0' ? null : color(r);
    }

    final ln = sp?.hijo('ln');
    final rl = relleno(ln, ph: delEstilo('lnRef'));
    final borde = rl == null
        ? (ln == null || estilo != null ? delEstilo('lnRef') : null)
        : rl.$1?.color;
    var p = Pieza(x, y, w, alto,
        giro: g,
        espejoH: _si(xf.at('flipH')) ?? false,
        espejoV: _si(xf.at('flipV')) ?? false,
        borde: borde,
        grueso: _pt(ln?.at('w'), .75).clamp(.25, 60),
        rayas: !const {null, 'solid'}.contains(ln?.hijo('prstDash')?.at('val')),
        sombra: sp?.dentro('outerShdw').isNotEmpty ?? false,
        puntaInicio:
            !const {null, 'none'}.contains(ln?.hijo('headEnd')?.at('type')),
        puntaFin:
            !const {null, 'none'}.contains(ln?.hijo('tailEnd')?.at('type')));

    if (e.n == 'graphicFrame') {
      _marco(e, p, id, alt, out);
      return;
    }
    if (e.n == 'pic') {
      final bf = e.hijo('blipFill');
      final b = bf == null ? null : _bytes(bf);
      if (nv?.dentro('videoFile').isNotEmpty == true ||
          nv?.dentro('audioFile').isNotEmpty == true) {
        perdido.add('el vídeo o el sonido');
      }
      if (b == null) return;
      final s = bf!.hijo('srcRect');
      double q(String k) =>
          ((double.tryParse(s?.at(k) ?? '') ?? 0) / 100000).clamp(0, .95);
      final r = (i: q('l'), a: q('t'), d: q('r'), b: q('b'));
      final op = bf.dentro('alphaModFix').firstOrNull?.at('amt');
      out.add((
        id,
        p.con(
            imagen: Imagen.de(b, alt),
            opaco: op == null
                ? 1
                : ((double.tryParse(op) ?? 1e5) / 1e5).clamp(0, 1),
            recorte: r.i + r.a + r.d + r.b == 0 ? null : r)
      ));
      return;
    }

    // ── Forma ──
    final prst = sp?.hijo('prstGeom')?.at('prst');
    final trazo = _trazo(sp?.hijo('custGeom'));
    FormaPieza f = FormaPieza.rect;
    if (trazo != null) {
      f = FormaPieza.libre;
    } else if (e.n == 'cxnSp' ||
        prst == 'line' ||
        (prst?.contains('Connector') ?? false) &&
            prst != 'flowChartConnector') {
      f = FormaPieza.linea;
    } else if (prst != null && prst != 'rect') {
      final n = _parecidas[prst] ?? prst;
      f = FormaPieza.values.where((v) => v.prst == n).firstOrNull ??
          FormaPieza.rect;
      if (f.prst != prst) perdido.add('la forma exacta de algún dibujo');
    }
    final rr = relleno(sp, ph: delEstilo('fillRef'), grupo: grupo) ??
        relleno(h?.enDiseno?.hijo('spPr')) ??
        relleno(h?.enModelo?.hijo('spPr'));
    final fondo = rr == null
        ? switch (delEstilo('fillRef')) { final c? => Fondo(c), _ => null }
        : rr.$1;
    final papel = switch (h?.tipo) {
      'ctrTitle' => Papel.titular,
      'title' => Papel.titulo,
      'subTitle' => Papel.subtitulo,
      'body' || 'obj' => Papel.ideas,
      _ => Papel.libre
    };
    p = Pieza(x, y, w, alto,
        giro: g,
        espejoH: p.espejoH,
        espejoV: p.espejoV,
        borde: borde,
        grueso: p.grueso,
        rayas: p.rayas,
        sombra: p.sombra,
        puntaInicio: p.puntaInicio,
        puntaFin: p.puntaFin,
        papel: papel,
        forma: f,
        trazo: trazo,
        relleno: f == FormaPieza.linea ? null : fondo,
        opaco: _alfa(
            sp?.childElements.where((e) => e.n.endsWith('Fill')).firstOrNull));
    final tx = e.hijo('txBody');
    if (tx == null || p.esLinea) {
      if (p.borde == null && p.relleno == null) return;
      out.add((id, p));
      return;
    }
    // Un dibujo con texto: el dibujo y, encima, su texto.
    if (f == FormaPieza.libre) {
      if (p.borde != null || p.relleno != null) out.add((id, p));
      p = Pieza(x, y, w, alto, giro: g, papel: papel);
    }
    p = _conTexto(p, tx, h, estilo, fondo);
    final vacio = !p.escrita;
    if (vacio && p.relleno == null && p.borde == null && h == null) return;
    if (vacio && h != null && papel == Papel.libre) return;
    out.add((id, p));
  }

  Pieza _conTexto(
      Pieza p, XmlElement tx, _Hueco? h, XmlElement? estilo, Fondo? detras) {
    final cajas = [
      tx.hijo('bodyPr'),
      h?.enDiseno?.hijo('txBody')?.hijo('bodyPr'),
      h?.enModelo?.hijo('txBody')?.hijo('bodyPr')
    ].nonNulls;
    String? de(String k) => cajas.map((e) => e.at(k)).nonNulls.firstOrNull;
    final estilos = modelo?.hijo('txStyles');
    final grupo = h == null
        ? null
        : estilos?.hijo(const {'ctrTitle', 'title'}.contains(h.tipo)
            ? 'titleStyle'
            : const {'body', 'subTitle', 'obj'}.contains(h.tipo)
                ? 'bodyStyle'
                : 'otherStyle');
    final n = Pieza(p.x, p.y, p.w, p.h,
        giro: p.giro,
        espejoH: p.espejoH,
        espejoV: p.espejoV,
        borde: p.borde,
        grueso: p.grueso,
        opaco: p.opaco,
        rayas: p.rayas,
        sombra: p.sombra,
        papel: p.papel,
        forma: p.forma,
        relleno: p.relleno,
        ancla: switch (de('anchor')) {
          'ctr' => Ancla.medio,
          'b' => Ancla.abajo,
          _ => Ancla.arriba
        },
        margenX: de('lIns') == null && de('rIns') == null
            ? 7.2
            : (_pt(de('lIns'), 7.2) + _pt(de('rIns'), 7.2)) / 2,
        margenY: de('tIns') == null && de('bIns') == null
            ? 3.6
            : (_pt(de('tIns'), 3.6) + _pt(de('bIns'), 3.6)) / 2);
    final forma = t.formasDe(n)[TipoParrafo.texto]!;
    final fr = estilo?.hijo('fontRef');
    final base = Letra(
        cuerpo: 18,
        familia: t.familia,
        color: (fr == null ? null : color(fr)) ?? t.tinta);
    final tono = h == null && fr != null ? color(fr) : null;
    var ps = parrafos(
        tx,
        [
          if (h == null) textoBase,
          grupo,
          h?.enModelo?.hijo('txBody')?.hijo('lstStyle'),
          h?.enDiseno?.hijo('txBody')?.hijo('lstStyle'),
          tx.hijo('lstStyle')
        ],
        forma,
        base,
        tono: tono);
    if (de('vert') case final v? when v != 'horz') {
      perdido.add('el texto en vertical');
    }
    if (ps.every((x) => x.rico.esVacio)) {
      ps = [
        Parrafo.vacio(
            n.papel == Papel.ideas ? TipoParrafo.punto : TipoParrafo.texto)
      ];
    }
    var r = n.con(texto: ps);
    // Sin partir líneas: un poco más de sitio, por si nuestra letra es más ancha.
    if (de('wrap') == 'none') {
      final mas = p.w * .12 + 4;
      r = r.con(
          w: p.w + mas,
          x: switch (ps.first.alinea ?? forma.alinea) {
            Alinea.centro => p.x - mas / 2,
            Alinea.derecha => p.x - mas,
            _ => p.x
          });
    }
    return r;
  }

  List<Punto>? _trazo(XmlElement? g) {
    final caminos = g?.hijo('pathLst')?.hijos('path').toList();
    if (caminos == null || caminos.isEmpty) return null;
    final c = caminos.first;
    final w = double.tryParse(c.at('w') ?? '') ?? 0,
        h = double.tryParse(c.at('h') ?? '') ?? 0;
    if (w <= 0 || h <= 0) return null;
    final out = <Punto>[];
    var partes = 0;
    for (final e in c.childElements) {
      final q = [
        for (final p in e.hijos('pt'))
          (
            (double.tryParse(p.at('x') ?? '') ?? 0) / w,
            (double.tryParse(p.at('y') ?? '') ?? 0) / h
          )
      ];
      switch (e.n) {
        case 'moveTo':
          partes++;
          out.addAll(q);
        case 'lnTo':
          out.addAll(q);
        case 'cubicBezTo' || 'quadBezTo' when out.isNotEmpty && q.length >= 2:
          final a = out.last;
          for (var i = 1; i <= 10; i++) {
            final t = i / 10, u = 1 - t;
            double v(double Function(Punto) f) => q.length == 2
                ? u * u * f(a) + 2 * u * t * f(q[0]) + t * t * f(q[1])
                : u * u * u * f(a) +
                    3 * u * u * t * f(q[0]) +
                    3 * u * t * t * f(q[1]) +
                    t * t * t * f(q[2]);
            out.add((v((p) => p.$1), v((p) => p.$2)));
          }
        case 'arcTo':
          perdido.add('la forma exacta de algún dibujo');
      }
    }
    if (partes > 1 || caminos.length > 1) {
      perdido.add('la forma exacta de algún dibujo');
    }
    return out.length < 2 ? null : out;
  }

  void _marco(
      XmlElement e, Pieza p, String id, String alt, List<(String, Pieza)> out) {
    final datos = e.dentro('graphicData').firstOrNull;
    if (datos?.dentro('chart').firstOrNull case final c?) {
      final g = Grafico.lee(z.xml(rel[c.at('id')] ?? '')?.rootElement);
      g == null
          ? perdido.add('algún gráfico')
          : out.add((id, p.con(grafico: g.grafico, borde: null)));
      return;
    }
    if (datos?.hijo('tbl') case final tb?) {
      final anchos = [
        for (final c
            in tb.hijo('tblGrid')?.hijos('gridCol') ?? const <XmlElement>[])
          math.max(1.0, _pt(c.at('w')))
      ];
      final pieza =
          Pieza(p.x, p.y, p.w, p.h, texto: [Parrafo.tabla(Tabla.nueva(1, 1))]);
      final forma = t.formasDe(pieza)[TipoParrafo.texto]!;
      final conCab = _si(tb.hijo('tblPr')?.at('firstRow')) ?? false;
      final conEstilo = tb.hijo('tblPr')?.hijo('tableStyleId') != null;
      int? borde;
      final filas = <List<CeldaTexto>>[];
      for (final (i, r) in tb.hijos('tr').indexed) {
        final f = <CeldaTexto>[];
        for (final c in r.hijos('tc')) {
          if (_si(c.at('hMerge')) == true) continue;
          if (_si(c.at('vMerge')) == true || c.at('rowSpan') != null) {
            perdido.add('las celdas unidas hacia abajo');
          }
          final pr = c.hijo('tcPr');
          final cab = i == 0 && conCab;
          // El estilo de una tabla no viene en el archivo: el habitual, con el tema.
          final fr = relleno(pr);
          final fondo = fr != null
              ? fr.$1?.color
              : !conEstilo
                  ? null
                  : cab
                      ? t.acentos.first
                      : i.isOdd
                          ? mezcla(t.fondo.medio, t.acentos.first, .18)
                          : mezcla(t.fondo.medio, t.acentos.first, .08);
          final base = Letra(
              cuerpo: 18,
              familia: t.familia,
              negrita: cab ? true : null,
              color: fondo != null && cab ? tintaSobre(fondo) : t.tinta);
          final suya = cab ? forma.letra.con(negrita: true) : forma.letra;
          final tx = c.hijo('txBody');
          final ps = tx == null
              ? const <Parrafo>[]
              : parrafos(
                  tx, [textoBase, tx.hijo('lstStyle')], Forma(suya), base,
                  tono: base.color, fuerte: base.negrita);
          var rico = Rico.vacio;
          for (final (k, x) in ps.indexed) {
            rico = k == 0 ? x.rico : rico + Rico.de('\n') + x.rico;
          }
          borde ??= relleno(pr?.hijo('lnB'))?.$1?.color;
          f.add(CeldaTexto(rico,
              alinea: ps.firstOrNull?.alinea,
              fondo: fondo,
              columnas: int.tryParse(c.at('gridSpan') ?? '') ?? 1));
        }
        if (f.isNotEmpty) filas.add(f);
      }
      if (filas.isEmpty) return;
      final tabla = Tabla(filas,
          anchos: anchos,
          cabecera: conCab,
          borde: borde ?? (conEstilo ? t.fondo.medio : null));
      out.add((
        id,
        Pieza(p.x, p.y, p.w, p.h,
            margenX: 0, margenY: 0, texto: [Parrafo.tabla(tabla)])
      ));
      return;
    }
    // Un esquema: su dibujo ya hecho va en otra pieza.
    if (datos?.dentro('relIds').firstOrNull case final r?) {
      final dm = z.xml(rel[r.at('dm')] ?? '')?.rootElement;
      final dib = dm?.dentro('dataModelExt').firstOrNull?.at('relId');
      final x = z.xml(rel[dib] ?? '')?.rootElement;
      final arbol = x?.dentro('spTree').firstOrNull;
      if (arbol != null) {
        for (final s in arbol.childElements) {
          lee(s, out, (a, b, w, h) => (p.x + a, p.y + b, w, h));
        }
        return;
      }
    }
    perdido.add('algún objeto incrustado');
  }

  // ── Láminas ──

  Presentacion todo() {
    final raiz = z.xml('ppt/presentation.xml')?.rootElement;
    if (raiz == null) {
      throw DocumentoIlegible('No es una presentación (.pptx).');
    }
    final rp = z.relaciones('ppt/presentation.xml');
    textoBase = raiz.hijo('defaultTextStyle');
    final s = raiz.hijo('sldSz');
    final w = _pt(s?.at('cx'), 960), h = _pt(s?.at('cy'), 540);
    if (w < 50 || h < 50) {
      throw DocumentoIlegible('El archivo está dañado.');
    }
    final modelos = <String,
        (XmlElement?, XmlElement?, List<int>, Map<String, String>, Tema)>{};
    final adornos = <String, List<Pieza>>{};
    final laminas = <Lamina>[];
    Tema? elTema;
    var numeros = false, pie = '';
    for (final r
        in raiz.hijo('sldIdLst')?.childElements ?? const <XmlElement>[]) {
      final ruta = rp[r.attributes
          .where((a) => a.name.local == 'id' && a.name.prefix != null)
          .firstOrNull
          ?.value];
      final x = z.xml(ruta ?? '')?.rootElement;
      if (x == null || ruta == null) continue;
      String? va(String pieza, String carpeta) => z
          .relaciones(pieza)
          .values
          .where((v) => v.contains('/$carpeta/'))
          .firstOrNull;
      final rd = va(ruta, 'slideLayouts') ?? '';
      final rm = va(rd, 'slideMasters') ?? '';
      diseno = z.xml(rd)?.rootElement;
      final (m, tx, cs, mp, te) = modelos[rm] ??= _modelo(rm, elTema);
      modelo = m;
      tema = tx;
      colores = cs;
      mapa = mp;
      t = te;
      elTema ??= te;
      final nuestro = Tema.todos.contains(t);

      // Los adornos del modelo y del diseño, una vez por diseño.
      final decor = nuestro
          ? null
          : adornos[rd] ??= () {
              final o = <(String, Pieza)>[];
              for (final (pieza, donde) in [(rm, m), (rd, diseno)]) {
                if (donde == null) continue;
                if (donde == m && _si(diseno?.at('showMasterSp')) == false) {
                  continue;
                }
                rel = z.relaciones(pieza);
                fuera = const {};
                for (final e
                    in donde.hijo('cSld')?.hijo('spTree')?.childElements ??
                        const <XmlElement>[]) {
                  lee(e, o, (a, b, c, d) => (a, b, c, d), adorno: true);
                }
              }
              return [for (final (_, p) in o) p];
            }();
      Fondo? fondoDe(XmlElement? e, String pieza) {
        final bg = e?.hijo('cSld')?.hijo('bg');
        if (bg == null) return null;
        rel = z.relaciones(pieza);
        return relleno(bg.hijo('bgPr'))?.$1 ??
            switch (color(bg.hijo('bgRef'))) {
              final c? => Fondo(c),
              _ => null
            };
      }

      final fondo = fondoDe(x, ruta) ?? fondoDe(diseno, rd);
      t = te.sobre(fondo);
      rel = z.relaciones(ruta);
      fuera = enlacesDe(z, ruta);
      final o = <(String, Pieza)>[];
      for (final e in x.hijo('cSld')?.hijo('spTree')?.childElements ??
          const <XmlElement>[]) {
        lee(e, o, (a, b, c, d) => (a, b, c, d));
        final ph = _ph(e)?.at('type');
        if (ph == 'sldNum') numeros = true;
        if (ph == 'ftr' && pie.isEmpty) {
          pie = [for (final t in e.dentro('t')) t.innerText].join().trim();
        }
      }
      final notas = va(ruta, 'notesSlides');
      final cuerpoNotas = z
          .xml(notas ?? '')
          ?.rootElement
          .hijo('cSld')
          ?.hijo('spTree')
          ?.hijos('sp')
          .where((e) => _ph(e)?.at('type') == 'body')
          .firstOrNull
          ?.hijo('txBody');
      final tr = x.dentro('transition').lastOrNull;
      final piezas = _entradas(x.hijo('timing'), o);
      final nom = diseno?.hijo('cSld')?.at('name') ?? '';
      laminas.add(Lamina(piezas,
          diseno: Diseno.values.where((d) => d.nombre == nom).firstOrNull ??
              (piezas.any((p) => p.papel == Papel.titular)
                  ? Diseno.portada
                  : Diseno.vacia),
          fondo: fondo,
          decor: _si(x.at('showMasterSp')) == false ? const [] : decor,
          notas: [
            for (final p in cuerpoNotas?.hijos('p') ?? const <XmlElement>[])
              [for (final t in p.dentro('t')) t.innerText].join()
          ].join('\n').trim(),
          transicion: tr == null
              ? Transicion.ninguna
              : switch (tr.childElements.firstOrNull?.n) {
                  null => tr.at('advTm') != null
                      ? Transicion.ninguna
                      : Transicion.fundido,
                  'push' || 'pan' || 'conveyor' => Transicion.empuje,
                  'wipe' || 'split' || 'blinds' => Transicion.barrido,
                  'cover' || 'pull' => Transicion.tapar,
                  'zoom' || 'warp' || 'newsflash' => Transicion.acercar,
                  _ => Transicion.fundido
                },
          segundos: switch (double.tryParse(tr?.at('advTm') ?? '')) {
            final v? => v / 1000,
            _ => null
          },
          oculta: _si(x.at('show')) == false));
    }
    if (laminas.isEmpty) {
      throw DocumentoIlegible('La presentación no tiene láminas.');
    }
    if (modelos.length > 1) perdido.add('los otros temas de color');
    return Presentacion([for (final l in laminas) _titulada(l)],
        nombre: nombre,
        tema: elTema,
        ancho: w,
        alto: h,
        numeros: numeros,
        pie: pie,
        avisos: perdido.isEmpty
            ? const []
            : [
                'No se han podido traer tal cual: ${perdido.join(', ')}. El archivo original no cambia.'
              ]);
  }

  (XmlElement?, XmlElement?, List<int>, Map<String, String>, Tema) _modelo(
      String rm, Tema? otro) {
    final m = z.xml(rm)?.rootElement;
    final rt =
        z.relaciones(rm).values.where((v) => v.contains('/theme/')).firstOrNull;
    final tx = z.xml(rt ?? '')?.rootElement;
    colores = coloresTema(tx);
    final cm = m?.hijo('clrMap');
    mapa = {
      for (final a in cm?.attributes ?? const <XmlAttribute>[])
        a.name.local: a.value
    };
    tema = tx;
    rel = z.relaciones(rm);
    String familia(String k) =>
        tx?.dentro(k).firstOrNull?.hijo('latin')?.at('typeface') ?? '';
    int c(String n, int si) {
      final i = const [
        'lt1', 'dk1', 'lt2', 'dk2', 'accent1', 'accent2', 'accent3', //
        'accent4', 'accent5', 'accent6'
      ].indexOf(mapa[n] ?? n);
      return i >= 0 && i < colores.length ? colores[i] : si;
    }

    final bg = m?.hijo('cSld')?.hijo('bg');
    final claro = c('bg1', 0xFFFFFF);
    final fondo = relleno(bg?.hijo('bgPr'))?.$1 ??
        Fondo(color(bg?.hijo('bgRef')) ?? claro);
    final n = tx?.at('name') ?? '';
    final suyo = n.startsWith(_nombreTema)
        ? Tema.todos
            .where((t) => t.nombre == n.substring(_nombreTema.length))
            .firstOrNull
        : null;
    final te = suyo != null &&
            suyo.fondo.color == fondo.color &&
            suyo.tinta == c('tx1', 0)
        ? suyo
        : otro ??
            Tema(
                n.isEmpty ? 'Del archivo' : n,
                fondo,
                c('tx1', 0x111111),
                mezcla(c('tx1', 0x111111), fondo.medio, .35),
                [for (var i = 1; i <= 6; i++) c('accent$i', 0x257DE0)],
                familia: familia('minorFont').isEmpty
                    ? 'Calibri'
                    : familia('minorFont'),
                titulos:
                    familia('majorFont').isEmpty ? null : familia('majorFont'));
    return (m, tx, colores, mapa, te);
  }

  List<Pieza> _entradas(XmlElement? timing, List<(String, Pieza)> o) {
    final out = [for (final (_, p) in o) p];
    final seq = timing
        ?.dentro('cTn')
        .where((e) => e.at('nodeType') == 'mainSeq')
        .firstOrNull;
    if (seq == null) return out;
    var turno = 0;
    for (final toque
        in seq.hijo('childTnLst')?.childElements ?? const <XmlElement>[]) {
      turno++;
      for (final e in toque.dentro('cTn')) {
        final clase = e.at('presetClass');
        if (clase == null) continue;
        if (clase != 'entr') {
          perdido.add('alguna animación');
          continue;
        }
        final a = e.dentro('spTgt').firstOrNull;
        final i = o.indexWhere((x) => x.$1 == a?.at('spid'));
        if (i < 0) continue;
        final ya = out[i].entrada != Entrada.ninguna;
        out[i] = out[i].con(
            turno: ya ? null : turno,
            porParrafos: a!.dentro('pRg').isNotEmpty ? true : null,
            entrada: ya
                ? null
                : switch (int.tryParse(e.at('presetID') ?? '')) {
                    1 => Entrada.aparece,
                    2 || 42 || 47 => Entrada.sube,
                    22 || 16 || 18 => Entrada.barre,
                    23 || 53 || 31 => Entrada.crece,
                    _ => Entrada.funde
                  });
      }
    }
    // Los turnos seguidos de una lista cuentan como uno.
    final orden = {
      for (final p in out)
        if (p.entrada != Entrada.ninguna) p.turno
    }.toList()
      ..sort();
    return [
      for (final p in out)
        p.entrada == Entrada.ninguna
            ? p
            : p.con(turno: orden.indexOf(p.turno) + 1)
    ];
  }

  /// Muchas presentaciones ajenas no dicen cuál es su título: el texto más grande de arriba.
  Lamina _titulada(Lamina l) {
    if (l.piezas.any((p) => p.papel.esTitulo)) return l;
    int? mejor;
    var tam = 0.0;
    for (final (i, p) in l.piezas.indexed) {
      if (!p.conTexto ||
          !p.escrita ||
          p.tabla != null ||
          p.papel != Papel.libre) {
        continue;
      }
      if (p.llano.length > 120 || !p.crece) continue;
      final f = t.formasDe(p)[TipoParrafo.texto]!.letra.cuerpo ?? 18;
      final c = p.texto
          .expand((x) => x.rico.tramos)
          .fold(0.0, (m, x) => math.max(m, x.letra.cuerpo ?? f));
      if (c > tam + .5) {
        tam = c;
        mejor = i;
      }
    }
    if (mejor == null || tam < 20) return l;
    final p = l.piezas[mejor], n = p.con(papel: Papel.titulo);
    final a = t.formasDe(p)[TipoParrafo.texto]!,
        b = t.formasDe(n)[TipoParrafo.texto]!;
    return l.conPieza(
        mejor,
        n.con(texto: [
          for (final x in p.texto)
            x.con(
                alinea: x.alinea ?? a.alinea,
                interlinea: x.interlinea ?? a.interlinea,
                antes: x.antes ?? a.antes,
                despues: x.despues ?? a.despues,
                rico: Rico([
                  for (final r in x.rico.tramos)
                    Tramo(r.t, r.letra.sobre(a.letra).menos(b.letra))
                ]))
        ]));
  }
}

Presentacion abrePptx(Uint8List bytes, String nombre) =>
    _Lee(ZipDocumento(bytes), nombre).todo();
