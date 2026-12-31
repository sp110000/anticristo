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

  /// De [a] a [b] en la dirección [grados]: 0, a la derecha; 90, hacia abajo.
  void degradado(List<Punto> p, int a, int b, double grados,
          {double opaco = 1}) =>
      poligono(p, relleno: mezcla(a, b, .5), opaco: opaco);

  /// Los dos extremos de un degradado que cubre [p].
  static (Punto, Punto) extremos(List<Punto> p, double grados) {
    var x0 = double.infinity, y0 = x0, x1 = -x0, y1 = -x0;
    for (final (x, y) in p) {
      x0 = math.min(x0, x);
      x1 = math.max(x1, x);
      y0 = math.min(y0, y);
      y1 = math.max(y1, y);
    }
    final a = grados * math.pi / 180, c = math.cos(a), s = math.sin(a);
    final r = ((x1 - x0) * c.abs() + (y1 - y0) * s.abs()) / 2;
    final cx = (x0 + x1) / 2, cy = (y0 + y1) / 2;
    return ((cx - r * c, cy - r * s), (cx + r * c, cy + r * s));
  }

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
          {int? relleno,
          int? borde,
          double grueso = 1,
          double radio = 0,
          double opaco = 1}) =>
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

  static List<Punto> redondeado(
      double x, double y, double w, double h, double r,
      {bool arriba = true,
      bool abajo = true,
      bool izquierda = true,
      bool derecha = true}) {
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

/// [desde]: en qué letra del texto empieza.
typedef Trozo = ({String t, Letra letra, double x, double ancho, int desde});

class Linea {
  final List<Trozo> trozos;
  final double ancho, alto;

  /// De qué letra a cuál del texto. El espacio del final no cuenta en [ancho].
  final int desde, hasta;

  /// La última de su párrafo: no se justifica.
  final bool ultima;
  const Linea(
      this.trozos, this.ancho, this.alto, this.desde, this.hasta, this.ultima);

  /// Cuánto se corre cada espacio al justificar en [w].
  double _hueco(double w) {
    if (ultima || w <= ancho) return 0;
    // Los del final no cuentan: la línea acaba en la última palabra.
    final t = trozos.map((t) => t.t).join().trimRight();
    final n = ' '.allMatches(t).length;
    return n == 0 ? 0 : (w - ancho) / n;
  }

  double _sangra(double w, Alinea a) => switch (a) {
        Alinea.centro => (w - ancho) / 2,
        Alinea.derecha => w - ancho,
        _ => 0.0
      };

  /// Dónde cae la letra [i], contando desde el borde izquierdo del hueco de ancho [w].
  double xDe(Lienzo l, int i, double w, Alinea a) {
    final h = a == Alinea.justificado ? _hueco(w) : 0.0;
    var x = trozos.isEmpty ? 0.0 : trozos.first.x, corre = 0.0;
    for (final t in trozos) {
      final n = (i - t.desde).clamp(0, t.t.length);
      final parte = t.t.substring(0, n);
      if (h > 0) corre += h * ' '.allMatches(parte).length;
      x = t.x + (n == t.t.length ? t.ancho : l.ancho(parte, t.letra));
      if (n < t.t.length) break;
    }
    return _sangra(w, a) + x + corre;
  }

  /// La letra que hay en [x].
  int letraEn(Lienzo l, double x, double w, Alinea a) {
    var n = desde, m = hasta;
    while (n < m) {
      final k = (n + m + 1) ~/ 2;
      xDe(l, k, w, a) <= x ? n = k : m = k - 1;
    }
    if (n >= hasta) return hasta;
    // La más cercana de las dos.
    return x - xDe(l, n, w, a) > xDe(l, n + 1, w, a) - x ? n + 1 : n;
  }
}

/// Reparte [r] en líneas de [ancho]. [base]: la letra de lo que no dice otra cosa.
List<Linea> reparte(Lienzo l, Rico r, double ancho, Letra base,
    {double primera = 0, double interlinea = 1}) {
  final out = <Linea>[];
  var trozos = <Trozo>[];
  var x = primera, alto = 0.0, empieza = 0;
  void cierra(bool ultima, int hasta) {
    // El espacio del final no empuja: se queda fuera del ancho.
    var fin = x;
    for (final t in trozos.reversed) {
      final u = t.t.trimRight();
      if (u.isEmpty && t.t != '\t') {
        fin = t.x;
        continue;
      }
      if (u.length < t.t.length && t.t != '\t') fin = t.x + l.ancho(u, t.letra);
      break;
    }
    out.add(Linea(
        trozos,
        fin,
        (alto == 0 ? Lienzo.altoLinea(base) : alto) * interlinea,
        empieza,
        hasta,
        ultima));
    trozos = [];
    x = 0;
    alto = 0;
    empieza = hasta;
  }

  void pon(String t, Letra le, int desde) {
    final w = t == '\t' ? 36 - x % 36 : l.ancho(t, le);
    final u = trozos.lastOrNull;
    if (u != null && identical(u.letra, le) && u.t != '\t' && t != '\t') {
      trozos.last =
          (t: u.t + t, letra: le, x: u.x, ancho: u.ancho + w, desde: u.desde);
    } else {
      trozos.add((t: t, letra: le, x: x, ancho: w, desde: desde));
    }
    x += w;
    alto = math.max(alto, Lienzo.altoLinea(le));
  }

  // Una palabra puede cambiar de letra a medias: se parte entera o nada.
  var palabra = <(String, Letra, int)>[];
  void vuelca() {
    if (palabra.isEmpty) return;
    final w = palabra.fold(0.0, (s, p) => s + l.ancho(p.$1, p.$2));
    if (x + w > ancho && trozos.isNotEmpty) cierra(false, palabra.first.$3);
    if (w <= ancho) {
      for (final (t, le, d) in palabra) {
        pon(t, le, d);
      }
    } else {
      // Más larga que la línea: por donde toque.
      for (final (t, le, d) in palabra) {
        final b = StringBuffer();
        var i = d;
        for (final c in t.runes.map(String.fromCharCode)) {
          if (x + l.ancho('$b$c', le) > ancho &&
              (b.isNotEmpty || trozos.isNotEmpty)) {
            if (b.isNotEmpty) pon('$b', le, i);
            i += b.length;
            cierra(false, i);
            b.clear();
          }
          b.write(c);
        }
        if (b.isNotEmpty) pon('$b', le, i);
      }
    }
    palabra = [];
  }

  var i = 0;
  for (final t in r.tramos) {
    final le = t.letra.sobre(base);
    for (final m in RegExp(r'\n|\t|[^\S\n\t]+|[^\s]+').allMatches(t.t)) {
      final s = m[0]!, d = i + m.start;
      if (s == '\n') {
        vuelca();
        cierra(true, d);
        empieza = d + 1;
      } else if (s.trim().isEmpty) {
        vuelca();
        pon(s, le, d);
      } else {
        palabra.add((s, le, d));
      }
    }
    i += t.t.length;
  }
  vuelca();
  cierra(true, i);
  return out;
}

double altoDe(List<Linea> l) => l.fold(0.0, (a, b) => a + b.alto);

void dibujaLineas(Lienzo l, List<Linea> lineas, double x, double y,
    double ancho, Alinea alinea) {
  for (final li in lineas) {
    dibujaLinea(l, li, x, y, ancho, alinea);
    y += li.alto;
  }
}

void dibujaLinea(
    Lienzo l, Linea li, double x, double y, double ancho, Alinea alinea) {
  final dx = li._sangra(ancho, alinea);
  final hueco = alinea == Alinea.justificado ? li._hueco(ancho) : 0.0;
  var corre = 0.0;
  for (final t in li.trozos) {
    if (t.t == '\t') continue;
    // Sobre la misma línea de base aunque el tamaño cambie.
    final baja = (li.alto - Lienzo.altoLinea(t.letra)) * .8;
    if (hueco == 0) {
      l.texto(t.t, x + dx + t.x, y + baja, t.letra);
      continue;
    }
    var px = x + t.x + corre;
    for (final m in RegExp(r' |[^ ]+').allMatches(t.t)) {
      final w = l.ancho(m[0]!, t.letra);
      if (m[0] == ' ') {
        px += w + hueco;
        corre += hueco;
      } else {
        l.texto(m[0]!, px, y + baja, t.letra);
        px += w;
      }
    }
  }
}
