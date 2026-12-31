// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/lienzo_pdf.dart
//
// El [Lienzo] de un PDF: las mismas órdenes que en la pantalla, con las letras dentro.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'estilo.dart';
import 'letras.dart';
import 'lienzo.dart';
import 'obra.dart';

/// Medidas en puntos.
typedef PaginaPdf = ({double ancho, double alto, void Function(Lienzo) pinta});

/// [imagenes]: las que aparecen en las páginas. Un PDF solo admite JPEG y PNG.
Future<Uint8List> hacePdf(List<PaginaPdf> paginas,
        {String titulo = '', Iterable<Uint8List> imagenes = const []}) =>
    hacePdfCon((_) => paginas, titulo: titulo, imagenes: imagenes);

/// [reparte] recibe un lienzo solo para medir: el reparto en páginas depende de la letra.
Future<Uint8List> hacePdfCon(List<PaginaPdf> Function(Lienzo) reparte,
    {String titulo = '', Iterable<Uint8List> imagenes = const []}) async {
  await Letras.preparaBytes();
  final listas = <Uint8List, PdfBitmap>{};
  for (final b in imagenes) {
    if (listas.containsKey(b)) continue;
    final e = Ooxml.extension(b);
    try {
      listas[b] = PdfBitmap(e == 'png' || e == 'jpeg' ? b : await aPng(b));
    } catch (_) {
      // Una imagen que no se puede leer deja su hueco.
    }
  }
  final doc = PdfDocument();
  try {
    doc.documentInformation.title = titulo;
    doc.documentInformation.creator = 'LILI';
    final letras = <(String, double), PdfFont>{};
    final paginas =
        reparte(LienzoPdf._(PdfTemplate(10, 10).graphics!, letras, const {}));
    for (final p in paginas) {
      final s = doc.sections!.add();
      s.pageSettings
        ..margins.all = 0
        ..orientation = p.ancho > p.alto
            ? PdfPageOrientation.landscape
            : PdfPageOrientation.portrait
        ..size = ui.Size(math.min(p.ancho, p.alto), math.max(p.ancho, p.alto));
      p.pinta(LienzoPdf._(s.pages.add().graphics, letras, listas));
    }
    if (paginas.isEmpty) doc.pages.add();
    return Uint8List.fromList(await doc.save());
  } finally {
    doc.dispose();
  }
}

Future<Uint8List> aPng(Uint8List b) async {
  final c = await ui.instantiateImageCodec(b);
  final i = (await c.getNextFrame()).image;
  final d = await i.toByteData(format: ui.ImageByteFormat.png);
  c.dispose();
  i.dispose();
  return d!.buffer.asUint8List();
}

class LienzoPdf extends Lienzo {
  final PdfGraphics _g;
  final Map<(String, double), PdfFont> _letras;
  final Map<Uint8List, PdfBitmap> _imagenes;
  LienzoPdf._(this._g, this._letras, this._imagenes);

  static final _formato = PdfStringFormat(measureTrailingSpaces: true)
    ..noClip = true;
  static PdfColor _c(int c) => PdfColor(c >> 16 & 255, c >> 8 & 255, c & 255);

  PdfFont _letra(Letra l) {
    final cuerpo = (l.cuerpo ?? Lienzo.cuerpoBase) * (l.altura == 0 ? 1 : .66);
    return _letras[(Letras.claveDe(l), cuerpo)] ??=
        PdfTrueTypeFont(Letras.bytes(l), cuerpo);
  }

  void _opaco(double o, void Function() f) {
    if (o >= 1) return f();
    final s = _g.save();
    _g.setTransparency(o);
    f();
    _g.restore(s);
  }

  @override
  void poligono(List<Punto> p,
      {int? relleno,
      int? borde,
      double grueso = 1,
      bool cerrado = true,
      bool aRayas = false,
      double opaco = 1}) {
    if (p.length < 2) return;
    final pluma = borde == null || grueso <= 0
        ? null
        : PdfPen(_c(borde),
            width: grueso,
            dashStyle: aRayas ? PdfDashStyle.custom : PdfDashStyle.solid);
    if (aRayas) pluma?.dashPattern = [4, 3];
    _opaco(opaco, () {
      if (p.length == 2) {
        if (pluma != null) {
          _g.drawLine(
              pluma, ui.Offset(p[0].$1, p[0].$2), ui.Offset(p[1].$1, p[1].$2));
        }
        return;
      }
      final path = PdfPath();
      for (var i = 1; i < p.length; i++) {
        path.addLine(
            ui.Offset(p[i - 1].$1, p[i - 1].$2), ui.Offset(p[i].$1, p[i].$2));
      }
      if (cerrado) path.closeFigure();
      _g.drawPath(path,
          pen: pluma,
          brush: relleno == null ? null : PdfSolidBrush(_c(relleno)));
    });
  }

  /// En bandas: cada una tapa el resto, así que entre ellas no queda raya.
  @override
  void degradado(List<Punto> p, int a, int b, double grados,
      {double opaco = 1}) {
    if (opaco < 1 || p.length < 3) {
      return super.degradado(p, a, b, grados, opaco: opaco);
    }
    final (d, h) = Lienzo.extremos(p, grados);
    final vx = h.$1 - d.$1, vy = h.$2 - d.$2;
    final s = _g.save();
    final path = PdfPath();
    for (var i = 1; i < p.length; i++) {
      path.addLine(
          ui.Offset(p[i - 1].$1, p[i - 1].$2), ui.Offset(p[i].$1, p[i].$2));
    }
    path.closeFigure();
    _g.setClip(path: path);
    poligono(p, relleno: a);
    const n = 96;
    // Perpendicular al degradado y larga de sobra.
    final largo = 4000 / math.max(1, math.sqrt(vx * vx + vy * vy));
    final px = -vy * largo, py = vx * largo;
    for (var i = 1; i < n; i++) {
      final x = d.$1 + vx * i / n, y = d.$2 + vy * i / n;
      poligono([
        (x + px, y + py), (x - px, y - py), //
        (h.$1 + vx - px, h.$2 + vy - py), (h.$1 + vx + px, h.$2 + vy + py)
      ], relleno: mezcla(a, b, i / (n - 1)));
    }
    _g.restore(s);
  }

  @override
  double ancho(String t, Letra l) =>
      t.isEmpty ? 0 : _letra(l).measureString(t, format: _formato).width;

  @override
  void texto(String t, double x, double y, Letra l) {
    if (t.trim().isEmpty && l.resalte == null && !l.subrayado) return;
    final f = _letra(l);
    final cuerpo = l.cuerpo ?? Lienzo.cuerpoBase, linea = Lienzo.altoLinea(l);
    final w = ancho(t, l),
        color = l.color ?? (l.enlace != null ? 0x1565C0 : 0x111111);
    if (l.resalte case final r?) rect(x, y, w, linea, relleno: r);
    if (l.altura != 0) y += l.altura > 0 ? 0 : linea * .38;
    final alto = l.altura == 0 ? linea : linea * .66;
    // Centrada en su línea, como en la pantalla.
    _g.drawString(t, f,
        brush: PdfSolidBrush(_c(color)),
        bounds: ui.Rect.fromLTWH(x, y + (alto - f.height) / 2, 0, 0),
        format: _formato);
    void raya(double yy) => _raya(x, yy, w, color, cuerpo / 16);
    if (l.subrayado || l.enlace != null) raya(y + alto * .88);
    if (l.tachado) raya(y + alto * .56);
  }

  void _raya(double x, double y, double w, int color, double grueso) =>
      linea(x, y, x + w, y, color: color, grueso: grueso);

  @override
  void imagen(Uint8List bytes, double x, double y, double w, double h,
      {double opaco = 1}) {
    final i = _imagenes[bytes];
    if (i == null) return rect(x, y, w, h, relleno: 0xEDEDED);
    _opaco(opaco, () => _g.drawImage(i, ui.Rect.fromLTWH(x, y, w, h)));
  }

  @override
  void girado(double cx, double cy, double grados, void Function() f) {
    final s = _g.save();
    _g
      ..translateTransform(cx, cy)
      ..rotateTransform(grados)
      ..translateTransform(-cx, -cy);
    f();
    _g.restore(s);
  }

  @override
  void recortado(double x, double y, double w, double h, void Function() f) {
    final s = _g.save();
    _g.setClip(bounds: ui.Rect.fromLTWH(x, y, w, h));
    f();
    _g.restore(s);
  }
}
