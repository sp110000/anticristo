// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// DOCX, XLSX, PPTX, OpenDocument (.odt, .ods,
// .odp) y EPUB. Todos son un ZIP con XML dentro. Dart puro.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'bloque.dart';
import 'lector_html.dart';
import 'limpieza.dart';

/// Error que se le puede enseñar tal cual a la persona.
class DocumentoIlegible implements Exception {
  final String mensaje;
  DocumentoIlegible(this.mensaje);
  @override
  String toString() => mensaje;
}

/// ZIP con tope de tamaño: un archivo de 1 MB puede declarar 100 GB.
class ZipDocumento {
  final int _topeTotal, _topeXml;
  final Map<String, ArchiveFile> _f = {};

  /// Topes en MB: todo junto y cada pieza.
  ZipDocumento(Uint8List bytes, {int total = 300, int pieza = 120})
      : _topeTotal = total * 1024 * 1024,
        _topeXml = pieza * 1024 * 1024 {
    final Archive a;
    try {
      a = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw DocumentoIlegible('El archivo está dañado o tiene contraseña.');
    }
    var total = 0;
    for (final f in a.files) {
      if (!f.isFile) continue;
      total += f.size;
      _f[f.name.replaceAll('\\', '/')] = f;
    }
    if (total > _topeTotal || _f.length > 20000) {
      throw DocumentoIlegible('El documento es demasiado grande.');
    }
    if (_f.isEmpty) {
      throw DocumentoIlegible('El archivo está dañado o tiene contraseña.');
    }
  }

  Iterable<String> get nombres => _f.keys;
  bool tiene(String n) => _f.containsKey(n);

  Uint8List? bytes(String n) {
    final f = _f[n];
    if (f == null || f.size > _topeXml) return null;
    return f.readBytes();
  }

  String? texto(String n) {
    final b = bytes(n);
    return b == null ? null : utf8.decode(b, allowMalformed: true);
  }

  XmlDocument? xml(String n) {
    final t = texto(n);
    if (t == null) return null;
    try {
      return XmlDocument.parse(t.startsWith('\uFEFF') ? t.substring(1) : t);
    } on XmlException {
      return null;
    }
  }

  /// Relaciones de una pieza OOXML: id → ruta dentro del ZIP.
  Map<String, String> relaciones(String pieza) {
    final i = pieza.lastIndexOf('/');
    final dir = i < 0 ? '' : pieza.substring(0, i);
    final x = xml('$dir/_rels/${pieza.substring(i + 1)}.rels');
    if (x == null) return {};
    return {
      for (final r in x.rootElement.childElements)
        if (r.getAttribute('TargetMode') != 'External')
          r.getAttribute('Id') ?? '':
              resolver(dir, r.getAttribute('Target') ?? '')
    };
  }

  static String resolver(String dir, String ruta) {
    if (ruta.startsWith('/')) return ruta.substring(1);
    final partes = dir.isEmpty ? <String>[] : dir.split('/');
    for (final p in ruta.split('/')) {
      if (p == '..') {
        if (partes.isNotEmpty) partes.removeLast();
      } else if (p != '.' && p.isNotEmpty) {
        partes.add(p);
      }
    }
    return partes.join('/');
  }
}

/// Un XML de estos formatos por el nombre de sus elementos, sin prefijos.
extension XmlOffice on XmlElement {
  String get n => name.local;
  XmlElement? hijo(String local) =>
      childElements.where((e) => e.name.local == local).firstOrNull;
  Iterable<XmlElement> hijos(String local) =>
      childElements.where((e) => e.name.local == local);
  Iterable<XmlElement> dentro(String local) =>
      descendantElements.where((e) => e.name.local == local);

  /// Atributo por su nombre sin prefijo (`w:val` → `val`).
  String? at(String local) =>
      attributes.where((a) => a.name.local == local).firstOrNull?.value;
}

const _imagenes = {'png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'};
bool _esImagen(String ruta) =>
    _imagenes.contains(ruta.split('.').last.toLowerCase());

/// Imágenes menores que esto son iconos o adornos.
const minBytesImagen = 4 * 1024;

// ── DOCX ────────────────────────────────────────────────────────────────────

Extraccion leerDocx(Uint8List bytes) {
  final z = ZipDocumento(bytes);
  final cuerpo = z.xml('word/document.xml')?.rootElement.hijo('body');
  if (cuerpo == null) throw DocumentoIlegible('No es un documento de texto (.docx).');
  final rel = z.relaciones('word/document.xml');

  // Estilo → nivel de título (por outlineLvl o por su nombre).
  final nivel = <String, int>{};
  for (final s in z.xml('word/styles.xml')?.rootElement.hijos('style') ??
      const <XmlElement>[]) {
    final id = s.at('styleId') ?? '';
    final nombre = s.hijo('name')?.at('val')?.toLowerCase() ?? '';
    final o = s.dentro('outlineLvl').firstOrNull?.at('val');
    final m = RegExp(r'^heading (\d)').firstMatch(nombre);
    if (nombre == 'title') {
      nivel[id] = 1;
    } else if (m != null) {
      nivel[id] = int.parse(m[1]!);
    } else if (o != null && (int.tryParse(o) ?? 9) < 6) {
      nivel[id] = int.parse(o) + 1;
    }
  }

  final out = <Bloque>[];
  final ims = <ImagenDocumento>[];

  String texto(XmlElement p) {
    final b = StringBuffer();
    void ve(XmlElement e) {
      switch (e.n) {
        case 't':
          b.write(e.innerText);
        case 'tab':
          b.write('\t');
        case 'br' || 'cr':
          b.write('\n');
        case 'noBreakHyphen':
          b.write('-');
        // Lo borrado con control de cambios, los códigos de campo y la copia
        // de compatibilidad de los cuadros de texto no son contenido.
        case 'del' || 'instrText' || 'Fallback' || 'pPr' || 'rPr':
          break;
        case 'blip':
          final ruta = rel[e.at('embed') ?? ''];
          final img = ruta == null || !_esImagen(ruta) ? null : z.bytes(ruta);
          if (img != null && img.length >= minBytesImagen) {
            ims.add(ImagenDocumento(img, antesDe: out.length));
          }
        case 'footnoteReference':
          b.write('[nota ${e.at('id')}]');
        case 'p' when e != p:
          if (b.isNotEmpty) b.write('\n');
          e.childElements.forEach(ve);
        default:
          e.childElements.forEach(ve);
      }
    }

    p.childElements.forEach(ve);
    return limpiarTexto(b.toString());
  }

  void bloques(XmlElement de) {
    for (final e in de.childElements) {
      switch (e.n) {
        case 'p':
          final t = texto(e);
          if (t.isEmpty) continue;
          final pr = e.hijo('pPr');
          final nv = nivel[pr?.hijo('pStyle')?.at('val') ?? ''];
          if (nv != null) {
            out.add(Bloque.titulo(limpiarLinea(t), nivel: nv));
          } else if (pr?.hijo('numPr') != null ||
              (pr?.hijo('pStyle')?.at('val') ?? '').startsWith('List')) {
            out.add(Bloque(TipoBloque.lista, t));
          } else {
            out.add(Bloque.parrafo(t));
          }
        case 'tbl':
          final filas = [
            for (final r in e.dentro('tr'))
              if (r.ancestorElements.firstWhere((a) => a.n == 'tbl') == e)
                [
                  for (final c in r.dentro('tc').where((c) =>
                      c.ancestorElements.firstWhere((a) => a.n == 'tr') == r))
                    [for (final p in c.dentro('p')) texto(p)]
                        .where((s) => s.isNotEmpty)
                        .join(' ')
                ]
          ];
          _tablaOParrafo(filas, out);
        case 'sdt' || 'sdtContent' || 'ins' || 'customXml' || 'smartTag':
          bloques(e);
      }
    }
  }

  bloques(cuerpo);
  for (final f in const ['footnotes', 'endnotes', 'comments']) {
    final raiz = z.xml('word/$f.xml')?.rootElement;
    for (final nota in raiz?.childElements ?? const <XmlElement>[]) {
      if (nota.at('type') != null) continue; // separadores
      final t = [for (final p in nota.dentro('p')) texto(p)].join(' ').trim();
      if (t.isEmpty) continue;
      out.add(Bloque.parrafo(
          f == 'comments' ? 'Comentario: $t' : '[nota ${nota.at('id')}] $t'));
    }
  }
  return Extraccion(out, imagenes: ims);
}

/// Una tabla de una sola celda o columna es un recuadro: va como texto.
void _tablaOParrafo(List<List<String>> filas, List<Bloque> out,
    {String? lugar}) {
  final f = filas.where((r) => r.any((c) => c.trim().isNotEmpty)).toList();
  if (f.isEmpty) return;
  if (f.every((r) => r.length < 2)) {
    for (final r in f) {
      out.add(Bloque.parrafo(r.join(' '), lugar: lugar));
    }
  } else {
    out.add(Bloque.tabla(f, lugar: lugar));
  }
}

// ── PPTX ──────────────────────────────────────────────────────────────

Extraccion leerPptx(Uint8List bytes) {
  final z = ZipDocumento(bytes);
  final pres = z.xml('ppt/presentation.xml');
  if (pres == null) throw DocumentoIlegible('No es una presentación.');
  final rel = z.relaciones('ppt/presentation.xml');
  final out = <Bloque>[];
  final ims = <ImagenDocumento>[];
  var i = 0;

  String parrafos(XmlElement e) => limpiarTexto([
        for (final p in e.dentro('p'))
          [
            for (final t in p.descendantElements)
              if (t.n == 't') t.innerText else if (t.n == 'br') '\n'
          ].join()
      ].join('\n'));

  for (final s in pres.rootElement.dentro('sldId')) {
    // Tiene dos atributos «id»: el de la relación va con prefijo.
    final ruta = rel[s.attributes
            .where((a) => a.name.local == 'id' && a.name.prefix != null)
            .firstOrNull
            ?.value ??
        ''];
    final x = ruta == null ? null : z.xml(ruta)?.rootElement;
    if (x == null) continue;
    i++;
    final lugar = 'diapositiva $i';
    final r = z.relaciones(ruta!);
    void forma(XmlElement e) {
      switch (e.n) {
        case 'sp':
          final tipo = e.dentro('ph').firstOrNull?.at('type') ?? '';
          if (const {'sldNum', 'dt', 'ftr'}.contains(tipo)) return;
          final t = parrafos(e);
          if (t.isEmpty) return;
          out.add(tipo == 'title' || tipo == 'ctrTitle'
              ? Bloque.titulo(limpiarLinea(t), lugar: lugar)
              : Bloque.parrafo(t, lugar: lugar));
        case 'graphicFrame':
          for (final t in e.dentro('tbl')) {
            _tablaOParrafo([
              for (final f in t.hijos('tr'))
                [for (final c in f.hijos('tc')) limpiarLinea(parrafos(c))]
            ], out, lugar: lugar);
          }
        case 'pic':
          final p = r[e.dentro('blip').firstOrNull?.at('embed') ?? ''];
          final b = p == null || !_esImagen(p) ? null : z.bytes(p);
          if (b != null && b.length >= minBytesImagen) {
            ims.add(ImagenDocumento(b, antesDe: out.length, lugar: lugar));
          }
        case 'grpSp' || 'spTree':
          e.childElements.forEach(forma);
      }
    }

    x.dentro('spTree').firstOrNull?.childElements.forEach(forma);
    for (final n in r.values.where((v) => v.contains('notesSlide'))) {
      for (final sp
          in z.xml(n)?.rootElement.dentro('sp') ?? const <XmlElement>[]) {
        if (sp.dentro('ph').firstOrNull?.at('type') != 'body') continue;
        final t = parrafos(sp);
        if (t.isNotEmpty) {
          out.add(Bloque.parrafo('Notas del orador: $t', lugar: lugar));
        }
      }
    }
  }
  return Extraccion(out, imagenes: ims);
}

// ── XLSX ───────────────────────────────────────────────────────────────────

/// Filas por documento: por encima, el índice tardaría horas en un móvil.
const maxFilas = 50000;

Extraccion leerXlsx(Uint8List bytes) {
  final z = ZipDocumento(bytes);
  final libro = z.xml('xl/workbook.xml')?.rootElement;
  if (libro == null) throw DocumentoIlegible('No es una hoja de cálculo.');
  final rel = z.relaciones('xl/workbook.xml');
  final cadenas = [
    for (final s in z.xml('xl/sharedStrings.xml')?.rootElement.hijos('si') ??
        const <XmlElement>[])
      [
        for (final t in s.dentro('t'))
          if (!t.ancestorElements.any((a) => a.n == 'rPh')) t.innerText
      ].join()
  ];
  final est = z.xml('xl/styles.xml')?.rootElement;
  final propios = {
    for (final f in est?.dentro('numFmt') ?? const <XmlElement>[])
      int.tryParse(f.at('numFmtId') ?? '') ?? -1: f.at('formatCode') ?? ''
  };
  final formatos = [
    for (final x in est?.hijo('cellXfs')?.hijos('xf') ?? const <XmlElement>[])
      int.tryParse(x.at('numFmtId') ?? '') ?? 0
  ];
  final desde1904 = libro
      .dentro('workbookPr')
      .any((e) => e.at('date1904') == '1' || e.at('date1904') == 'true');

  String valor(XmlElement c) {
    final tipo = c.at('t') ?? 'n';
    final v = c.hijo('v')?.innerText ?? '';
    switch (tipo) {
      case 's':
        final i = int.tryParse(v) ?? -1;
        return i >= 0 && i < cadenas.length ? cadenas[i] : '';
      case 'inlineStr':
        return [for (final t in c.dentro('t')) t.innerText].join();
      case 'b':
        return v == '1' ? 'VERDADERO' : 'FALSO';
      case 'str' || 'e':
        return v;
      case 'd':
        return v;
    }
    final n = double.tryParse(v);
    if (n == null) return v;
    final s = int.tryParse(c.at('s') ?? '') ?? 0;
    final id = s < formatos.length ? formatos[s] : 0;
    return formatoNumero(n, id, propios[id] ?? '', desde1904: desde1904);
  }

  final out = <Bloque>[];
  final avisos = <String>[];
  var total = 0;
  for (final h in libro.dentro('sheet')) {
    final ruta = rel[h.attributes
            .where((a) => a.name.local == 'id' && a.name.prefix != null)
            .firstOrNull
            ?.value ??
        ''];
    final x = ruta == null ? null : z.xml(ruta)?.rootElement;
    if (x == null) continue;
    final nombre = h.at('name') ?? 'Hoja';
    final filas = <List<String>>[];
    for (final r in x.dentro('row')) {
      if (total >= maxFilas) break;
      final fila = <String>[];
      for (final c in r.hijos('c')) {
        final col = _columna(c.at('r') ?? '');
        if (col >= 0 && col < 500) {
          while (fila.length < col) {
            fila.add('');
          }
        }
        fila.add(limpiarLinea(valor(c)));
      }
      if (fila.any((c) => c.isNotEmpty)) {
        filas.add(fila);
        total++;
      }
    }
    if (filas.isEmpty) continue;
    final lugar = 'hoja «$nombre»';
    out.add(Bloque.titulo(nombre, lugar: lugar));
    _tablaOParrafo(filas, out, lugar: lugar);
  }
  if (total >= maxFilas) {
    avisos.add('Solo se han leído las primeras $maxFilas filas.');
  }
  return Extraccion(out, avisos: avisos);
}

/// «BC12» → 54 (desde 0). -1 si no hay letras.
int _columna(String ref) {
  var n = 0;
  for (final u in ref.codeUnits) {
    if (u < 65 || u > 90) break;
    n = n * 26 + u - 64;
  }
  return n - 1;
}

/// Un número como se ve: fecha, hora o porcentaje según su formato.
String formatoNumero(double n, int id, String codigo,
    {bool desde1904 = false}) {
  final c = codigo
      .replaceAll(RegExp(r'"[^"]*"|\\.|\[[^\]]*\]'), '')
      .toLowerCase()
      .split(';')
      .first;
  final fecha = (id >= 14 && id <= 17) ||
      id == 22 ||
      (id >= 27 && id <= 36) ||
      (id >= 50 && id <= 58) ||
      c.contains(RegExp('[dy]')) ||
      (c.contains('m') && !c.contains(RegExp('[0#]')) && !c.contains('h'));
  final hora = (id >= 18 && id <= 22) ||
      (id >= 45 && id <= 47) ||
      c.contains('h') ||
      c.contains('ss');
  String dos(int v) => v.toString().padLeft(2, '0');
  if ((fecha || hora) && n >= 0 && n < 2958466) {
    final d = (desde1904 ? DateTime.utc(1904) : DateTime.utc(1899, 12, 30))
        .add(Duration(seconds: (n * 86400).round()));
    final h = '${dos(d.hour)}:${dos(d.minute)}';
    if (!fecha || (n < 1 && hora)) return h;
    final f = '${dos(d.day)}/${dos(d.month)}/${d.year}';
    return hora && n != n.floorToDouble() ? '$f $h' : f;
  }
  if (id == 9 || id == 10 || c.contains('%')) {
    return '${_num(n * 100)} %';
  }
  return _num(n);
}

String _num(double n) {
  if (n == n.roundToDouble() && n.abs() < 1e15) return n.toInt().toString();
  // 0.1+0.2 → 0.3, como lo enseña la hoja.
  final s = double.parse(n.toStringAsPrecision(12)).toString();
  return s;
}

// ── OpenDocument ────────────────────────────────────────────────────────────

Extraccion leerOdf(Uint8List bytes) {
  final z = ZipDocumento(bytes);
  final raiz = z.xml('content.xml')?.rootElement;
  final cuerpo = raiz?.hijo('body');
  if (cuerpo == null) {
    throw DocumentoIlegible('El documento está dañado o tiene contraseña.');
  }
  final out = <Bloque>[];
  final ims = <ImagenDocumento>[];
  final avisos = <String>[];
  var diapositiva = 0, total = 0;
  String? lugar;

  String texto(XmlElement e) {
    final b = StringBuffer();
    void ve(XmlNode n) {
      if (n is XmlText || n is XmlCDATA) {
        b.write((n.value ?? '').replaceAll(RegExp(r'\s+'), ' '));
      } else if (n is XmlElement) {
        switch (n.n) {
          case 's':
            b.write(' ' * (int.tryParse(n.at('c') ?? '') ?? 1).clamp(1, 100));
          case 'tab':
            b.write('\t');
          case 'line-break':
            b.write('\n');
          case 'annotation' || 'tracked-changes' || 'frame':
            if (n.n == 'frame') _imagenOdf(z, n, ims, out.length, lugar);
          case 'note':
            b.write(' [nota: ');
            n.hijo('note-body')?.children.forEach(ve);
            b.write(']');
          default:
            n.children.forEach(ve);
        }
      }
    }

    e.children.forEach(ve);
    return limpiarTexto(b.toString());
  }

  void bloques(XmlElement de, {bool enLista = false}) {
    for (final e in de.childElements) {
      switch (e.n) {
        case 'h':
          final t = limpiarLinea(texto(e));
          if (t.isNotEmpty) {
            out.add(Bloque.titulo(t,
                nivel: int.tryParse(e.at('outline-level') ?? '') ?? 1,
                lugar: lugar));
          }
        case 'p':
          final t = texto(e);
          if (t.isNotEmpty) {
            out.add(Bloque(enLista ? TipoBloque.lista : TipoBloque.parrafo, t,
                lugar: lugar));
          }
        case 'list' || 'list-item' || 'list-header':
          bloques(e, enLista: true);
        case 'table':
          final hoja = e.parentElement?.n == 'spreadsheet';
          if (hoja) {
            final n = e.at('name') ?? 'Hoja';
            lugar = 'hoja «$n»';
            final antes = out.length;
            out.add(Bloque.titulo(n, lugar: lugar));
            total += _tablaOdf(e, texto, out, lugar, maxFilas - total);
            if (out.length == antes + 1) out.removeLast();
          } else {
            _tablaOdf(e, texto, out, lugar, maxFilas);
          }
        case 'page':
          lugar = 'diapositiva ${++diapositiva}';
          bloques(e);
        case 'notes':
          final t = [for (final p in e.dentro('p')) texto(p)].join('\n').trim();
          if (t.isNotEmpty) {
            out.add(Bloque.parrafo('Notas del orador: $t', lugar: lugar));
          }
        case 'image':
          break;
        case 'frame':
          _imagenOdf(z, e, ims, out.length, lugar);
          final titulo = e.at('class') == 'title';
          for (final c in e.childElements) {
            if (titulo && c.n == 'text-box') {
              final t = limpiarLinea(texto(c));
              if (t.isNotEmpty) out.add(Bloque.titulo(t, lugar: lugar));
            } else if (c.n == 'table') {
              _tablaOdf(c, texto, out, lugar, maxFilas);
            } else {
              bloques(c);
            }
          }
        case 'tracked-changes' || 'forms' || 'sequence-decls':
          break;
        default:
          bloques(e, enLista: enLista);
      }
    }
  }

  bloques(cuerpo);
  if (total >= maxFilas) {
    avisos.add('Solo se han leído las primeras $maxFilas filas.');
  }
  return Extraccion(out, imagenes: ims, avisos: avisos);
}

void _imagenOdf(ZipDocumento z, XmlElement marco, List<ImagenDocumento> ims,
    int antesDe, String? lugar) {
  for (final i in marco.hijos('image')) {
    final ruta = i.at('href') ?? '';
    final b = _esImagen(ruta) ? z.bytes(ruta) : null;
    if (b != null && b.length >= minBytesImagen) {
      ims.add(ImagenDocumento(b, antesDe: antesDe, lugar: lugar));
      return;
    }
  }
}

int _tablaOdf(XmlElement t, String Function(XmlElement) texto, List<Bloque> out,
    String? lugar, int tope) {
  final filas = <List<String>>[];
  for (final r in t.dentro('table-row')) {
    if (filas.length >= tope) break;
    final fila = <String>[];
    for (final c in r.childElements) {
      if (c.n != 'table-cell' && c.n != 'covered-table-cell') continue;
      final v = limpiarLinea([
        for (final p in c.childElements)
          if (p.n != 'annotation') texto(p)
      ].join(' '));
      final n = int.tryParse(c.at('number-columns-repeated') ?? '') ?? 1;
      // Las hojas declaran miles de celdas vacías hasta el borde.
      for (var k = 0; k < (v.isEmpty && n > 50 ? 0 : n.clamp(1, 500)); k++) {
        fila.add(v);
      }
    }
    while (fila.isNotEmpty && fila.last.isEmpty) {
      fila.removeLast();
    }
    if (fila.isEmpty) continue;
    final n = int.tryParse(r.at('number-rows-repeated') ?? '') ?? 1;
    for (var k = 0; k < n.clamp(1, 100) && filas.length < tope; k++) {
      filas.add(fila);
    }
  }
  _tablaOParrafo(filas, out, lugar: lugar);
  return filas.length;
}

// ── EPUB ────────────────────────────────────────────────────────────────────

Extraccion leerEpub(Uint8List bytes) {
  final z = ZipDocumento(bytes);
  if (z.tiene('META-INF/rights.xml')) {
    throw DocumentoIlegible('El libro tiene protección anticopia (DRM).');
  }
  final opf = z
      .xml('META-INF/container.xml')
      ?.rootElement
      .dentro('rootfile')
      .firstOrNull
      ?.at('full-path');
  final x = opf == null ? null : z.xml(opf)?.rootElement;
  if (x == null) throw DocumentoIlegible('No es un libro EPUB válido.');
  final dir = opf!.contains('/') ? opf.substring(0, opf.lastIndexOf('/')) : '';
  final items = {
    for (final i in x.dentro('item')) i.at('id') ?? '': i.at('href') ?? ''
  };
  final out = <Bloque>[];
  final ims = <ImagenDocumento>[];
  var cap = 0;
  for (final r in x.dentro('itemref')) {
    final href = Uri.decodeFull(items[r.at('idref')] ?? '').split('#').first;
    final ruta = ZipDocumento.resolver(dir, href);
    final b = z.bytes(ruta);
    if (b == null) continue;
    cap++;
    final base =
        ruta.contains('/') ? ruta.substring(0, ruta.lastIndexOf('/')) : '';
    final e = leerHtml(utf8.decode(b, allowMalformed: true),
        imagen: (src) => _esImagen(src)
            ? z.bytes(ZipDocumento.resolver(base, Uri.decodeFull(src)))
            : null);
    final lugar = 'sección $cap';
    final n = out.length;
    out.addAll(e.bloques.map((k) => k.en(lugar: lugar)));
    ims.addAll(e.imagenes.map(
        (k) => ImagenDocumento(k.bytes, antesDe: n + k.antesDe, lugar: lugar)));
  }
  return Extraccion(out, imagenes: ims);
}
