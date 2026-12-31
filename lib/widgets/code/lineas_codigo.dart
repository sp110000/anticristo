// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/code/lineas_codigo.dart
//
// Dibuja las líneas de un código que se ven, y solo esas. El campo de texto del
// editor mide el archivo entero en cada pulsación: con un color por palabra, en
// uno de 1.500 líneas eran más de mil milisegundos. Ahí va liso y sin color, y
// lo que se lee es esto, puesto encima letra sobre letra.

import 'package:flutter/material.dart';

import '../../app_colors.dart';
import '../../services/code/colores_codigo.dart';
import '../code_block.dart';

/// La letra del editor, medida: cuánto ocupa con el tamaño de texto del equipo.
class LetraCodigo {
  final TextStyle estilo;
  final TextScaler escala;
  late final double alto, ancho;

  LetraCodigo(this.estilo, this.escala) {
    final p = pinta(const TextSpan(text: '0000000000\n0'));
    alto = p.height / 2;
    ancho = p.width / 10;
    p.dispose();
  }

  factory LetraCodigo.de(BuildContext context, TextStyle estilo) => LetraCodigo(
      MediaQuery.boldTextOf(context)
          ? estilo.copyWith(fontWeight: FontWeight.bold)
          : estilo,
      MediaQuery.textScalerOf(context));

  TextPainter pinta(InlineSpan s) => TextPainter(
      text: TextSpan(style: estilo, children: [s]),
      textDirection: TextDirection.ltr,
      textScaler: escala,
      strutStyle: StrutStyle.fromTextStyle(estilo, forceStrutHeight: true))
    ..layout();

  /// Un ancho en el que [lineas] cabe seguro sin partirse. No hace falta el
  /// justo: medirlas todas costaría lo mismo que dibujarlas.
  double anchoDe(List<String> lineas) {
    var mayor = 0.0;
    for (final l in lineas) {
      // Ninguna letra pasa de cuatro huecos: con menos que eso no hay que mirarla.
      if (l.length * 4 <= mayor) continue;
      var n = 0.0;
      for (final c in l.codeUnits) {
        n += c == 9
            ? 4
            : c < 0x250
                ? 1
                : 2.5;
      }
      if (n > mayor) mayor = n;
    }
    return (mayor + 2) * ancho;
  }

  @override
  bool operator ==(Object other) =>
      other is LetraCodigo && other.estilo == estilo && other.escala == escala;
  @override
  int get hashCode => Object.hash(estilo, escala);
}

/// Las líneas ya medidas. Al escribir solo cambia una; al desplazarse, entran unas pocas.
class _Hechas {
  final _p = <(String, int, bool), TextPainter>{};

  TextPainter dame((String, int, bool) clave, TextPainter Function() haz) {
    final p = _p.remove(clave) ?? haz();
    _p[clave] = p;
    if (_p.length > 400) _p.remove(_p.keys.first)?.dispose();
    return p;
  }

  void vacia() {
    for (final p in _p.values) {
      p.dispose();
    }
    _p.clear();
  }
}

/// Pinta las líneas entre las que se ven de [vertical], desde [margen].
class LineasCodigo extends StatefulWidget {
  final LetraCodigo letra;
  final ScrollController vertical;
  final double margen;

  /// Cuándo hay que volver a pintar, además de al desplazarse.
  final Listenable cambios;
  final int Function() cuantas;

  /// El texto de una línea y sus colores.
  final (String, List<TramoCodigo>) Function(int linea) linea;

  /// En vez del texto, su número; `true` si va marcado.
  final bool Function(int linea)? numeros;

  const LineasCodigo(
      {super.key,
      required this.letra,
      required this.vertical,
      required this.margen,
      required this.cambios,
      required this.cuantas,
      required this.linea,
      this.numeros});

  @override
  State<LineasCodigo> createState() => _LineasCodigoState();
}

class _LineasCodigoState extends State<LineasCodigo> {
  final _hechas = _Hechas();
  bool _oscuro = AppColors.oscuro;

  @override
  void didUpdateWidget(LineasCodigo old) {
    super.didUpdateWidget(old);
    if (old.letra != widget.letra || _oscuro != AppColors.oscuro) {
      _oscuro = AppColors.oscuro;
      _hechas.vacia();
    }
  }

  @override
  void dispose() {
    _hechas.vacia();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
      child: ExcludeSemantics(
          child: RepaintBoundary(
              child: CustomPaint(
                  painter: _Pintor(widget, _hechas), size: Size.infinite))));
}

class _Pintor extends CustomPainter {
  final LineasCodigo w;
  final _Hechas hechas;
  _Pintor(this.w, this.hechas)
      : super(repaint: Listenable.merge([w.vertical, w.cambios]));

  @override
  void paint(Canvas canvas, Size size) {
    final alto = w.letra.alto;
    var desde = 0.0, hasta = 1000.0;
    if (w.vertical.hasClients && w.vertical.position.hasViewportDimension) {
      desde = w.vertical.offset;
      hasta = desde + w.vertical.position.viewportDimension;
    }
    final fin = ((hasta - w.margen) / alto).ceil().clamp(0, w.cuantas());
    for (var i = ((desde - w.margen) / alto).floor().clamp(0, fin);
        i < fin;
        i++) {
      final y = w.margen + i * alto;
      if (w.numeros case final marcada?) {
        final m = marcada(i), t = '${i + 1}';
        final p = hechas.dame((t, 0, m), () => w.letra.pinta(_numero(t, m)));
        p.paint(canvas, Offset(size.width - p.width, y));
      } else {
        final (t, c) = w.linea(i);
        if (t.isEmpty) continue;
        final p = hechas.dame((t, Object.hashAll(c), false),
            () => w.letra.pinta(TextSpan(children: pintaCodigo(t, c))));
        p.paint(canvas, Offset(0, y));
      }
    }
  }

  static TextSpan _numero(String t, bool marcado) => TextSpan(
      text: t,
      style: marcado
          ? TextStyle(color: AppColors.teal, fontWeight: FontWeight.w700)
          : TextStyle(color: AppColors.placeholder));

  // Se crea uno al reconstruir el editor, que es cuando algo ha cambiado.
  @override
  bool shouldRepaint(_Pintor old) => true;
}
