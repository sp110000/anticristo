// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Fotos ↔ píxeles con el decodificador del propio Flutter: sin paquetes nuevos.

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'modelo_imagen.dart';

/// Medidas con la forma de [ancho]×[alto] y la superficie de [t], en múltiplos
/// de 16 como pide el modelo. Una foto muy alargada se queda en 1:4.
(int, int) ajustar(int ancho, int alto, TamanoImagen t) {
  final forma = (ancho / alto).clamp(0.25, 4.0);
  final h = math.sqrt(t.ancho * t.alto / forma);
  int m16(double x) => math.max(1, (x / 16).round()) * 16;
  return (m16(h * forma), m16(h));
}

/// Los píxeles de una foto ya a la medida de [t]. Lo transparente queda blanco.
Future<Pixeles> leerFoto(Uint8List bytes, TamanoImagen t) async {
  final memoria = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(memoria, getTargetSize: (w, h) {
    final (a, b) = ajustar(w, h, t);
    return ui.TargetImageSize(width: a, height: b);
  });
  final img = (await codec.getNextFrame()).image;
  codec.dispose();
  try {
    final d = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
    final rgb = Uint8List(img.width * img.height * 3);
    for (var i = 0, o = 0; i < d.length; i += 4) {
      final fondo = 255 - d[i + 3]; // rawRgba viene multiplicado por su opacidad
      for (var c = 0; c < 3; c++) {
        rgb[o++] = d[i + c] + fondo;
      }
    }
    return (rgb: rgb, ancho: img.width, alto: img.height);
  } finally {
    img.dispose();
  }
}

Future<Uint8List> aPng(Pixeles p) async {
  final rgba = Uint8List(p.ancho * p.alto * 4);
  for (var i = 0, o = 0; i < p.rgb.length; i += 3) {
    rgba[o++] = p.rgb[i];
    rgba[o++] = p.rgb[i + 1];
    rgba[o++] = p.rgb[i + 2];
    rgba[o++] = 255;
  }
  final fin = Completer<ui.Image>();
  ui.decodeImageFromPixels(rgba, p.ancho, p.alto, ui.PixelFormat.rgba8888, fin.complete);
  final img = await fin.future;
  try {
    return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  } finally {
    img.dispose();
  }
}
