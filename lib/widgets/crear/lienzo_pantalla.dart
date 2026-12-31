// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/crear/lienzo_pantalla.dart
//
// El [Lienzo] de la pantalla: un `Canvas` de Flutter.

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../services/crear/estilo.dart';
import '../../services/crear/letras.dart';
import '../../services/crear/lienzo.dart';
import '../../services/crear/maqueta.dart';

Color colorDe(int c, [double opaco = 1]) =>
    Color(0xFF000000 | c).withValues(alpha: opaco);

/// La letra de lo que se crea, como la de Flutter. [escala]: puntos → píxeles.
TextStyle estiloDe(Letra l, {double escala = 1, int tinta = 0x111111}) =>
    TextStyle(
        inherit: false,
        textBaseline: TextBaseline.alphabetic,
        fontFamily: Letras.enPantalla(l.familia),
        fontFamilyFallback: const ['Roboto'],
        fontSize: (l.cuerpo ?? Lienzo.cuerpoBase) *
            escala *
            (l.altura == 0 ? 1 : .66),
        height: 1.22,
        leadingDistribution: TextLeadingDistribution.even,
        fontWeight: l.esNegrita ? FontWeight.w700 : FontWeight.w400,
        fontStyle: l.cursiva ? FontStyle.italic : FontStyle.normal,
        color: colorDe(l.color ?? (l.enlace != null ? 0x1565C0 : tinta)),
        backgroundColor: l.resalte == null ? null : colorDe(l.resalte!),
        decoration: TextDecoration.combine([
          if (l.subrayado || l.enlace != null) TextDecoration.underline,
          if (l.tachado) TextDecoration.lineThrough
        ]));

/// Las imágenes ya descifradas. Avisa cuando llega una que faltaba.
class Imagenes extends ChangeNotifier {
  Imagenes._();
  static final instancia = Imagenes._();
  final _hechas = <Uint8List, ui.Image?>{};

  ui.Image? de(Uint8List b) {
    if (_hechas.containsKey(b)) return _hechas[b];
    _hechas[b] = null;
    unawaited(() async {
      try {
        // Una foto de cámara no se ve mejor a tamaño real, y ocupa cien veces más.
        final codec = await ui.instantiateImageCodecWithSize(
            await ui.ImmutableBuffer.fromUint8List(b), getTargetSize: (w, h) {
          final k = math.min(1.0, 2000 / math.max(w, h));
          return ui.TargetImageSize(
              width: math.max(1, (w * k).round()),
              height: math.max(1, (h * k).round()));
        });
        _hechas[b] = (await codec.getNextFrame()).image;
        codec.dispose();
        notifyListeners();
      } catch (_) {
        // No es una imagen que se pueda abrir: se queda el hueco.
      }
    }());
    return null;
  }
}

class LienzoPantalla extends Lienzo {
  final Canvas c;
  LienzoPantalla(this.c);

  static final _textos = <(String, Letra), TextPainter>{};
  static TextPainter _pinta(String t, Letra l) {
    final k = (t, l);
    var p = _textos.remove(k);
    if (p == null) {
      p = TextPainter(
          text: TextSpan(text: t, style: estiloDe(l)),
          textDirection: TextDirection.ltr)
        ..layout();
      if (_textos.length > 4000) {
        final viejas = _textos.keys.take(2000).toList();
        for (final v in viejas) {
          _textos.remove(v)!.dispose();
        }
      }
    }
    return _textos[k] = p;
  }

  static int version = 0;

  /// La letra ha cambiado (acaba de cargarse): lo medido no vale.
  static void olvida() {
    Maqueta.olvida();
    version++;
    for (final p in _textos.values) {
      p.dispose();
    }
    _textos.clear();
  }

  @override
  void poligono(List<Punto> p,
      {int? relleno,
      int? borde,
      double grueso = 1,
      bool cerrado = true,
      bool aRayas = false,
      double opaco = 1}) {
    if (p.isEmpty) return;
    final path = Path()..moveTo(p.first.$1, p.first.$2);
    for (final (x, y) in p.skip(1)) {
      path.lineTo(x, y);
    }
    if (cerrado) path.close();
    if (relleno != null) {
      c.drawPath(path, Paint()..color = colorDe(relleno, opaco));
    }
    if (borde == null || grueso <= 0) return;
    final tinta = Paint()
      ..color = colorDe(borde, opaco)
      ..style = PaintingStyle.stroke
      ..strokeWidth = grueso
      ..strokeJoin = StrokeJoin.round;
    if (!aRayas) {
      c.drawPath(path, tinta);
      return;
    }
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += grueso * 7) {
        c.drawPath(m.extractPath(d, d + grueso * 4), tinta);
      }
    }
  }

  @override
  void degradado(List<Punto> p, int a, int b, double grados,
      {double opaco = 1}) {
    if (p.isEmpty) return;
    final (d, h) = Lienzo.extremos(p, grados);
    c.drawPath(
        Path()..addPolygon([for (final (x, y) in p) Offset(x, y)], true),
        Paint()
          ..shader = ui.Gradient.linear(Offset(d.$1, d.$2), Offset(h.$1, h.$2),
              [colorDe(a, opaco), colorDe(b, opaco)]));
  }

  @override
  void texto(String t, double x, double y, Letra l) {
    if (t.isEmpty) return;
    final p = _pinta(t, l);
    final baja =
        l.altura == 0 ? 0.0 : Lienzo.altoLinea(l) * (l.altura > 0 ? 0 : .38);
    p.paint(c, Offset(x, y + baja));
  }

  @override
  double ancho(String t, Letra l) => t.isEmpty ? 0 : _pinta(t, l).width;

  @override
  void imagen(Uint8List bytes, double x, double y, double w, double h,
      {double opaco = 1}) {
    final i = Imagenes.instancia.de(bytes);
    final donde = Rect.fromLTWH(x, y, w, h);
    if (i == null) {
      c.drawRect(donde, Paint()..color = const Color(0xFFEDEDED));
      return;
    }
    c.drawImageRect(
        i,
        Offset.zero & Size(i.width.toDouble(), i.height.toDouble()),
        donde,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Colors.black.withValues(alpha: opaco));
  }

  @override
  void girado(double cx, double cy, double grados, void Function() f) {
    c.save();
    c.translate(cx, cy);
    c.rotate(grados * math.pi / 180);
    c.translate(-cx, -cy);
    f();
    c.restore();
  }

  @override
  void recortado(double x, double y, double w, double h, void Function() f) {
    c.save();
    c.clipRect(Rect.fromLTWH(x, y, w, h));
    f();
    c.restore();
  }
}

/// Algo que se dibuja con un [Lienzo], y se repite cuando llegan sus imágenes.
class Dibujo extends CustomPainter {
  final void Function(LienzoPantalla l, Size s) pinta;
  final Object? clave;

  /// Lo que hay en cada sitio, para quien usa un lector de pantalla.
  final List<(Rect, String)> Function(Size)? voz;
  Dibujo(this.pinta, {this.clave, this.voz, Listenable? ademas})
      : super(repaint: Listenable.merge([Imagenes.instancia, ademas]));
  @override
  void paint(Canvas canvas, Size size) => pinta(LienzoPantalla(canvas), size);
  @override
  bool shouldRepaint(Dibujo oldDelegate) =>
      clave == null || oldDelegate.clave != clave;
  @override
  SemanticsBuilderCallback? get semanticsBuilder => voz == null
      ? null
      : (s) => [
            for (final (r, t) in voz!(s))
              CustomPainterSemantics(
                  rect: r,
                  properties: SemanticsProperties(
                      label: t, textDirection: TextDirection.ltr))
          ];
}
