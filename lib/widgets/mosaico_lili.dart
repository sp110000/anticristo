// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/mosaico_lili.dart
//
// La cara de LILI hecha de puntos: se arma, parpadea y mira a los lados. Al
// tocarla se deshace y se vuelve a armar. Dibujada, sin imágenes ni vídeo.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_colors.dart';

/// Qué hay en cada punto de la cara, y con cuánta luz.
enum PiezaMosaico { fuera, marco, fondo, ojo, ceja, boca }

/// `#` marco, `o` ojo, `c` ceja, `s` boca.
const _dibujo = [
  ' ############# ',
  '#             #',
  '#  cc     cc  #',
  '#             #',
  '#   oo   oo   #',
  '#   oo   oo   #',
  '#   oo   oo   #',
  '#             #',
  '#    s   s    #',
  '#     sss     #',
  '#             #',
  ' ############# ',
];

const anchoCara = 15, altoCara = 12;
const _armado = 1.7;

/// Número fijo entre 0 y 1 para un punto: el mismo dibujo siempre se mueve igual.
double _azar(int a, int b, [int c = 0]) {
  final x = math.sin(a * 127.1 + b * 311.7 + c * 74.7) * 43758.5453;
  return x - x.floorToDouble();
}

double _pulso(double t, double ini, double fin) =>
    t <= ini || t >= fin ? 0 : math.sin((t - ini) / (fin - ini) * math.pi);

/// La pieza de la columna [x] y la fila [y] de la cara en el segundo [t].
PiezaMosaico piezaMosaico(int x, int y, double t) {
  PiezaMosaico en(int x, int y) {
    if (y < 0 || y >= altoCara || x < 0 || x >= anchoCara) return PiezaMosaico.fuera;
    return switch (_dibujo[y][x]) {
      '#' => PiezaMosaico.marco,
      'o' => PiezaMosaico.ojo,
      'c' => PiezaMosaico.ceja,
      's' => PiezaMosaico.boca,
      _ => (y == 0 || y == altoCara - 1) ? PiezaMosaico.fuera : PiezaMosaico.fondo,
    };
  }

  final fija = en(x, y);
  if (fija == PiezaMosaico.fuera || fija == PiezaMosaico.marco) return fija;
  final c = t % 9;
  final mira = c > 2.2 && c < 3.8 ? 1 : c > 5.2 && c < 6.8 ? -1 : 0;
  final x0 = x - mira;
  if (x0 < 1 || x0 > anchoCara - 2) return PiezaMosaico.fondo;
  final p = en(x0, y);
  final cerrado = [1.5, 4.5, 7.6, 7.95].any((s) => c > s && c < s + .17);
  if (p == PiezaMosaico.ojo && cerrado && y != 5) return PiezaMosaico.fondo;
  return p == PiezaMosaico.marco ? PiezaMosaico.fondo : p;
}

class MosaicoLili extends StatefulWidget {
  const MosaicoLili({super.key});

  @override
  State<MosaicoLili> createState() => _MosaicoLiliState();
}

class _MosaicoLiliState extends State<MosaicoLili> with WidgetsBindingObserver {
  // Como el logo: un reloj de 24 pasos por segundo, parado si no se ve, para no
  // quitarle procesador al modelo.
  Timer? _reloj;
  final _desde = Stopwatch();
  final _t = ValueNotifier(_armado + 10);
  bool _delante = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _delante = state == AppLifecycleState.resumed;
    if (mounted) _sincronizar();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sincronizar();
  }

  void _sincronizar() {
    final mover = _delante &&
        WidgetsBinding.instance is WidgetsFlutterBinding &&
        TickerMode.of(context) &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (!mover) {
      _reloj?.cancel();
      _reloj = null;
      _desde.stop();
      _t.value = _armado + 10;
    } else if (_reloj == null) {
      _armar();
      _reloj = Timer.periodic(const Duration(milliseconds: 42), (_) => _t.value = _desde.elapsedMilliseconds / 1000);
    }
  }

  void _armar() => _desde
    ..reset()
    ..start();

  @override
  void dispose() {
    _reloj?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'La cara de LILI, hecha de puntos',
        image: true,
        child: GestureDetector(
          onTap: () {
            if (_reloj != null) _armar();
          },
          child: LayoutBuilder(builder: (_, hueco) {
            final paso = PintorMosaico.pasoPara(hueco.maxWidth);
            return RepaintBoundary(
                child: CustomPaint(
                    size: Size(hueco.maxWidth, paso * (altoCara + 4)), painter: PintorMosaico(_t, paso)));
          }),
        ),
      );
}

class PintorMosaico extends CustomPainter {
  PintorMosaico(this.t, this.paso) : super(repaint: t);
  final ValueNotifier<double> t;
  final double paso;

  /// Que la cara quepa entera con aire a los lados.
  static double pasoPara(double ancho) => (ancho / (anchoCara + 4)).clamp(8.0, 27.0);

  @override
  void paint(Canvas canvas, Size size) {
    final s = t.value;
    final columnas = (size.width / paso).floor();
    final filas = (size.height / paso).floor();
    // La cara, centrada en la cuadrícula.
    final x0 = (columnas - anchoCara) ~/ 2, y0 = (filas - altoCara) ~/ 2;
    final margen = (size.width - columnas * paso) / 2;
    final pincel = Paint()..isAntiAlias = true;
    final radio = paso * .41;
    for (var f = 0; f < filas; f++) {
      for (var c = 0; c < columnas; c++) {
        final x = c - x0, y = f - y0;
        final azar = _azar(x, y);
        final centro = Offset(margen + (c + .5) * paso, (f + .5) * paso);
        // Los de fuera se apagan con la distancia.
        final lejos = math.sqrt(math.pow((x - 7) / 13, 2) + math.pow((y - 5.5) / 9.5, 2));
        final apagado = (.05 * (1.35 - lejos)).clamp(0.0, .05);

        // Cada punto se enciende en su momento, de abajo arriba.
        final turno = (.55 * (1 - y / altoCara) + .45 * azar) * (_armado - .45);
        final hecho = Curves.easeOutCubic.transform(((s - turno) / .45).clamp(0.0, 1.0));
        final onda = .5 + .5 * math.sin(s * (1.1 + azar) + azar * 6.28);
        // Un brillo que cruza la cara de vez en cuando.
        final barrido = _pulso((s + 3) % 6.5 - (x + y) * .055, 0, .55);

        final pieza = piezaMosaico(x, y, s);
        if (pieza == PiezaMosaico.fuera) {
          pincel.color = AppColors.white.withValues(alpha: apagado);
          canvas.drawCircle(centro, radio, pincel);
          _visita(canvas, centro, radio, x, y, s, hecho);
          continue;
        }
        final luz = switch (pieza) {
          PiezaMosaico.marco => .62 + .26 * onda + .12 * barrido,
          PiezaMosaico.fondo => .10 + .10 * onda + .22 * barrido,
          PiezaMosaico.ceja => .82 + .10 * onda,
          _ => 1.0,
        };
        pincel.color = AppColors.white.withValues(alpha: (apagado + (luz - apagado) * hecho).clamp(0.0, 1.0));
        canvas.drawCircle(centro, radio * (.55 + .45 * hecho), pincel);
      }
    }
  }

  /// Caras pequeñas que se asoman alrededor del marco y se van.
  void _visita(Canvas canvas, Offset centro, double radio, int x, int y, double s, double hecho) {
    final dx = x < 0 ? -x : x - anchoCara + 1, dy = y < 0 ? -y : y - altoCara + 1;
    final cerca = math.max(dx, dy);
    if (cerca > 2) return;
    const dura = 4.2;
    final fase = s / dura + _azar(x, y, 1);
    final vuelta = fase.floor();
    if (_azar(x, y, vuelta + 2) > (cerca <= 1 ? .24 : .10)) return;
    final p = fase - vuelta;
    final luz = math.sin(p * math.pi) * hecho * (cerca <= 1 ? .8 : .5);
    if (luz < .03) return;
    final tono = .35 + .4 * _azar(x, y, 7);
    canvas.drawCircle(centro, radio, Paint()..color = Color.lerp(AppColors.bg, AppColors.white, tono * luz)!);
    final ojos = Paint()..color = AppColors.white.withValues(alpha: luz);
    for (final lado in const [-1, 1]) {
      canvas.drawOval(
          Rect.fromCenter(
              center: centro + Offset(lado * radio * .32, -radio * .12), width: radio * .26, height: radio * .5),
          ojos);
    }
  }

  @override
  bool shouldRepaint(PintorMosaico old) => old.paso != paso || old.t != t;
}
