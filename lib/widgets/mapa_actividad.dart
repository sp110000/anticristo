// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/mapa_actividad.dart
//
// Cuántas preguntas se le hicieron a LILI cada día. Sale de las conversaciones
// guardadas en este equipo: si se borran, desaparece.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../app_colors.dart';

DateTime diaDe(DateTime d) => DateTime(d.year, d.month, d.day);

/// Lunes de la primera semana de las [semanas] que acaban en la de [hoy].
DateTime primerDia(DateTime hoy, int semanas) =>
    DateTime(hoy.year, hoy.month, hoy.day - (hoy.weekday - 1) - 7 * (semanas - 1));

class MapaActividad extends StatefulWidget {
  const MapaActividad({super.key, required this.dias, this.hoy});

  /// Preguntas de cada día (`diaDe`).
  final Map<DateTime, int> dias;
  final DateTime? hoy;

  @override
  State<MapaActividad> createState() => _MapaActividadState();
}

class _MapaActividadState extends State<MapaActividad> {
  DateTime? _dia;

  static String _cuantas(int n) => n == 1 ? '1 pregunta' : '$n preguntas';

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, hueco) {
        final hoy = diaDe(widget.hoy ?? DateTime.now());
        // Un año si cabe; en el teléfono, las semanas que se vean bien.
        final semanas = (hueco.maxWidth / 13).floor().clamp(8, 53);
        final paso = hueco.maxWidth / semanas;
        final inicio = primerDia(hoy, semanas);
        final total = widget.dias.entries.where((e) => !e.key.isBefore(inicio)).fold(0, (a, e) => a + e.value);
        void mirar(Offset p) {
          final d = DateTime(inicio.year, inicio.month,
              inicio.day + (p.dx / paso).floor().clamp(0, semanas - 1) * 7 + (p.dy / paso).floor().clamp(0, 6));
          if (d != _dia) setState(() => _dia = d.isAfter(hoy) ? null : d);
        }

        final dia = _dia;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(
            label: '${_cuantas(total)} en las últimas $semanas semanas',
            image: true,
            child: ExcludeSemantics(
              child: MouseRegion(
                onHover: (e) => mirar(e.localPosition),
                onExit: (_) => setState(() => _dia = null),
                child: GestureDetector(
                  onTapDown: (e) => mirar(e.localPosition),
                  child: CustomPaint(
                      size: Size(hueco.maxWidth, paso * 7 + 22),
                      painter: _Mapa(widget.dias, inicio, hoy, semanas, paso, dia, MediaQuery.textScalerOf(context))),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
              dia == null
                  ? '${_cuantas(total)} en las últimas $semanas semanas'
                  : '${DateFormat("d 'de' MMMM", 'es').format(dia)} · ${_cuantas(widget.dias[dia] ?? 0)}',
              style: TextStyle(fontSize: 13, color: AppColors.placeholder)),
        ]);
      });
}

class _Mapa extends CustomPainter {
  _Mapa(this.dias, this.inicio, this.hoy, this.semanas, this.paso, this.marcado, this.escala);
  final Map<DateTime, int> dias;
  final DateTime inicio, hoy;
  final int semanas;
  final double paso;
  final DateTime? marcado;
  final TextScaler escala;

  @override
  void paint(Canvas canvas, Size size) {
    final lado = paso * .78;
    final tope = math.max(4, dias.values.fold(0, math.max));
    var mes = 0, libre = 0.0;
    for (var s = 0; s < semanas; s++) {
      for (var d = 0; d < 7; d++) {
        final dia = DateTime(inicio.year, inicio.month, inicio.day + s * 7 + d);
        if (dia.isAfter(hoy)) break;
        final n = dias[dia] ?? 0;
        final caja = RRect.fromRectAndRadius(
            Rect.fromLTWH(s * paso, d * paso, lado, lado), Radius.circular(lado * .28));
        canvas.drawRRect(caja,
            Paint()..color = n == 0 ? AppColors.surfaceGrey : AppColors.white.withValues(alpha: .35 + .65 * math.sqrt(n / tope).clamp(0, 1)));
        if (dia == marcado) {
          canvas.drawRRect(caja, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = AppColors.white);
        }
        if (dia.month == mes || d > 0) continue;
        mes = dia.month;
        // Un mes que solo asoma por la izquierda taparía el rótulo del siguiente.
        if (s == 0 && DateTime(dia.year, dia.month, dia.day + 21).month != mes) continue;
        final texto = TextPainter(
            text: TextSpan(
                text: DateFormat('MMM', 'es').format(dia).replaceAll('.', ''),
                style: TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppColors.placeholder)),
            textScaler: escala,
            maxLines: 1,
            textDirection: TextDirection.ltr)
          ..layout();
        final x = s * paso;
        if (x >= libre && x + texto.width <= size.width) {
          texto.paint(canvas, Offset(x, paso * 7 + 4));
          libre = x + texto.width + 8;
        }
        texto.dispose();
      }
    }
  }

  @override
  bool shouldRepaint(_Mapa old) =>
      old.dias != dias || old.marcado != marcado || old.paso != paso || old.hoy != hoy || old.escala != escala;
}
