// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/vierordt_logo.dart
//
// Logotipo de Vierordt: el diablo rojo con tridente (assets/logo.png, el
// mismo de los iconos), con un reflejo animado. Copia en
// sp110000/historiasclinicas_net (lib/core/vierordt/logo_vierordt.dart):
// si lo cambias, cámbialo en los dos.

import 'dart:math' as math;

import 'package:flutter/material.dart';

class VierordtLogo extends StatefulWidget {
  const VierordtLogo({super.key, this.size = 32, this.animate = true});

  final double? size;

  /// Anima el logo: un reflejo de luz lo cruza cada 4 s y «respira»
  /// suavemente. Queda quieto con «reducir movimiento» y en las pruebas.
  final bool animate;

  @override
  State<VierordtLogo> createState() => _VierordtLogoState();
}

class _VierordtLogoState extends State<VierordtLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(VierordtLogo old) {
    super.didUpdateWidget(old);
    _sync();
  }

  bool _hecha = false;

  void _sync() {
    final animar =
        widget.animate &&
        WidgetsBinding.instance is WidgetsFlutterBinding &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (animar) {
      // Acotada: una animación sin fin roba CPU al modelo en equipos sin GPU.
      if (!_c.isAnimating && !_hecha) {
        _hecha = true;
        _c.repeat(count: 3).whenCompleteOrCancel(() {
          if (mounted) _c.value = 0;
        });
      }
    } else if (_c.isAnimating || _c.value != 0) {
      _c
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lado = widget.size ?? IconTheme.of(context).size ?? 24;
    final imagen = Image.asset(
      'assets/logo.png',
      width: lado,
      height: lado,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
    return Semantics(
      label: 'Anticristo',
      image: true,
      child: SizedBox.square(
        dimension: lado,
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _c,
            child: imagen,
            builder: (_, hijo) {
              final t = _c.value;
              if (t == 0) return hijo!;
              // Respira: ±2 % de escala con un seno suave.
              final escala = 1 + 0.02 * math.sin(t * 2 * math.pi);
              // Reflejo: cruza en diagonal durante el primer 35 % del ciclo.
              final k = (t / 0.35).clamp(0.0, 1.0);
              final x = -1.5 + 3.0 * k;
              final visible = t < 0.35;
              return Transform.scale(
                scale: escala,
                child: !visible
                    ? hijo
                    : ShaderMask(
                        blendMode: BlendMode.srcATop,
                        shaderCallback: (r) => LinearGradient(
                          begin: Alignment(x - 0.6, -1),
                          end: Alignment(x + 0.6, 1),
                          colors: const [
                            Color(0x00FFFFFF),
                            Color(0x66FFFFFF),
                            Color(0x00FFFFFF),
                          ],
                          stops: const [0.35, 0.5, 0.65],
                        ).createShader(r),
                        child: hijo,
                      ),
              );
            },
          ),
        ),
      ),
    );
  }
}
