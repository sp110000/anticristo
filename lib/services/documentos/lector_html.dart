// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// HTML y XHTML (páginas guardadas, capítulos de EPUB, correos). Dart puro: no
// ejecuta scripts ni pide nada a la red.

import 'dart:typed_data';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as parser;

import 'bloque.dart';
import 'limpieza.dart';

const _fuera = {
  'script', 'style', 'noscript', 'template', 'svg', 'head', 'nav', 'iframe', //
  'object', 'button', 'select', 'form', 'canvas', 'video', 'audio'
};
const _bloque = {
  'address', 'article', 'aside', 'blockquote', 'body', 'dd', 'details', //
  'div', 'dl', 'dt', 'fieldset', 'figcaption', 'figure', 'footer', 'header',
  'hr', 'html', 'li', 'main', 'ol', 'p', 'pre', 'section', 'summary', 'table',
  'ul', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'center'
};

/// [imagen] da los bytes de una imagen por su `src` (en un EPUB, del ZIP).
Extraccion leerHtml(String html, {Uint8List? Function(String src)? imagen}) {
  final doc = parser.parse(html);
  final out = <Bloque>[];
  final ims = <ImagenDocumento>[];
  final buf = StringBuffer();

  void soltar([TipoBloque tipo = TipoBloque.parrafo]) {
    final t = limpiarTexto(buf.toString());
    buf.clear();
    if (t.isNotEmpty) out.add(Bloque(tipo, t));
  }

  void ve(Node n, TipoBloque tipo) {
    if (n is Text) {
      buf.write(n.data.replaceAll(RegExp(r'[ \t\r\n\f]+'), ' '));
      return;
    }
    if (n is! Element) return;
    final e = n.localName ?? '';
    if (_fuera.contains(e) || n.attributes.containsKey('hidden')) return;
    if (e == 'br') {
      buf.write('\n');
      return;
    }
    if (e == 'img') {
      final b = imagen?.call(n.attributes['src'] ?? '');
      if (b != null && b.length >= 4096) {
        soltar(tipo);
        ims.add(ImagenDocumento(b, antesDe: out.length));
      }
      final alt = n.attributes['alt']?.trim() ?? '';
      if (alt.length > 3) buf.write(' [imagen: $alt] ');
      return;
    }
    final h = RegExp(r'^h([1-6])$').firstMatch(e);
    if (h != null) {
      soltar(tipo);
      final t = limpiarLinea(n.text);
      if (t.isNotEmpty) out.add(Bloque.titulo(t, nivel: int.parse(h[1]!)));
      return;
    }
    if (e == 'pre') {
      soltar(tipo);
      final t = n.text.trimRight();
      if (t.trim().isNotEmpty) out.add(Bloque(TipoBloque.codigo, t));
      return;
    }
    if (e == 'table') {
      soltar(tipo);
      // Tablas con otras dentro: es maquetación, se lee como texto.
      if (n.querySelector('table') == null) {
        final filas = [
          for (final r in n.querySelectorAll('tr'))
            [
              for (final c in r.children)
                if (c.localName == 'td' || c.localName == 'th')
                  limpiarLinea(_textoCelda(c))
            ]
        ].where((f) => f.any((c) => c.isNotEmpty)).toList();
        if (filas.any((f) => f.length > 1)) {
          final cap = n.querySelector('caption');
          if (cap != null) out.add(Bloque.parrafo(limpiarLinea(cap.text)));
          out.add(Bloque.tabla(filas));
          return;
        }
      }
    }
    if (_bloque.contains(e) || e == 'tr') {
      soltar(tipo);
      final t = e == 'li' ? TipoBloque.lista : tipo;
      for (final c in n.nodes) {
        ve(c, t);
      }
      soltar(t);
      return;
    }
    if (e == 'td' || e == 'th') buf.write(' ');
    for (final c in n.nodes) {
      ve(c, tipo);
    }
  }

  final titulo = limpiarLinea(doc.head?.querySelector('title')?.text ?? '');
  if (doc.body != null) ve(doc.body!, TipoBloque.parrafo);
  soltar();
  // El título de la pestaña solo si la página no trae uno propio.
  if (titulo.length > 1 && !out.any((b) => b.tipo == TipoBloque.titulo)) {
    out.insert(0, Bloque.titulo(titulo));
    return Extraccion(out, imagenes: [
      for (final i in ims) ImagenDocumento(i.bytes, antesDe: i.antesDe + 1)
    ]);
  }
  return Extraccion(out, imagenes: ims);
}

String _textoCelda(Element c) {
  final b = StringBuffer();
  void ve(Node n) {
    if (n is Text) b.write(n.data);
    if (n is Element) {
      if (_fuera.contains(n.localName)) return;
      if (n.localName == 'br' || _bloque.contains(n.localName)) b.write(' ');
      n.nodes.forEach(ve);
    }
  }

  c.nodes.forEach(ve);
  return b.toString();
}
