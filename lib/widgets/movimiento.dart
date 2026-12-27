import 'package:flutter/material.dart';

import '../app_colors.dart';

Duration ritmo(BuildContext context, [int ms = 190]) =>
    !TickerMode.of(context) || MediaQuery.maybeDisableAnimationsOf(context) == true
        ? Duration.zero
        : Duration(milliseconds: ms);

/// La entrada conserva el hijo entre fotogramas, incluso durante el streaming.
class Entrada extends StatelessWidget {
  const Entrada({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    duration: ritmo(context),
    curve: Curves.easeOutCubic,
    tween: Tween(begin: TickerMode.of(context) ? 0.0 : 1.0, end: 1.0),
    child: child,
    builder: (_, t, contenido) => Transform.translate(
      offset: Offset(0, 7 * (1 - t)),
      child: Opacity(opacity: 0.72 + 0.28 * t, child: contenido),
    ),
  );
}

class MarcoEntrada extends StatefulWidget {
  const MarcoEntrada({super.key, required this.child});
  final Widget child;

  @override
  State<MarcoEntrada> createState() => _MarcoEntradaState();
}

class _MarcoEntradaState extends State<MarcoEntrada> {
  bool foco = false;
  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    onFocusChange: (v) {
      if (mounted && foco != v) setState(() => foco = v);
    },
    child: AnimatedContainer(
      duration: ritmo(context, 150),
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: foco ? AppColors.orange : AppColors.lineStrong),
        boxShadow: [BoxShadow(
          color: (foco ? AppColors.orange : Colors.black).withValues(alpha: 0.08),
          blurRadius: 12, offset: const Offset(0, 3),
        )],
      ),
      child: widget.child,
    ),
  );
}
