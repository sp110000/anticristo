// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/logo_intelligence.dart
//
// Logotipo de Intelligence: la cara de robot, dibujada (sin imágenes) con las
// medidas del vídeo original, y sus cinco movimientos. Los iconos de cada
// plataforma salen de este mismo dibujo (tool/iconos.dart).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_colors.dart';

enum EstadoCara {
  /// Parpadea y mueve la mirada.
  espera,

  /// Inclina el rostro y muestra ondas de voz.
  escuchando,

  /// Levanta la mirada y anima tres puntos.
  pensando,

  /// Mueve la boca y las cejas.
  respondiendo,

  /// Sonríe.
  contenta,
}

class LogoIntelligence extends StatefulWidget {
  const LogoIntelligence(
      {super.key,
      this.size = 32,
      this.estado = EstadoCara.espera,
      this.escritura,
      this.codigo = false,
      this.animate = true});

  /// Ancho; el alto sale de la proporción del logo.
  final double size;
  final EstadoCara estado;

  /// `false`: se queda quieta en la pose de [estado].
  final TextEditingController? escritura;
  final bool animate;
  final bool codigo;

  @override
  State<LogoIntelligence> createState() => _LogoIntelligenceState();
}

class _LogoIntelligenceState extends State<LogoIntelligence> with WidgetsBindingObserver {
  bool _visible = true;
  double? _saludo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _visible = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state == AppLifecycleState.resumed;
    if (mounted) _sincronizar();
  }

  Offset? _puntero;
  void _mirar(Offset punto) {
    if (_reloj == null || widget.size <= 0) return;
    _puntero = Offset(
      (2 * punto.dx / widget.size - 1).clamp(-1.0, 1.0).toDouble(),
      (2 * punto.dy / (widget.size * PintorCara.proporcion) - 1).clamp(-1.0, 1.0).toDouble(),
    );
  }

  void _reaccionar() {
    if (_reloj != null && widget.estado == EstadoCara.espera) {
      _saludo = _desde.elapsedMilliseconds / 1000;
    }
  }

  // Un reloj de 24 pasos por segundo y no un `Ticker` a 60: solo se repinta si
  // la pose cambia, y así no le quita procesador al modelo.
  static const _paso = Duration(milliseconds: 42);
  static const _transicion = 0.32;

  Timer? _reloj;
  final _desde = Stopwatch();
  late final _pose = ValueNotifier(PoseCara.de(widget.estado, 0));
  late PoseCara _anterior = _pose.value;

  void _sincronizar() {
    final mover = _visible && widget.animate &&
        WidgetsBinding.instance is WidgetsFlutterBinding &&
        TickerMode.of(context) &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (!mover) {
      _reloj?.cancel();
      _reloj = null;
      _saludo = null;
      _puntero = null;
      _desde.stop();
      _pose.value = PoseCara.de(widget.estado, 0);
    } else if (_reloj == null) {
      _anterior = _pose.value;
      _desde
        ..reset()
        ..start();
      _reloj = Timer.periodic(_paso, (_) => _avanzar());
    }
  }

  void _avanzar() {
    final t = _desde.elapsedMilliseconds / 1000;
    var meta = PoseCara.de(widget.estado, t);
    if (widget.estado == EstadoCara.escuchando && widget.escritura != null) {
      final caret = widget.escritura!.selection.extentOffset;
      if (caret >= 0) {
        meta = PoseCara.alEscribir(t, caret);
      }
    }
    final punto = _puntero;
    if (punto != null && widget.estado == EstadoCara.espera) {
      meta = PoseCara.entre(_pose.value, PoseCara(
        x: punto.dx * 28, y: punto.dy * 17 + meta.y * .45,
        giro: punto.dx * .12, ojos: meta.ojos, sonrisa: .85,
        cejaIzq: meta.cejaIzq, cejaDer: meta.cejaDer,
      ), .26);
    }
    final inicio = _saludo;
    if (inicio != null) {
      final edad = t - inicio;
      if (edad >= 1.2) {
        _saludo = null;
      } else {
        meta = PoseCara.saludar(meta, edad);
      }
    }
    _pose.value = t >= _transicion
        ? meta
        : PoseCara.entre(_anterior, meta,
            Curves.easeOutCubic.transform(t / _transicion));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sincronizar();
  }

  @override
  void didUpdateWidget(LogoIntelligence old) {
    super.didUpdateWidget(old);
    if (old.estado != widget.estado) {
      _anterior = _pose.value;
      _saludo = null;
      _desde.reset();
    }
    _sincronizar();
  }

  @override
  void dispose() {
    _reloj?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _pose.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Intelligence',
        image: true,
        child: MouseRegion(
          onEnter: (event) {
          _mirar(event.localPosition);
          _reaccionar();
        },
        onHover: (event) => _mirar(event.localPosition),
        onExit: (_) => _puntero = null,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) {
            _mirar(event.localPosition);
            _reaccionar();
          },
          onPointerMove: (event) => _mirar(event.localPosition),
          onPointerUp: (_) => _puntero = null,
          onPointerCancel: (_) => _puntero = null,
            child: RepaintBoundary(
          child: CustomPaint(
              size: Size(widget.size, widget.size * PintorCara.proporcion),
              painter: PintorCara(_pose, codigo: widget.codigo, oscuro: Theme.of(context).brightness == Brightness.dark)),
            ),
          ),
        ),
      );
}

/// Dónde está cada pieza de la cara. Las distancias son las del vídeo
/// original: el marco mide 612 × 477.
@immutable
class PoseCara {
  const PoseCara({
    this.x = 0,
    this.y = 0,
    this.giro = 0,
    this.ojos = 88,
    this.guino = 0,
    this.cejaIzq = 0,
    this.cejaDer = 0,
    this.bocaAncho = 46,
    this.bocaAlto = 18,
    this.sonrisa = 0,
    this.ondas = 0,
    this.puntos = 0,
    this.fase = 0,
  });

  final double x, y, giro, ojos, guino, cejaIzq, cejaDer, bocaAncho, bocaAlto;

  /// De 0 (no se ve) a 1.
  final double sonrisa, ondas, puntos;

  /// Segundo de la animación, para las ondas y los puntos.
  final double fase;

  static double _onda(double t, double hz) => math.sin(t * hz * 2 * math.pi);

  /// Sube y baja una vez entre [ini] y [fin]; 0 fuera.
  static double _pulso(double t, double ini, double fin) => t <= ini || t >= fin
      ? 0
      : math.sin((t - ini) / (fin - ini) * math.pi);

  /// Va, se queda y vuelve entre [ini] y [fin].
  static double _mirada(double t, double ini, double fin) {
    if (t <= ini || t >= fin) return 0;
    const v = 0.25;
    return Curves.easeInOut.transform(
        math.min(1, math.min((t - ini) / v, (fin - t) / v)));
  }

  static PoseCara de(EstadoCara e, double t) {
    switch (e) {
      case EstadoCara.espera:
        final c = t % 7;
        final cierre = math.max(_pulso(c, 2.2, 2.42), _pulso(c, 5.6, 5.82));
        return PoseCara(
          x: 16 * _mirada(c, 0.7, 1.9) - 16 * _mirada(c, 3.4, 4.8),
          y: 11 * _onda(t, 0.32) - 6 * _mirada(c, 3.4, 4.8),
          giro: 0.045 * _onda(t, 0.21),
          sonrisa: t >= 45 ? 1 - _pulso(c, 0, 2) : .82 + .15 * _onda(t, .33),
          cejaIzq: -14 * _mirada(c, .7, 1.9) + 3 * _onda(t, .4),
          cejaDer: -13 * _mirada(c, 3.4, 4.8) - 3 * _onda(t, .4),
          ojos: 88 - 76 * cierre - (t >= 45 ? 42 * _pulso(c, 0, 2) : 0),
          bocaAlto: 18 + (t >= 45 ? 36 * _pulso(c, 0, 2) : 0),
        );
      case EstadoCara.escuchando:
        return PoseCara(
            x: 17,
            y: -8 + 2 * _onda(t, 0.4),
            giro: -5 * math.pi / 180,
            ojos: 99,
            cejaIzq: -4,
            cejaDer: -8,
            bocaAncho: 0,
            bocaAlto: 0,
            ondas: 1,
            fase: t);
      case EstadoCara.pensando:
        return PoseCara(
            x: 20 * _onda(t, 0.18),
            y: -20,
            giro: 2 * math.pi / 180,
            ojos: 76,
            cejaIzq: 4,
            cejaDer: 2,
            puntos: 1,
            fase: t);
      case EstadoCara.respondiendo:
        // Dos ritmos que no coinciden: no parece un metrónomo.
        final a = (0.5 + 0.5 * _onda(t, 2.3)) * (0.65 + 0.35 * _onda(t, 0.7));
        return PoseCara(
            y: 2 * _onda(t, 0.8),
            cejaIzq: -7 * _onda(t, 0.9),
            cejaDer: 7 * _onda(t, 0.7),
            bocaAncho: 46 + 8 * a,
            bocaAlto: 18 + 30 * a);
      case EstadoCara.contenta:
        return PoseCara(cejaIzq: -11, cejaDer: -11, sonrisa: 1,
            y: -16 * _pulso(t, 0.1, 0.65) + 4 * _onda(t, 0.42),
            giro: 0.045 * _onda(t, 0.6));
    }
  }

  // Solo la posición del cursor, sin copiar ni registrar el mensaje.
  static PoseCara alEscribir(double t, int cursor) => PoseCara(
    x: (cursor % 36 - 17.5) * 1.6,
    y: 12 + 2 * _onda(t, 0.5),
    giro: 0.025 * _onda(t, 0.32),
    ojos: 83 - 65 * _pulso(t % 4, 2.1, 2.34),
    ondas: 1, fase: t, bocaAncho: 0, bocaAlto: 0,
  );

  static PoseCara saludar(PoseCara base, double segundos) {
    if (segundos <= 0 || segundos >= 1.2) return base;
    final peso = math.min(1.0, math.min(segundos / 0.18, (1.2 - segundos) / 0.35));
    return entre(base, PoseCara(
      y: -9 * _onda(segundos, 1.5),
      giro: 0.08 * _onda(segundos, 1),
      sonrisa: 1,
      guino: _pulso(segundos, .24, .62),
      cejaIzq: -12,
      cejaDer: -8,
    ), Curves.easeOut.transform(peso));
  }

  static PoseCara entre(PoseCara a, PoseCara b, double k) {
    double m(double p, double q) => p + (q - p) * k;
    return PoseCara(
      x: m(a.x, b.x),
      y: m(a.y, b.y),
      giro: m(a.giro, b.giro),
      ojos: m(a.ojos, b.ojos),
      guino: m(a.guino, b.guino),
      cejaIzq: m(a.cejaIzq, b.cejaIzq),
      cejaDer: m(a.cejaDer, b.cejaDer),
      bocaAncho: m(a.bocaAncho, b.bocaAncho),
      bocaAlto: m(a.bocaAlto, b.bocaAlto),
      sonrisa: m(a.sonrisa, b.sonrisa),
      ondas: m(a.ondas, b.ondas),
      puntos: m(a.puntos, b.puntos),
      fase: b.fase,
    );
  }

  List<double> get _v => [
        x, y, giro, ojos, guino, cejaIzq, cejaDer, bocaAncho, bocaAlto, //
        sonrisa, ondas, puntos, fase
      ];

  @override
  bool operator ==(Object other) {
    if (other is! PoseCara) return false;
    final a = _v, b = other._v;
    for (var i = 0; i < a.length; i++) {
      if ((a[i] - b[i]).abs() > 1e-6) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(_v);
}

class PintorCara extends CustomPainter {
  PintorCara(this.pose, {this.marco = true, this.codigo = false, this.oscuro = false}) : super(repaint: pose);

  final ValueNotifier<PoseCara> pose;

  /// `false`: solo la cara, para los iconos que ya traen su fondo.
  final bool marco, oscuro;
  final bool codigo;

  static const ancho = 612.0, alto = 477.0;
  static const proporcion = alto / ancho;

  @override
  void paint(Canvas canvas, Size size) {
    final p = pose.value;
    canvas.save();
    canvas.scale(size.width / ancho, size.height / alto);
    final naranja = Paint()..color = AppColors.orange;
    final pantalla = RRect.fromLTRBR(
        36, 36, ancho - 36, alto - 36, const Radius.circular(62));
    if (marco) {
      // La peana queda fija cuando el monitor se inclina hacia el puntero.
      final carcasa = Paint()..color = oscuro ? const Color(0xFFCBD0D8) : AppColors.sidebar;
      void pieza(double x, double y, double w, double h, double radio) {
        canvas.drawRRect(RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h), Radius.circular(radio)), carcasa);
      }
      pieza(258, 342, 96, 108, 12);
      pieza(176, 438, 260, 36, 18);
      canvas
        ..translate(306, 202 + p.y * .22)
        ..rotate(p.giro * .42)
        ..scale(.80)
        ..translate(-306, -238.5);
      pieza(0, 0, ancho, alto, 78);
      canvas.drawRRect(pantalla, Paint()..color = AppColors.sidebar);
    }
    canvas.clipRRect(pantalla);

    // En pequeño los rasgos se agrandan: a su tamaño original, un ojo mediría
    // 3 píxeles en un logo de 30.
    final z = size.width >= 120
        ? 1.0
        : size.width <= 48
            ? 1.6
            : 1.6 - 0.6 * (size.width - 48) / 72;
    canvas
      ..translate(ancho / 2 + p.x, 232 + (z - 1) * 12 + p.y)
      ..rotate(p.giro)
      ..scale(z)
      ..translate(0, -232);

    void barra(double x, double y, double an, double al, [double giro = 0]) {
      if (an <= 0 || al <= 0) return;
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(giro)
        ..drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromCenter(center: Offset.zero, width: an, height: al),
                Radius.circular(math.min(an, al) / 2)),
            naranja)
        ..restore();
    }

    barra(-72, 170 + p.cejaIzq, 77, 25, -10 * math.pi / 180);
    barra(72, 175.5 + p.cejaDer, 78, 25);
    for (final x in const [-71.0, 71.0]) {
      if (codigo && p.puntos > 0.5) {
        final sentido = x.sign;
        barra(x, 233, 56, 19, sentido * 0.72);
        barra(x, 269, 56, 19, -sentido * 0.72);
        continue;
      }
      canvas.drawOval(
          Rect.fromCenter(center: Offset(x, 251), width: 59, height: p.ojos * (x > 0 ? 1 - .87 * p.guino : 1)),
          naranja);
    }

    // Boca: barra que se abre, o sonrisa.
    final recta = 1 - p.sonrisa;
    if (recta > 0.5) {
      barra(0, 302, p.bocaAncho, p.bocaAlto);
    } else {
      canvas.drawPath(
          Path()
            ..moveTo(-24, 296)
            ..quadraticBezierTo(0, 296 + 40 * p.sonrisa, 24, 296),
          Paint()
            ..color = AppColors.orange
            ..style = PaintingStyle.stroke
            ..strokeWidth = 17
            ..strokeCap = StrokeCap.round);
    }

    if (p.ondas > 0) {
      for (var i = 0; i < 7; i++) {
        final v = math.sin(p.fase * 7 - i * 0.9);
        barra((i - 3) * 11.0, 306, 7,
            (9 + 30 * v * v * (1 - (i - 3).abs() / 6)) * p.ondas);
      }
    }
    if (p.puntos > 0) {
      for (var i = 0; i < 3; i++) {
        final v = 0.5 + 0.5 * math.sin(p.fase * 5 - i * 1.6);
        canvas.drawCircle(Offset((i - 1) * 28.0, z > 1.2 ? 344 : 352),
            (3 + 6 * v) * p.puntos, naranja);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PintorCara old) => old.pose != pose || old.oscuro != oscuro || old.marco != marco || old.codigo != codigo;
}
