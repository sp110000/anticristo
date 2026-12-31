// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/marca_autor.dart
//
// «Hecho con [taza de café animada] por @sp110000», como firman los proyectos en
// GitHub. Va bajo «Ajustes»; la titularidad, en el aviso legal.

import 'dart:math' as math;

import 'package:flutter/material.dart';

class MarcaAutor extends StatelessWidget {
  const MarcaAutor({super.key, required this.color, this.fontSize = 12});

  final Color color;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final letra = TextStyle(
        fontFamily: 'JetBrainsMono', fontSize: fontSize, color: color);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
      child: Semantics(
        label: 'Hecho con café por @sp110000',
        excludeSemantics: true,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('Hecho con', style: letra),
            const SizedBox(width: 7),
            TazaCafe(color: color),
            const SizedBox(width: 5),
            Text('por @sp110000', style: letra),
          ]),
        ),
      ),
    );
  }
}

/// Taza de café con tres hilos de vapor que suben y se desvanecen.
///
/// En las pruebas (binding de test) y con «reducir animaciones» queda quieta:
/// una animación infinita haría que `pumpAndSettle` no terminara nunca.
class TazaCafe extends StatefulWidget {
  const TazaCafe({super.key, required this.color});

  final Color color;

  @override
  State<TazaCafe> createState() => _TazaCafeState();
}

class _TazaCafeState extends State<TazaCafe>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animar = WidgetsBinding.instance is WidgetsFlutterBinding &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (animar && !_c.isAnimating) {
      _mover();
    } else if (!animar) {
      _c.value = 0.35;
      _c.stop();
    }
  }

  /// Tres vueltas y descansa. Sin GPU, una animación sin fin ocupaba casi dos
  /// núcleos con la app en reposo y se los quitaba al modelo.
  void _mover() =>
      _c.repeat(count: 3).whenCompleteOrCancel(() {
        if (mounted) _c.value = 0.35;
      });

  void _puntero() {
    if (WidgetsBinding.instance is WidgetsFlutterBinding &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false) &&
        !_c.isAnimating) {
      _mover();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => _puntero(),
      child: SizedBox(
        width: 22,
        height: 26,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) =>
              CustomPaint(painter: _PintorTaza(_c.value, widget.color)),
        ),
      ),
    );
  }
}

class _PintorTaza extends CustomPainter {
  _PintorTaza(this.t, this.color);
  final Color color;

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final trazo = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    // Taza: cuerpo, asa y plato.
    final w = size.width, h = size.height;
    final cuerpo = Path()
      ..moveTo(w * 0.10, h * 0.55)
      ..lineTo(w * 0.72, h * 0.55)
      ..lineTo(w * 0.66, h * 0.88)
      ..quadraticBezierTo(w * 0.64, h * 0.93, w * 0.58, h * 0.93)
      ..lineTo(w * 0.24, h * 0.93)
      ..quadraticBezierTo(w * 0.18, h * 0.93, w * 0.16, h * 0.88)
      ..close();
    canvas.drawPath(cuerpo, trazo);
    canvas.drawArc(
      Rect.fromLTWH(w * 0.62, h * 0.60, w * 0.28, h * 0.18),
      -1.4,
      2.8,
      false,
      trazo,
    );
    canvas.drawLine(
      Offset(w * 0.04, h * 0.98),
      Offset(w * 0.80, h * 0.98),
      trazo,
    );

    // Vapor: tres hilos ondulados, desfasados, que suben y se apagan.
    for (var k = 0; k < 3; k++) {
      final f = (t + k / 3) % 1.0;
      final opacidad = (f < 0.2 ? f / 0.2 : (1 - f) / 0.8).clamp(0.0, 1.0);
      final vapor = Paint()
        ..color = color.withValues(alpha: 0.85 * opacidad)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      final x = w * (0.24 + 0.17 * k);
      final base = h * 0.48 - f * h * 0.14;
      final alto = h * 0.30;
      final camino = Path()..moveTo(x, base);
      const pasos = 24;
      for (var j = 1; j <= pasos; j++) {
        final y = base - alto * j / pasos;
        // Media onda suave que se desplaza: el hilo «serpentea» al subir.
        final dx = 1.6 * math.sin(j / pasos * math.pi * 1.5 + f * 2 * math.pi);
        camino.lineTo(x + dx, y);
      }
      canvas.drawPath(camino, vapor);
    }
  }

  @override
  bool shouldRepaint(_PintorTaza old) => old.t != t || old.color != color;
}
