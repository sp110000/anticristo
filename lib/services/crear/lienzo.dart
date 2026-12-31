// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/lienzo.dart
//
// Donde se dibuja: la pantalla o un PDF. Los gráficos, las diapositivas y las páginas se
// dibujan una sola vez contra esta interfaz, así que lo que se ve es lo que se imprime.

import 'dart:math' as math;
import 'dart:typed_data';

import 'estilo.dart';

typedef Punto = (double x, double y);

abstract class Lienzo {
  const Lienzo();

  /// [relleno] y [borde] son 0xRRGGBB. [opaco]: de 0 a 1.
  void poligono(List<Punto> p,
      {int? relleno,
      int? borde,
      double grueso = 1,
      bool cerrado = true,
      bool aRayas = false,
      double opaco = 1});

  /// [y] es la parte de arriba de la línea.
  void texto(String t, double x, double y, Letra l);
  double ancho(String t, Letra l);
  void imagen(Uint8List bytes, double x, double y, double w, double h,
      {double opaco = 1});

  /// Gira [grados] alrededor de un punto, o recorta a un rectángulo, mientras dura [f].
  void girado(double cx, double cy, double grados, void Function() f);
  void recortado(double x, double y, double w, double h, void Function() f);

  static const cuerpoBase = 11.0;
  static double altoLinea(Letra l) => (l.cuerpo ?? cuerpoBase) * 1.22;

  void rect(double x, double y, double w, double h,
          {int? relleno, int? borde, double grueso = 1, double radio = 0, double opaco = 1}) =>
      poligono(
          radio <= 0
              ? [(x, y), (x + w, y), (x + w, y + h), (x, y + h)]
              : redondeado(x, y, w, h, radio),
          relleno: relleno,
          borde: borde,
          grueso: grueso,
          opaco: opaco);

  void linea(double x1, double y1, double x2, double y2,
          {int color = 0x111111, double grueso = 1, bool aRayas = false}) =>
      poligono([(x1, y1), (x2, y2)],
          borde: color, grueso: grueso, cerrado: false, aRayas: aRayas);

  void circulo(double cx, double cy, double r,
          {int? relleno, int? borde, double grueso = 1}) =>
      poligono(elipse(cx - r, cy - r, 2 * r, 2 * r),
          relleno: relleno, borde: borde, grueso: grueso);

  /// Un texto en [x] según [donde]: su principio, su centro o su final.
  void textoEn(String t, double x, double y, Letra l, Alinea donde) => texto(
      t,
      switch (donde) {
        Alinea.centro => x - ancho(t, l) / 2,
        Alinea.derecha => x - ancho(t, l),
        _ => x
      },
      y,
      l);

  /// Lo que quepa en [w], con puntos suspensivos.
  String recorta(String t, Letra l, double w) {
    if (ancho(t, l) <= w) return t;
    var a = 0, b = t.length;
    while (a < b) {
      final m = (a + b + 1) ~/ 2;
      ancho('${t.substring(0, m)}…', l) <= w ? a = m : b = m - 1;
    }
    return a == 0 ? '' : '${t.substring(0, a).trimRight()}…';
  }

  static List<Punto> elipse(double x, double y, double w, double h) => [
        for (var i = 0; i < 48; i++)
          (
            x + w / 2 + w / 2 * math.cos(i * math.pi / 24),
            y + h / 2 + h / 2 * math.sin(i * math.pi / 24)
          )
      ];

  static List<Punto> redondeado(double x, double y, double w, double h, double r,
      {bool arriba = true, bool abajo = true, bool izquierda = true, bool derecha = true}) {
    r = math.min(r, math.min(w, h) / 2);
    final p = <Punto>[];
    void esquina(double cx, double cy, int cuarto, bool redonda, Punto pico) {
      if (!redonda || r <= 0) return p.add(pico);
      for (var i = 0; i <= 6; i++) {
        final a = (cuarto + i / 6) * math.pi / 2;
        p.add((cx + r * math.cos(a), cy + r * math.sin(a)));
      }
    }

    esquina(x + w - r, y + h - r, 0, abajo && derecha, (x + w, y + h));
    esquina(x + r, y + h - r, 1, abajo && izquierda, (x, y + h));
    esquina(x + r, y + r, 2, arriba && izquierda, (x, y));
    esquina(x + w - r, y + r, 3, arriba && derecha, (x + w, y));
    return p;
  }
}

// ───────────────────── Párrafos con formato en un ancho dado ─────────────────────

typedef Trozo = ({String t, Letra letra, double x, double ancho});

class Linea {
  final List<Trozo> trozos;
  final double ancho, alto;

  /// La última de su párrafo: no se justifica.
  final bool ultima;
  const Linea(this.trozos, this.ancho, this.alto, this.ultima);
}

/// Reparte [r] en líneas de [ancho]. [base]: la letra de lo que no dice otra cosa.
List<Linea> reparte(Lienzo l, Rico r, double ancho, Letra base,
    {double primera = 0, double interlinea = 1}) {
  final out = <Linea>[];
  var trozos = <Trozo>[];
  var x = primera, alto = 0.0;
  void cierra(bool ultima) {
    while (trozos.length > 1 && trozos.last.t.trim().isEmpty) {
      x = trozos.last.x;
      trozos.removeLast();
    }
    if (trozos.isNotEmpty && trozos.last.t.endsWith(' ')) {
      final u = trozos.removeLast();
      final t = u.t.trimRight(), w = l.ancho(t, u.letra);
      trozos.add((t: t, letra: u.letra, x: u.x, ancho: w));
      x = u.x + w;
    }
    out.add(Linea(trozos, x,
        (alto == 0 ? Lienzo.altoLinea(base) : alto) * interlinea, ultima));
    trozos = [];
    x = 0;
    alto = 0;
  }

  void pon(String t, Letra le) {
    final w = l.ancho(t, le);
    if (trozos.isNotEmpty && identical(trozos.last.letra, le)) {
      final u = trozos.removeLast();
      trozos.add((t: u.t + t, letra: le, x: u.x, ancho: u.ancho + w));
    } else {
      trozos.add((t: t, letra: le, x: x, ancho: w));
    }
    x += w;
    alto = math.max(alto, Lienzo.altoLinea(le));
  }

  // Una palabra puede cambiar de letra a medias: se parte entera o nada.
  var palabra = <(String, Letra)>[];
  void vuelca() {
    if (palabra.isEmpty) return;
    final w = palabra.fold(0.0, (s, p) => s + l.ancho(p.$1, p.$2));
    if (x + w > ancho && trozos.isNotEmpty) cierra(false);
    if (w <= ancho) {
      for (final (t, le) in palabra) {
        pon(t, le);
      }
    } else {
      // Más larga que la línea: por donde toque.
      for (final (t, le) in palabra) {
        final b = StringBuffer();
        for (final c in t.runes.map(String.fromCharCode)) {
          if (x + l.ancho('$b$c', le) > ancho && (b.isNotEmpty || trozos.isNotEmpty)) {
            if (b.isNotEmpty) pon('$b', le);
            cierra(false);
            b.clear();
          }
          b.write(c);
        }
        if (b.isNotEmpty) pon('$b', le);
      }
    }
    palabra = [];
  }

  for (final t in r.tramos) {
    var le = t.letra.sobre(base);
    if (le.altura != 0) le = le.con(cuerpo: (le.cuerpo ?? Lienzo.cuerpoBase));
    for (final m in RegExp(r'\n|[^\S\n]+|[^\s]+').allMatches(t.t)) {
      final s = m[0]!;
      if (s == '\n') {
        vuelca();
        cierra(true);
      } else if (s.trim().isEmpty) {
        vuelca();
        pon(s.replaceAll('\t', '    '), le);
      } else {
        palabra.add((s, le));
      }
    }
  }
  vuelca();
  cierra(true);
  return out;
}

double altoDe(List<Linea> l) => l.fold(0.0, (a, b) => a + b.alto);

void dibujaLineas(Lienzo l, List<Linea> lineas, double x, double y, double ancho,
    Alinea alinea) {
  for (final li in lineas) {
    dibujaLinea(l, li, x, y, ancho, alinea);
    y += li.alto;
  }
}

void dibujaLinea(
    Lienzo l, Linea li, double x, double y, double ancho, Alinea alinea) {
  final sobra = ancho - li.ancho;
  final dx = switch (alinea) {
    Alinea.centro => sobra / 2,
    Alinea.derecha => sobra,
    _ => 0.0
  };
  final justifica = alinea == Alinea.justificado && !li.ultima && sobra > 0;
  final huecos = justifica
      ? li.trozos.fold(0, (n, t) => n + ' '.allMatches(t.t).length)
      : 0;
  var corre = 0.0;
  for (final t in li.trozos) {
    // Sobre la misma línea de base aunque el tamaño cambie.
    final baja = (li.alto - Lienzo.altoLinea(t.letra)) * .8;
    if (huecos == 0) {
      l.texto(t.t, x + dx + t.x, y + baja, t.letra);
      continue;
    }
    var px = x + t.x + corre;
    for (final m in RegExp(r' |[^ ]+').allMatches(t.t)) {
      if (m[0] == ' ') {
        px += l.ancho(' ', t.letra) + sobra / huecos;
        corre += sobra / huecos;
      } else {
        l.texto(m[0]!, px, y + baja, t.letra);
        px += l.ancho(m[0]!, t.letra);
      }
    }
  }
}
