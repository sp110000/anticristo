// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/pinta_hoja.dart
//
// Cómo se dibuja una hoja de cálculo, en la pantalla y en las páginas de un PDF.

import 'dart:math' as math;

import 'estilo.dart';
import 'formula.dart';
import 'hoja.dart';
import 'lienzo.dart';
import 'lienzo_pdf.dart';

class PintaHoja {
  static const raya = 0xD9D9D9;
  final Hoja h;
  final Sitios sx, sy;
  PintaHoja(this.h)
      : sx = h.sitiosColumnas,
        sy = h.sitiosFilas;

  /// Las celdas que caen en un hueco. [dx], [dy]: qué punto de la hoja, ya a escala [z],
  /// está en su esquina. [activa]: la que se está escribiendo, con lo [escrito].
  void celdas(Lienzo l, double x, double y, double w, double al, double dx,
      double dy, double z,
      {(int, int)? activa, String escrito = '', bool rayas = true}) {
    double px(double v) => x + v * z - dx;
    double py(double v) => y + v * z - dy;
    final cs = sx.vistas(sx.en(dx / z), sx.en((dx + w) / z)).toList();
    final fs = sy.vistas(sy.en(dy / z), sy.en((dy + al) / z)).toList();
    // Rayas primero, y encima lo que tenga color.
    for (final c in rayas ? cs : const <int>[]) {
      l.linea(px(sx.fin(c)), y, px(sx.fin(c)), math.min(y + al, py(sy.total)),
          color: raya, grueso: .7);
    }
    for (final f in rayas ? fs : const <int>[]) {
      l.linea(x, py(sy.fin(f)), math.min(x + w, px(sx.total)), py(sy.fin(f)),
          color: raya, grueso: .7);
    }
    final pintadas = <Zona>{};
    final bordes = <void Function()>[];
    void celda(int f, int c, {bool soloTexto = false}) {
      final u = h.uniones.isEmpty ? null : h.unionDe(f, c);
      if (u != null) {
        if (!pintadas.add(u)) return;
        f = u.f1;
        c = u.c1;
      }
      final editando = activa == (f, c);
      final fo = h.pintado(f, c);
      if (h.texto(f, c).isEmpty && !editando && fo == FormatoCelda.liso) {
        return;
      }
      final a = px(sx.inicio(c)), b = py(sy.inicio(f));
      final cw = px(sx.fin(u?.c2 ?? c)) - a, ch = py(sy.fin(u?.f2 ?? f)) - b;
      if (!soloTexto) {
        if (fo.fondo != null || u != null) {
          l.rect(a, b, cw, ch,
              relleno: fo.fondo ?? 0xFFFFFF,
              borde: rayas && fo.fondo == null ? raya : null,
              grueso: .7);
        }
        if (fo.bordes != 0) {
          bordes.add(() {
            final g = fo.grosor * 1.3 * z, k = fo.colorBorde ?? 0x111111;
            if (fo.bordes & 1 != 0) {
              l.linea(a, b, a + cw, b, color: k, grueso: g);
            }
            if (fo.bordes & 2 != 0) {
              l.linea(a + cw, b, a + cw, b + ch, color: k, grueso: g);
            }
            if (fo.bordes & 4 != 0) {
              l.linea(a, b + ch, a + cw, b + ch, color: k, grueso: g);
            }
            if (fo.bordes & 8 != 0) {
              l.linea(a, b, a, b + ch, color: k, grueso: g);
            }
          });
        }
      }
      var t = editando ? escrito : h.visto(f, c);
      if (t.isEmpty) return;
      final v = editando ? t : h.valor(f, c);
      final letra = fo.letra.con(
          cuerpo: (fo.letra.cuerpo ?? 11) * 4 / 3 * z,
          color: fo.letra.color ?? (v is ErrorHoja ? 0xB42318 : 0x111111));
      final alinea = fo.alinea ??
          (v is double
              ? Alinea.derecha
              : v is bool || v is ErrorHoja
                  ? Alinea.centro
                  : Alinea.izquierda);
      final margen = 6 * z, linea = Lienzo.altoLinea(letra);
      if (fo.ajusta && v is! double || t.contains('\n')) {
        final ls = reparte(l, Rico.de(t), cw - 2 * margen, letra);
        final alto = altoDe(ls);
        final yy = switch (fo.vertical) {
          -1 => b + 3 * z,
          0 => b + (ch - alto) / 2,
          _ => b + ch - alto - 3 * z
        };
        return l.recortado(
            a,
            b,
            cw,
            ch,
            () => dibujaLineas(l, ls, a + margen, math.max(b + 1, yy),
                cw - 2 * margen, alinea));
      }
      final tw = l.ancho(t, letra);
      var ini = a, fin = a + cw;
      if (tw > cw - 2 * margen && u == null) {
        if (v is double && !editando) {
          t = '#' *
              math.max(
                  1,
                  ((cw - 2 * margen) / math.max(1, l.ancho('#', letra)))
                      .floor());
        } else {
          // Un texto largo se sale por encima de las celdas vacías de al lado.
          if (alinea != Alinea.derecha) {
            for (var k = sx.otra(c, 1), antes = c;
                k != antes && fin < a + tw + margen && h.texto(f, k).isEmpty;
                antes = k, k = sx.otra(k, 1)) {
              fin = px(sx.fin(k));
            }
          }
          if (alinea != Alinea.izquierda) {
            for (var k = sx.otra(c, -1), antes = c;
                k != antes &&
                    ini > a + cw - tw - margen &&
                    h.texto(f, k).isEmpty;
                antes = k, k = sx.otra(k, -1)) {
              ini = px(sx.inicio(k));
            }
          }
        }
      }
      final yy = switch (fo.vertical) {
        -1 => b + 3 * z,
        0 => b + (ch - linea) / 2,
        _ => b + ch - linea - math.min(4 * z, math.max(0, (ch - linea) / 2))
      };
      l.recortado(
          ini,
          b,
          fin - ini,
          ch,
          () => switch (alinea) {
                Alinea.derecha =>
                  l.textoEn(t, a + cw - margen, yy, letra, alinea),
                Alinea.centro => l.textoEn(t, a + cw / 2, yy, letra, alinea),
                _ => l.texto(t, a + margen, yy, letra)
              });
    }

    for (final f in fs) {
      if (py(sy.inicio(f)) > y + al) break;
      // Un texto que empieza antes de lo que se ve puede llegar hasta aquí.
      final fila = h.celdas.fila(f);
      if (cs.isNotEmpty && fila[cs.first].isEmpty) {
        final c = fila.anterior(cs.first);
        if (c >= 0 && sx.visible(c) && sx.inicio(cs.first) - sx.fin(c) < 3000) {
          celda(f, c, soloTexto: true);
        }
      }
      for (final c in cs) {
        celda(f, c);
      }
    }
    for (final b in bordes) {
      b();
    }
  }

  /// En hojas A4, de pie o tumbadas según quepa mejor. Las filas inmovilizadas se repiten.
  static List<PaginaPdf> paginas(Hoja h) {
    final u = h.usada;
    final sx = h.sitiosColumnas, sy = h.sitiosFilas;
    var ancho = 0.0, alto = 0.0;
    if (u != null) {
      ancho = sx.fin(u.c2);
      alto = sy.fin(u.f2);
    }
    for (final g in h.graficos) {
      ancho = math.max(ancho, g.x + g.ancho);
      alto = math.max(alto, g.y + g.alto);
    }
    if (ancho <= 0 || alto <= 0) return [];
    const margen = 36.0, corto = 595.0, largo = 842.0;
    final tumbada = ancho * .75 > corto - 2 * margen;
    final pw = tumbada ? largo : corto, ph = tumbada ? corto : largo;
    final w = pw - 2 * margen, al = ph - 2 * margen;
    // De ancho cabe entera si no hay que reducirla demasiado.
    final z = math.min(.75, math.max(.4, w / ancho));
    List<(double, double)> corta(Sitios s, double total, double hueco) {
      final out = <(double, double)>[];
      var a = 0.0;
      while (a < total - .5) {
        var b = a + hueco >= total ? total : s.inicio(s.en(a + hueco));
        if (b <= a + .5) b = a + hueco;
        b = math.min(b, total);
        out.add((a, b));
        a = b;
      }
      return out;
    }

    final fijas =
        h.filasFijas == 0 ? 0.0 : math.min(sy.inicio(h.filasFijas), al / z / 3);
    final p = PintaHoja(h);
    final out = <PaginaPdf>[];
    final filas = corta(sy, alto, al / z - fijas),
        columnas = corta(sx, ancho, w / z);
    // Dos celdas en dos esquinas no son miles de páginas en blanco.
    final con = filas.length * columnas.length <= 400 ? null : <int>{};
    if (con != null) {
      int cual(List<(double, double)> l, double p) {
        var a = 0, b = l.length - 1;
        while (a < b) {
          final m = (a + b + 1) ~/ 2;
          l[m].$1 <= p ? a = m : b = m - 1;
        }
        return a;
      }

      final deColumna = <int, int>{};
      for (final (f, x) in h.celdas.todas) {
        if (!sy.visible(f)) continue;
        final i = cual(filas, sy.inicio(f));
        for (final (c, _) in x.todas) {
          if (!sx.visible(c)) continue;
          final j = deColumna[c] ??= cual(columnas, sx.inicio(c));
          con.add(j * filas.length + i);
        }
      }
      for (final g in h.graficos) {
        for (var j = cual(columnas, g.x);
            j <= cual(columnas, g.x + g.ancho);
            j++) {
          for (var i = cual(filas, g.y); i <= cual(filas, g.y + g.alto); i++) {
            con.add(j * filas.length + i);
          }
        }
      }
    }
    for (final (j, (a, b)) in columnas.indexed) {
      for (final (i, (c, d)) in filas.indexed) {
        if (con != null && !con.contains(j * filas.length + i)) continue;
        out.add((
          ancho: pw,
          alto: ph,
          pinta: (l) {
            var y = margen;
            void trozo(double desde, double hasta) {
              final tw = (b - a) * z, th = (hasta - desde) * z;
              l.recortado(margen - 1, y - 1, tw + 2, th + 2, () {
                p.celdas(l, margen, y, tw - .01, th - .01, a * z, desde * z, z,
                    rayas: false);
                for (final g in h.graficos) {
                  final gx = margen + (g.x - a) * z, gy = y + (g.y - desde) * z;
                  l.rect(gx, gy, g.ancho * z, g.alto * z,
                      relleno: 0xFFFFFF, borde: raya, grueso: .7);
                  h.graficoDe(g).dibuja(l, gx, gy, g.ancho * z, g.alto * z,
                      escala: z * 1.2);
                }
              });
              y += th;
            }

            if (i > 0 && fijas > 0) trozo(0, fijas);
            trozo(c, d);
          }
        ));
      }
    }
    return out;
  }
}
