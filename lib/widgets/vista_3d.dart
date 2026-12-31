// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/vista_3d.dart
//
// Objeto 3D que se gira con el dedo o el ratón. Se dibuja con el lienzo de
// Flutter, igual en todas las plataformas y sin componentes de fuera.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../services/crear/escena3d.dart';

class Vista3D extends StatefulWidget {
  final Escena3D escena;
  const Vista3D({super.key, required this.escena});

  @override
  State<Vista3D> createState() => _Vista3DState();
}

class _Vista3DState extends State<Vista3D> {
  var _giro = -.6, _alza = .4, _zoom = 1.0, _zoomAntes = 1.0;

  void _mueve(double dx, double dy, [double zoom = 1]) => setState(() {
        _giro += dx;
        _alza = (_alza + dy).clamp(-1.5, 1.5);
        _zoom = (_zoom * zoom).clamp(.3, 5);
      });

  @override
  Widget build(BuildContext context) => Semantics(
        label:
            'Objeto 3D: ${widget.escena.titulo}, ${widget.escena.piezas.length} piezas',
        child: Stack(children: [
          Positioned.fill(
            child: Listener(
              onPointerSignal: (s) {
                if (s is! PointerScrollEvent) return;
                // Si no, la rueda movería también la página.
                GestureBinding.instance.pointerSignalResolver.register(
                    s, (_) => _mueve(0, 0, math.exp(-s.scrollDelta.dy / 400)));
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleStart: (_) => _zoomAntes = _zoom,
                onScaleUpdate: (d) {
                  _zoom = (_zoomAntes * d.scale).clamp(.3, 5);
                  _mueve(
                      d.focalPointDelta.dx * .01, d.focalPointDelta.dy * .01);
                },
                child: ClipRect(
                    child: CustomPaint(
                        painter: _Pintor(widget.escena, _giro, _alza, _zoom,
                            AppColors.line))),
              ),
            ),
          ),
          // Para quien no puede arrastrar.
          Positioned(
            right: 4,
            bottom: 4,
            child: Row(children: [
              for (final (icono, que, f) in <(IconData, String, VoidCallback)>[
                (Icons.rotate_left, 'Girar', () => _mueve(math.pi / 8, 0)),
                (Icons.remove, 'Alejar', () => _mueve(0, 0, 1 / 1.25)),
                (Icons.add, 'Acercar', () => _mueve(0, 0, 1.25)),
              ])
                IconButton(
                    tooltip: que, onPressed: f, icon: Icon(icono, size: 20)),
            ]),
          ),
        ]),
      );
}

class _Pintor extends CustomPainter {
  final Escena3D escena;
  final double giro, alza, zoom;
  final Color suelo;
  _Pintor(this.escena, this.giro, this.alza, this.zoom, this.suelo);

  @override
  void paint(Canvas canvas, Size size) {
    final (a, b) = escena.limites;
    final centro = ((a.$1 + b.$1) / 2, (a.$2 + b.$2) / 2, (a.$3 + b.$3) / 2);
    final radio = math.max(
        .01,
        math.sqrt(math.pow(b.$1 - a.$1, 2) +
                math.pow(b.$2 - a.$2, 2) +
                math.pow(b.$3 - a.$3, 2)) /
            2);
    final (cg, sg, ca, sa) =
        (math.cos(giro), math.sin(giro), math.cos(alza), math.sin(alza));
    V3 gira(V3 v) {
      final x = v.$1 * cg + v.$3 * sg, z = -v.$1 * sg + v.$3 * cg;
      return (x, v.$2 * ca - z * sa, v.$2 * sa + z * ca);
    }

    // La cámara, a cuatro radios: con perspectiva y sin meterse en el objeto.
    final escala = math.min(size.width, size.height) * 1.7 * zoom;
    (Offset, double) pon(V3 v) {
      final (x, y, z) = gira((
        (v.$1 - centro.$1) / radio,
        (v.$2 - centro.$2) / radio,
        (v.$3 - centro.$3) / radio
      ));
      final d = 4 - z;
      return (
        Offset(
            size.width / 2 + x * escala / d, size.height / 2 - y * escala / d),
        d
      );
    }

    final lapiz = Paint()
      ..color = suelo
      ..strokeWidth = 1;
    for (var i = -4; i <= 4; i++) {
      final k = i * radio / 3, l = radio * 4 / 3;
      canvas.drawLine(pon((centro.$1 + k, a.$2, centro.$3 - l)).$1,
          pon((centro.$1 + k, a.$2, centro.$3 + l)).$1, lapiz);
      canvas.drawLine(pon((centro.$1 - l, a.$2, centro.$3 + k)).$1,
          pon((centro.$1 + l, a.$2, centro.$3 + k)).$1, lapiz);
    }

    final caras = <(double, Offset, Offset, Offset, int)>[];
    for (final t in escena.malla) {
      final (p, dp) = pon(t.a);
      final (q, dq) = pon(t.b);
      final (r, dr) = pon(t.c);
      // De espaldas: la tapa otra.
      if ((q.dx - p.dx) * (r.dy - p.dy) - (q.dy - p.dy) * (r.dx - p.dx) >= 0) {
        continue;
      }
      final n = gira(t.normal);
      final luz =
          .45 + .55 * math.max(0, n.$1 * -.35 + n.$2 * .65 + n.$3 * .67);
      int tono(int c) => (c * luz).round().clamp(0, 255);
      caras.add((
        dp + dq + dr,
        p,
        q,
        r,
        0xff000000 |
            tono(t.color >> 16 & 255) << 16 |
            tono(t.color >> 8 & 255) << 8 |
            tono(t.color & 255)
      ));
    }
    caras.sort((x, y) => y.$1.compareTo(x.$1));
    final puntos = Float32List(caras.length * 6);
    final colores = Int32List(caras.length * 3);
    for (final (i, c) in caras.indexed) {
      puntos.setAll(
          i * 6, [c.$2.dx, c.$2.dy, c.$3.dx, c.$3.dy, c.$4.dx, c.$4.dy]);
      colores.fillRange(i * 3, i * 3 + 3, c.$5);
    }
    canvas.drawVertices(
        ui.Vertices.raw(ui.VertexMode.triangles, puntos, colors: colores),
        BlendMode.dst,
        Paint());
  }

  @override
  bool shouldRepaint(_Pintor o) =>
      o.escena != escena ||
      o.giro != giro ||
      o.alza != alza ||
      o.zoom != zoom ||
      o.suelo != suelo;
}
