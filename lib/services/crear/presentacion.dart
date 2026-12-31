// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/presentacion.dart
//
// Una presentación: el modelo escribe un guion por líneas y aquí se convierte en
// láminas y en un PowerPoint. El guion es también lo que edita la persona.
//
//   título: Los volcanes
//   lámina: Qué son
//   - Aberturas por las que sale magma
//   notas: Empezar con una foto del Etna.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../code/gramatica_code.dart';

class Lamina {
  final String titulo, notas;
  final List<String> puntos;
  const Lamina(this.titulo, this.puntos, [this.notas = '']);
}

class Presentacion {
  final String titulo;
  final List<Lamina> laminas;
  const Presentacion(this.titulo, this.laminas);

  static const instrucciones = '''
Escribes presentaciones. Usa el idioma de la petición. Responde solo con este formato, sin nada más:

título: <título de la presentación>
lámina: <título corto de la lámina>
- <idea en una frase corta>
- <otra idea>
notas: <lo que dirá quien presenta, una o dos frases>

Haz las láminas que se pidan; si no se dice, seis. De dos a cinco ideas por lámina, sin repetir. No inventes cifras ni fuentes.''';

  static const gramatica = '''
root ::= pienso? "título: " texto "\\n"+ lamina{2,20}
lamina ::= "lámina: " texto "\\n" punto punto punto? punto? punto? "notas: " texto "\\n"+
punto ::= "- " texto "\\n"
texto ::= [^ \\n] [^\\n]{0,240}
${GramaticaCode.pienso}
''';

  static final _marca = RegExp(
      r'^[#*\s]*(t[ií]tulo|l[aá]mina|diapositiva|notas?)(?:\s+\d+)?\s*:\s*',
      caseSensitive: false);

  /// Lee el guion, también a medio escribir. `null` si todavía no hay láminas.
  static Presentacion? leer(String guion) {
    var titulo = '';
    final laminas = <Lamina>[];
    String? actual;
    var puntos = <String>[], notas = '';
    void cierra() {
      if (actual != null) laminas.add(Lamina(actual, puntos, notas));
      puntos = [];
      notas = '';
    }

    String limpio(String s) => s.replaceAll('**', '').trim();
    for (final cruda in guion.split('\n')) {
      final l = cruda.trim();
      if (l.isEmpty || l.startsWith('```')) continue;
      final m = _marca.firstMatch(l);
      if (m != null) {
        final resto = limpio(l.substring(m.end));
        switch (m[1]!.toLowerCase()[0]) {
          case 't':
            if (titulo.isEmpty) titulo = resto;
          case 'n':
            notas = resto;
          default:
            cierra();
            actual = resto;
        }
      } else if (actual != null && RegExp(r'^[-*•]\s+').hasMatch(l)) {
        puntos.add(limpio(l.replaceFirst(RegExp(r'^[-*•]\s+'), '')));
      }
    }
    cierra();
    if (laminas.isEmpty) return null;
    return Presentacion(
        titulo.isEmpty ? laminas.first.titulo : titulo, laminas);
  }

  String get guion => [
        'título: $titulo',
        for (final l in laminas) ...[
          '',
          'lámina: ${l.titulo}',
          for (final p in l.puntos) '- $p',
          if (l.notas.isNotEmpty) 'notas: ${l.notas}',
        ],
      ].join('\n');

  // ───────────────────────────── PowerPoint ─────────────────────────────

  static const _ns =
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"';
  static const _rel =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const _tipo =
      'application/vnd.openxmlformats-officedocument.presentationml';
  static const _cab =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';
  static const _grupo =
      '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>';
  static const _mapa =
      'bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" '
      'accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"';

  /// XML no admite los caracteres de control.
  static String _x(String s) => const HtmlEscape().convert(
      s.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFE\uFFFF]'), ''));

  static String _caja(int id, String nombre, String ph, List<String> parrafos,
          {required int x,
          required int y,
          required int ancho,
          required int alto,
          required int cuerpo,
          bool negrita = false,
          bool vinetas = false,
          String ancla = 't'}) =>
      '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="$nombre"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr>'
      '<p:nvPr><p:ph $ph/></p:nvPr></p:nvSpPr><p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$ancho" cy="$alto"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr>'
      '<p:txBody><a:bodyPr wrap="square" anchor="$ancla"><a:normAutofit/></a:bodyPr><a:lstStyle/>'
      '${(parrafos.isEmpty ? [
          ''
        ] : parrafos).map((t) => '<a:p><a:pPr${vinetas ? ' marL="342900" indent="-342900"' : ''}>'
          '${vinetas ? '<a:spcBef><a:spcPts val="1000"/></a:spcBef><a:buFont typeface="Arial"/><a:buChar char="•"/>' : '<a:buNone/>'}</a:pPr>'
          '<a:r><a:rPr lang="es" sz="$cuerpo"${negrita ? ' b="1"' : ''}><a:solidFill><a:schemeClr val="tx1"/></a:solidFill></a:rPr>'
          '<a:t>${_x(t)}</a:t></a:r></a:p>').join()}</p:txBody></p:sp>';

  static String _relaciones(List<(String, String)> r) =>
      '$_cab<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '${r.indexed.map((e) => '<Relationship Id="rId${e.$1 + 1}" Type="$_rel/${e.$2.$1}" Target="${e.$2.$2}"/>').join()}</Relationships>';

  static String _tema() {
    String color(String n, String v) => '<a:$n><a:srgbClr val="$v"/></a:$n>';
    const relleno = '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>';
    const letra =
        '<a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/>';
    return '$_cab<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="LILI"><a:themeElements>'
        '<a:clrScheme name="LILI">${color('dk1', '111111')}${color('lt1', 'FFFFFF')}${color('dk2', '333333')}${color('lt2', 'EEEEEE')}'
        '${[
      for (final (i, c) in [
        '333333',
        '666666',
        '888888',
        'AAAAAA',
        'CCCCCC',
        '555555'
      ].indexed)
        color('accent${i + 1}', c)
    ].join()}'
        '${color('hlink', '333333')}${color('folHlink', '666666')}</a:clrScheme>'
        '<a:fontScheme name="LILI"><a:majorFont>$letra</a:majorFont><a:minorFont>$letra</a:minorFont></a:fontScheme>'
        '<a:fmtScheme name="LILI"><a:fillStyleLst>${relleno * 3}</a:fillStyleLst>'
        '<a:lnStyleLst>${'<a:ln w="9525">$relleno</a:ln>' * 3}</a:lnStyleLst>'
        '<a:effectStyleLst>${'<a:effectStyle><a:effectLst/></a:effectStyle>' * 3}</a:effectStyleLst>'
        '<a:bgFillStyleLst>${relleno * 3}</a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>';
  }

  Uint8List pptx() {
    const fondo =
        '<p:bg><p:bgPr><a:solidFill><a:schemeClr val="bg1"/></a:solidFill><a:effectLst/></p:bgPr></p:bg>';
    final todas = [Lamina(titulo, const []), ...laminas];
    final f = <String, String>{};
    f['_rels/.rels'] =
        _relaciones([('officeDocument', 'ppt/presentation.xml')]);
    f['ppt/theme/theme1.xml'] = _tema();
    f['ppt/theme/theme2.xml'] = _tema();
    f['ppt/slideMasters/slideMaster1.xml'] =
        '$_cab<p:sldMaster $_ns><p:cSld>$fondo<p:spTree>$_grupo</p:spTree></p:cSld>'
        '<p:clrMap $_mapa/><p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst></p:sldMaster>';
    f['ppt/slideMasters/_rels/slideMaster1.xml.rels'] = _relaciones([
      ('slideLayout', '../slideLayouts/slideLayout1.xml'),
      ('theme', '../theme/theme1.xml')
    ]);
    f['ppt/slideLayouts/slideLayout1.xml'] =
        '$_cab<p:sldLayout $_ns><p:cSld name="LILI"><p:spTree>$_grupo</p:spTree></p:cSld>'
        '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>';
    f['ppt/slideLayouts/_rels/slideLayout1.xml.rels'] =
        _relaciones([('slideMaster', '../slideMasters/slideMaster1.xml')]);
    f['ppt/notesMasters/notesMaster1.xml'] =
        '$_cab<p:notesMaster $_ns><p:cSld>$fondo<p:spTree>$_grupo</p:spTree></p:cSld><p:clrMap $_mapa/></p:notesMaster>';
    f['ppt/notesMasters/_rels/notesMaster1.xml.rels'] =
        _relaciones([('theme', '../theme/theme2.xml')]);
    for (final (i, l) in todas.indexed) {
      final n = i + 1;
      final cuerpo = i == 0
          ? _caja(2, 'Título', 'type="ctrTitle"', [l.titulo],
              x: 838200,
              y: 2000000,
              ancho: 10515600,
              alto: 2600000,
              cuerpo: 5400,
              negrita: true,
              ancla: 'ctr')
          : _caja(2, 'Título', 'type="title"', [l.titulo],
                  x: 838200,
                  y: 420000,
                  ancho: 10515600,
                  alto: 1100000,
                  cuerpo: 3600,
                  negrita: true,
                  ancla: 'ctr') +
              _caja(3, 'Ideas', 'idx="1"', l.puntos,
                  x: 838200,
                  y: 1750000,
                  ancho: 10515600,
                  alto: 4500000,
                  cuerpo: 2400,
                  vinetas: true);
      f['ppt/slides/slide$n.xml'] =
          '$_cab<p:sld $_ns><p:cSld><p:spTree>$_grupo$cuerpo</p:spTree></p:cSld>'
          '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>';
      f['ppt/slides/_rels/slide$n.xml.rels'] = _relaciones([
        ('slideLayout', '../slideLayouts/slideLayout1.xml'),
        if (l.notas.isNotEmpty)
          ('notesSlide', '../notesSlides/notesSlide$n.xml'),
      ]);
      if (l.notas.isEmpty) continue;
      f['ppt/notesSlides/notesSlide$n.xml'] =
          '$_cab<p:notes $_ns><p:cSld><p:spTree>$_grupo'
          '${_caja(2, 'Notas', 'type="body" idx="1"', [
                l.notas
              ], x: 685800, y: 4400550, ancho: 5486400, alto: 3600450, cuerpo: 1200)}'
          '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:notes>';
      f['ppt/notesSlides/_rels/notesSlide$n.xml.rels'] = _relaciones([
        ('notesMaster', '../notesMasters/notesMaster1.xml'),
        ('slide', '../slides/slide$n.xml')
      ]);
    }
    f['ppt/_rels/presentation.xml.rels'] = _relaciones([
      ('slideMaster', 'slideMasters/slideMaster1.xml'),
      ('notesMaster', 'notesMasters/notesMaster1.xml'),
      for (var i = 1; i <= todas.length; i++) ('slide', 'slides/slide$i.xml'),
    ]);
    f['ppt/presentation.xml'] =
        '$_cab<p:presentation $_ns><p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
        '<p:notesMasterIdLst><p:notesMasterId r:id="rId2"/></p:notesMasterIdLst>'
        '<p:sldIdLst>${[
      for (var i = 0; i < todas.length; i++)
        '<p:sldId id="${256 + i}" r:id="rId${i + 3}"/>'
    ].join()}</p:sldIdLst>'
        '<p:sldSz cx="12192000" cy="6858000"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>';
    String tipoDe(String r) => r == 'ppt/presentation.xml'
        ? '$_tipo.presentation.main+xml'
        : r.contains('/theme/')
            ? 'application/vnd.openxmlformats-officedocument.theme+xml'
            : '$_tipo.${r.split('/').last.replaceAll(RegExp(r'\d*\.xml$'), '')}+xml';
    f['[Content_Types].xml'] =
        '$_cab<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '${f.keys.where((r) => r.endsWith('.xml')).map((r) => '<Override PartName="/$r" ContentType="${tipoDe(r)}"/>').join()}</Types>';
    final zip = Archive();
    for (final r in [
      '[Content_Types].xml',
      ...f.keys.where((r) => r != '[Content_Types].xml')
    ]) {
      final b = utf8.encode(f[r]!);
      zip.addFile(ArchiveFile(r, b.length, b));
    }
    return Uint8List.fromList(ZipEncoder().encode(zip));
  }
}
