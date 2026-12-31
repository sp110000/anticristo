// Copyright (c) 2026 Santiago Polo Ballesteros. Ver LICENSE.
import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Trazos de LILI en cuadrícula de 24 unidades. Conserva la semántica de Icon.
class IconoLili extends Icon {
  const IconoLili(super.icon,
      {super.key, super.size, super.color, super.semanticLabel, this.animarEntrada = false});
  final bool animarEntrada;
  @override
  Widget build(BuildContext context) {
    final tema = IconTheme.of(context);
    final lado = size ?? tema.size ?? 20;
    final tinta =
        color ?? tema.color ?? Theme.of(context).colorScheme.onSurface;
    return Semantics(
        label: semanticLabel,
        // Centrado: un hueco mínimo mayor (los buscadores) no agranda el trazo.
        child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: SizedBox.square(
                dimension: lado,
                child: _Gesto(icon!, animarEntrada,
                    tinta.withValues(alpha: tinta.a * (tema.opacity ?? 1))))));
  }
}

class _Gesto extends StatefulWidget {
  final IconData tipo;
  final Color tinta;
  final bool animarEntrada;
  const _Gesto(this.tipo, this.animarEntrada, this.tinta);
  @override
  State<_Gesto> createState() => _GestoState();
}

class _GestoState extends State<_Gesto> with SingleTickerProviderStateMixin {
  late final pulso = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 460));
  @override
  void initState() {
    super.initState();
    if (widget.animarEntrada) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) mover();
      });
    }
  }

  void mover() {
    if (!MediaQuery.disableAnimationsOf(context)) pulso.forward(from: 0);
  }

  @override
  void didUpdateWidget(_Gesto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tipo != widget.tipo || oldWidget.tinta != widget.tinta) {
      mover();
    }
  }

  @override
  void dispose() {
    pulso.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
      onEnter: (_) => mover(),
      child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) => mover(),
          child:
              CustomPaint(painter: _Trazo(widget.tipo, widget.tinta, pulso))));
}

class _Trazo extends CustomPainter {
  final IconData tipo;
  final Color color;
  final Animation<double> pulso;
  _Trazo(this.tipo, this.color, this.pulso) : super(repaint: pulso);
  @override
  void paint(Canvas c, Size size) {
    final t = math.sin(pulso.value * math.pi);
    c.scale(size.width / 24);
    c.translate(12, 12);
    c.scale(1 + .07 * t);
    c.translate(-12, -12);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void linea(List<double> a) {
      final trazo = Path()..moveTo(a[0], a[1]);
      for (int i = 2; i < a.length; i += 2) {
        trazo.lineTo(a[i], a[i + 1]);
      }
      c.drawPath(trazo, p);
    }

    void caja(double x, double y, double w, double h, [double r = 3]) =>
        c.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
            p);
    void aro(double x, double y, double r) => c.drawCircle(Offset(x, y), r, p);
    void girar(double a) {
      c.translate(12, 12);
      c.rotate(a * t);
      c.translate(-12, -12);
    }

    switch (tipo) {
      case Icons.code ||
            Icons.code_rounded ||
            Icons.code_outlined ||
            Icons.data_object:
        linea([7 - t, 7, 2 - t, 12, 7 - t, 17]);
        linea([17 + t, 7, 22 + t, 12, 17 + t, 17]);
        linea([14, 4 + t * 3, 10, 20 - t * 3]);
      case Icons.edit_note_rounded || Icons.edit_square:
        c.drawPath(
            Path()
              ..moveTo(11, 4)
              ..lineTo(6, 4)
              ..quadraticBezierTo(3, 4, 3, 7)
              ..lineTo(3, 18)
              ..quadraticBezierTo(3, 21, 6, 21)
              ..lineTo(17, 21)
              ..quadraticBezierTo(20, 21, 20, 18)
              ..lineTo(20, 13),
            p);
        c.translate(-2 * t, 2 * t);
        linea([9, 15, 10, 11, 18, 3, 21, 6, 13, 14, 9, 15]);
      case Icons.search || Icons.search_rounded:
        girar(-.27);
        aro(10, 10, 7 + t);
        linea([15 + t, 15 + t, 21, 21]);
      case Icons.settings_outlined || Icons.settings_rounded:
        girar(.62);
        aro(12, 12, 3);
        final path = Path();
        for (int i = 0; i < 32; i++) {
          final a = math.pi * (i + .5) / 16;
          final r = i % 4 < 2 ? 8 : 10;
          final x = 12 + r * math.cos(a), y = 12 + r * math.sin(a);
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        c.drawPath(path..close(), p);
      case Icons.folder_outlined ||
            Icons.folder_rounded ||
            Icons.folder_open_outlined ||
            Icons.folder_open_rounded ||
            Icons.folder_open ||
            Icons.folder_zip_outlined:
        c.drawPath(
            Path()
              ..moveTo(2, 8)
              ..lineTo(2, 6)
              ..quadraticBezierTo(2, 4, 4, 4)
              ..lineTo(9, 4)
              ..lineTo(12, 7)
              ..lineTo(20, 7)
              ..quadraticBezierTo(22, 7, 22, 9)
              ..lineTo(22, 12),
            p);
        caja(2, 9 - 2 * t, 20, 11 + 2 * t, 2);
        linea([15, 16, 18, 16]);
      case Icons.menu_open_rounded:
        caja(2, 4, 20, 16, 4);
        linea([9 - 2 * t, 4, 9 - 2 * t, 20]);
        linea([16, 9, 13, 12, 16, 15]);
      case Icons.chat_bubble_outline_rounded || Icons.chat_bubble_rounded:
        c.drawPath(
            Path()
              ..moveTo(4, 21)
              ..lineTo(5, 16)
              ..cubicTo(-3, 5, 12, -2, 20, 6)
              ..cubicTo(26, 14, 17, 22, 9, 18)
              ..close(),
            p);
        linea([9, 10 - t, 15, 10 - t]);
        linea([9, 13, 12, 13]);
      case Icons.difference_outlined || Icons.account_tree_outlined:
        aro(6, 5, 2.4);
        aro(6, 19, 2.4);
        aro(18, 5 + t * 2, 2.4);
        linea([6, 8, 6, 16]);
        c.drawPath(
            Path()
              ..moveTo(6, 16)
              ..cubicTo(6, 10, 18, 16, 18, 8 + 2 * t),
            p);
      case Icons.menu_book_outlined ||
            Icons.library_books_outlined ||
            Icons.travel_explore_rounded ||
            Icons.library_books_rounded:
        for (final s in [-1.0, 1.0]) {
          c.drawPath(
              Path()
                ..moveTo(12, 20)
                ..quadraticBezierTo(12 + 4 * s, 17, 12 + 10 * s, 18 - t)
                ..lineTo(12 + 10 * s, 5 - t)
                ..quadraticBezierTo(12 + 4 * s, 4, 12, 7)
                ..close(),
              p);
          linea([12 + 3 * s, 10, 12 + 7 * s, 9 - t]);
        }
      case Icons.add_comment_outlined:
        c.drawPath(
            Path()
              ..moveTo(4, 21)
              ..lineTo(5, 16)
              ..cubicTo(-3, 5, 12, -2, 20, 6)
              ..cubicTo(26, 14, 17, 22, 9, 20)
              ..close(),
            p);
        girar(1.57);
        linea([9, 11, 15, 11]);
        linea([12, 8, 12, 14]);
      case Icons.add || Icons.add_rounded:
        girar(math.pi / 2);
        linea([4, 12, 20, 12]);
        linea([12, 4, 12, 20]);
      case Icons.close || Icons.close_rounded:
        girar(.4);
        linea([6, 6, 18, 18]);
        linea([6, 18, 18, 6]);
      case Icons.arrow_downward_rounded:
        c.translate(0, 2 * t);
        linea([5, 13, 12, 20, 19, 13]);
        linea([12, 4, 12, 20]);
      case Icons.file_download_outlined || Icons.upload_file_rounded:
        linea([3, 16, 3, 21, 21, 21, 21, 16]);
        c.translate(0, -t);
        if (tipo == Icons.file_download_outlined) {
          c.translate(0, 17);
          c.scale(1, -1);
        }
        linea([7, 8, 12, 3, 17, 8]);
        linea([12, 3, 12, 15]);
      case Icons.lightbulb_outline_rounded:
        aro(12, 9, 6 + t);
        linea([10, 18, 14, 18]);
        linea([11, 21, 13, 21]);
      case Icons.edit_outlined:
        girar(.13);
        linea([4, 20, 5, 15, 17, 3, 21, 7, 9, 19, 4, 20]);
        linea([15, 5, 19, 9]);
      case Icons.open_in_full:
        linea([4, 13, 4, 20, 11, 20]);
        linea([4, 20, 20, 4]);
        linea([13, 4, 20, 4, 20, 11]);
      case Icons.arrow_upward_rounded:
        c.translate(0, -2 * t);
        linea([5, 11, 12, 4, 19, 11]);
        linea([12, 4, 12, 20]);
      case Icons.stop_rounded:
        caja(6, 6, 12, 12);
      case Icons.expand_more:
        c.translate(0, 2 * t);
        linea([6, 9, 12, 15, 18, 9]);
      case Icons.expand_less:
        c.translate(0, -2 * t);
        linea([6, 15, 12, 9, 18, 15]);
      case Icons.chevron_left || Icons.arrow_back_ios_rounded:
        c.translate(-2 * t, 0);
        linea([15, 5, 8, 12, 15, 19]);
      case Icons.chevron_right:
        c.translate(2 * t, 0);
        linea([9, 5, 16, 12, 9, 19]);
      case Icons.play_arrow_outlined || Icons.play_arrow:
        c.translate(2 * t, 0);
        linea([6, 4, 20, 12, 6, 20, 6, 4]);
      case Icons.memory || Icons.memory_rounded:
        girar(.14);
        caja(4, 4, 16, 16, 5);
        caja(9 - t, 9 - t, 6 + 2 * t, 6 + 2 * t, 2);
        for (int i = 0; i < 4; i++) {
          girarFijo(c);
          linea([10, 2, 10, 4]);
          linea([14, 2, 14, 4]);
        }
      case Icons.tune:
        for (final y in [7.0, 17.0]) {
          final x = y == 7 ? 8 + 5 * t : 16 - 5 * t;
          linea([3, y, x - 2.5, y]);
          aro(x, y, 2.5);
          linea([x + 2.5, y, 21, y]);
        }
      case Icons.more_horiz:
        for (final x in [5.0, 12.0, 19.0]) {
          aro(x, x == 12 ? 12 - 3 * t : 12, 1);
        }
      case Icons.check_circle || Icons.check_circle_outline:
        aro(12, 12, 9);
        linea([8, 12, 11, 15, 16 + 2 * t, 9 - 2 * t]);
      case Icons.undo || Icons.redo:
        if (tipo == Icons.redo) {
          c.translate(24, 0);
          c.scale(-1, 1);
        }
        c.translate(-t, 0);
        linea([9, 5, 3, 11, 9, 17]);
        c.drawPath(
            Path()
              ..moveTo(4, 11)
              ..quadraticBezierTo(21, 6, 21, 19),
            p);
      case Icons.attach_file:
        girar(.25);
        c.drawPath(
            Path()
              ..moveTo(10, 12)
              ..lineTo(16, 6)
              ..cubicTo(22, 2, 24, 9, 20, 12)
              ..lineTo(12, 20)
              ..cubicTo(6, 25, -2, 17, 4, 11)
              ..lineTo(13, 2),
            p);
      case Icons.shield_outlined:
        linea([12, 2, 20, 5, 19, 16, 12, 22, 5, 16, 4, 5, 12, 2]);
        linea([9, 12, 11, 14, 15 + t, 9 - t]);
      case Icons.airplanemode_active:
        girar(.3);
        linea([
          12,
          2,
          14,
          10,
          21,
          14,
          21,
          16,
          13,
          14,
          14,
          20,
          10,
          20,
          11,
          14,
          3,
          16,
          3,
          14,
          10,
          10,
          12,
          2
        ]);
      case Icons.terminal:
        caja(2, 4, 20, 16);
        linea([6, 9, 9, 12, 6, 15]);
        linea([12, 15, 16 + t, 15]);
      case Icons.notes || Icons.list_alt:
        for (final y in [6.0, 12.0, 18.0]) {
          linea([4, y, 5, y]);
          linea([9, y, y == 18 ? 16 + 3 * t : 20, y]);
        }
      case Icons.copy_rounded:
        caja(8 - t, 8 - t, 13, 13);
        linea([4, 16, 3, 16, 3, 3, 16, 3, 16, 4]);
      case Icons.volume_up_outlined:
        linea([3, 9, 7, 9, 12, 5, 12, 19, 7, 15, 3, 15, 3, 9]);
        c.drawArc(Rect.fromCircle(center: const Offset(12, 12), radius: 6 + t),
            -.7, 1.4, false, p);
        c.drawArc(Rect.fromCircle(center: const Offset(12, 12), radius: 9 + t),
            -.7, 1.4, false, p);
      case Icons.stop_circle_outlined:
        aro(12, 12, 9);
        caja(9, 9, 6, 6, 1);
      case Icons.refresh_rounded:
        girar(.6);
        c.drawArc(Rect.fromCircle(center: const Offset(12, 12), radius: 8), 0,
            5.5, false, p);
        linea([13, 7, 18, 7, 18, 2]);
      case Icons.lock_outline:
        caja(5, 11, 14, 10);
        c.drawPath(
            Path()
              ..moveTo(8, 11)
              ..lineTo(8, 7.5 - t)
              ..arcToPoint(Offset(16, 7.5 - t), radius: const Radius.circular(4))
              ..lineTo(16, 11),
            p);
        linea([12, 15, 12, 17]);
      case Icons.delete_outline || Icons.delete_outline_rounded:
        linea([5, 9, 6, 21, 18, 21, 19, 9]);
        linea([4, 6 - t, 20, 6 - t]);
        linea([10, 3 - t, 14, 3 - t]);
        linea([10, 11, 10, 17]);
        linea([14, 11, 14, 17]);
      case Icons.link:
        girar(.25);
        caja(2, 8, 8, 8);
        caja(14, 8, 8, 8);
        linea([7, 12, 17, 12]);
      case Icons.error_outline ||
            Icons.help_outline ||
            Icons.error ||
            Icons.timelapse:
        aro(12, 12, 9);
        linea([12, 7 - t, 12, 13]);
        linea([12, 16, 12, 16.5]);
      case Icons.groups_outlined:
        aro(12, 8, 4);
        aro(4, 11, 2);
        aro(20, 11, 2);
        caja(6, 15, 12, 6);
      case Icons.note_add_outlined || Icons.library_add_rounded:
        caja(4, 3, 16, 18);
        girar(.3);
        linea([8, 12, 16, 12]);
        linea([12, 8, 12, 16]);
      case Icons.mic_none:
        caja(9, 2, 6, 13, 3);
        c.drawArc(const Rect.fromLTWH(5, 4, 14, 14), 0, math.pi, false, p);
        linea([12, 18, 12, 22]);
      case Icons.view_in_ar:
        girar(.25);
        linea([12, 2, 21, 7, 21, 17, 12, 22, 3, 17, 3, 7, 12, 2]);
        linea([3, 7, 12, 12, 21, 7]);
        linea([12, 12, 12, 22]);
      case Icons.table_chart_outlined:
        caja(3, 4, 18, 16);
        linea([3, 9, 21, 9]);
        linea([3, 14.5, 21, 14.5]);
        linea([10 + t, 9, 10 + t, 20]);
      case Icons.slideshow:
        caja(3, 4, 18, 12, 1);
        linea([12, 16, 12, 18, 8, 21]);
        linea([12, 18, 16, 21]);
        linea([10 + t, 8, 14 + t, 10, 10 + t, 12, 10 + t, 8]);
      case Icons.extension_outlined:
        girar(.2);
        linea([3, 21, 8, 16]);
        linea([15, 3, 12, 6]);
        linea([21, 9, 18, 12]);
        linea([10, 5, 19, 14]);
        c.drawPath(
            Path()
              ..moveTo(11, 6)
              ..lineTo(6, 11)
              ..cubicTo(3, 16, 10, 21, 14, 17)
              ..lineTo(18, 13),
            p);
      case Icons.alarm_on_outlined:
        aro(12, 13, 8.5);
        linea([3, 6, 6, 3]);
        linea([18, 3, 21, 6]);
        linea([8, 13, 11, 16, 16 + t, 10 - t]);
      case Icons.create_new_folder_outlined:
        linea([10, 19, 3, 19, 3, 5, 10, 5, 13, 8, 21, 8, 21, 12]);
        linea([13, 17, 21, 17]);
        linea([17, 13, 17, 21]);
      case Icons.account_circle_outlined:
        aro(12, 12, 10);
        aro(12, 9, 3);
        c.drawArc(
            const Rect.fromLTWH(5, 15, 14, 11), math.pi, math.pi, false, p);
      case Icons.download_rounded:
        c.translate(0, t);
        linea([12, 3, 12, 15]);
        linea([8, 11, 12, 15, 16, 11]);
        linea([4, 16, 4, 20, 20, 20, 20, 16]);
      case Icons.biotech:
        girar(.12);
        linea([4, 21, 20, 21]);
        linea([10, 3, 16, 8, 13, 11, 7, 6, 10, 3]);
        linea([5, 15, 12, 15]);
        c.drawArc(const Rect.fromLTWH(6, 8, 13, 13), -1, 2.6, false, p);
      case Icons.build_outlined:
        girar(.3);
        linea([3, 20, 12, 11, 14, 13, 5, 22, 3, 20]);
        linea([7, 7, 12, 2, 22, 12, 17, 17, 7, 7]);
      case Icons.wifi:
        for (final (i, r) in const [9.0, 5.5].indexed) {
          c.drawArc(Rect.fromCircle(center: Offset(12, 18 - (1 - i) * t), radius: r + 2), -2.36, 1.57, false, p);
        }
        aro(12, 18, .8);
      case Icons.image_outlined:
        caja(3, 4, 18, 16);
        aro(8.5, 9.5 - t, 1.7);
        linea([3.5, 18, 9.5, 13, 13, 16, 16.5, 12, 20.5, 16]);
      case Icons.psychology_outlined:
        linea([6, 21, 6, 3 + t, 18, 3 + t, 18, 21, 12, 16.5, 6, 21]);
      case Icons.troubleshoot_outlined:
        aro(12, 12, 9);
        linea([6, 12, 9, 12, 11, 8 - t, 13.5, 16 + t, 15, 12, 18, 12]);
      case Icons.format_align_left ||
            Icons.format_align_center ||
            Icons.format_align_right ||
            Icons.format_align_justify:
        for (final (i, y) in const [5.0, 9.7, 14.4, 19.0].indexed) {
          final w = tipo == Icons.format_align_justify || i.isEven ? 16.0 : 10 + 2 * t;
          final x = tipo == Icons.format_align_left
              ? 4.0
              : tipo == Icons.format_align_right
                  ? 20 - w
                  : 12 - w / 2;
          linea([x, y, x + w, y]);
        }
      case Icons.format_list_bulleted || Icons.format_list_numbered:
        for (final (i, y) in const [6.0, 12.0, 18.0].indexed) {
          if (tipo == Icons.format_list_bulleted) {
            aro(5, y, 1.1);
          } else {
            linea(i == 0 ? [4, y - 1, 5.2, y - 2, 5.2, y + 2] : [3.8, y - 2, 6, y - 2, 4, y + 2, 6.2, y + 2]);
          }
          linea([10, y, 20 + t, y]);
        }
      case Icons.format_indent_increase || Icons.format_indent_decrease:
        linea([4, 5, 20, 5]);
        linea([12, 10, 20, 10]);
        linea([12, 14, 20, 14]);
        linea([4, 19, 20, 19]);
        final d = tipo == Icons.format_indent_increase;
        linea(d ? [4 + t, 9, 8 + t, 12, 4 + t, 15] : [8 - t, 9, 4 - t, 12, 8 - t, 15]);
      case Icons.format_line_spacing:
        linea([3, 7 - t, 5.5, 4 - t, 8, 7 - t]);
        linea([5.5, 4 - t, 5.5, 20 + t]);
        linea([3, 17 + t, 5.5, 20 + t, 8, 17 + t]);
        for (final y in const [6.0, 12.0, 18.0]) {
          linea([12, y, 21, y]);
        }
      case Icons.format_color_fill:
        girar(-.2);
        linea([11, 3, 18, 10, 10, 18, 3, 11, 11, 3]);
        linea([3, 11, 18, 10]);
        linea([20.5, 14, 19.5, 17 + t, 21.5, 17 + t, 20.5, 14]);
      case Icons.border_all:
        caja(4, 4, 16, 16, 1);
        linea([12, 4, 12, 20]);
        linea([4, 12, 20, 12]);
      case Icons.call_merge:
        caja(3, 5, 18, 14, 1);
        linea([6, 12, 10 + t, 12]);
        linea([8 + t, 10, 10 + t, 12, 8 + t, 14]);
        linea([18, 12, 14 - t, 12]);
        linea([16 - t, 10, 14 - t, 12, 16 - t, 14]);
      case Icons.wrap_text:
        linea([4, 6, 20, 6]);
        linea([4, 18, 9, 18]);
        c.drawPath(
            Path()
              ..moveTo(4, 12)
              ..lineTo(17, 12)
              ..cubicTo(22, 12, 22, 18, 17, 18)
              ..lineTo(13 - t, 18),
            p);
        linea([15 - t, 15.5, 12.5 - t, 18, 15 - t, 20.5]);
      case Icons.filter_alt_outlined:
        linea([4, 5, 20, 5, 14, 12.5, 14, 19 + t, 10, 17, 10, 12.5, 4, 5]);
      case Icons.sort_by_alpha || Icons.sort:
        for (final (i, y) in const [6.0, 12.0, 18.0].indexed) {
          linea([4, y, 14 - i * 4, y]);
        }
        linea([18, 5, 18, 19 + t]);
        linea([15.5, 16 + t, 18, 19 + t, 20.5, 16 + t]);
      case Icons.insert_chart_outlined || Icons.bar_chart:
        linea([4, 4, 4, 20, 21, 20]);
        caja(7.5, 12 - t, 3, 8 + t, .5);
        caja(12.5, 7, 3, 13, .5);
        caja(17.5, 10 - 2 * t, 3, 10 + 2 * t, .5);
      case Icons.functions:
        linea([18, 7, 18, 4, 6, 4, 13 + t, 12, 6, 20, 18, 20, 18, 17]);
      case Icons.picture_as_pdf_outlined || Icons.print_outlined:
        linea([7, 9, 7, 3, 17, 3, 17, 9]);
        caja(3, 9, 18, 8, 2);
        caja(7, 14, 10, 7 + t, .5);
      case Icons.category_outlined:
        aro(7.5, 16.5, 4);
        caja(13.5, 13, 7, 7, 1);
        linea([12, 3 - t, 16.5, 10, 7.5, 10, 12, 3 - t]);
      case Icons.text_fields:
        linea([4, 7, 4, 4, 20, 4, 20, 7]);
        linea([12, 4, 12, 20]);
        linea([9 - t, 20, 15 + t, 20]);
      case Icons.content_cut:
        girar(.2);
        aro(6.5, 18, 2.5);
        aro(17.5, 18, 2.5);
        linea([8, 16, 16.5, 3]);
        linea([16, 16, 7.5, 3]);
      case Icons.content_paste:
        caja(4, 5, 16, 16, 2);
        caja(8, 2.5 - t, 8, 5, 1.5);
        linea([8, 12, 16, 12]);
        linea([8, 16, 13, 16]);
      case Icons.flip_to_front || Icons.flip_to_back:
        final f = tipo == Icons.flip_to_front;
        caja(f ? 9 - t : 3, f ? 9 - t : 3, 12, 12, 1);
        linea(f ? [6, 15, 3, 15, 3, 3, 15, 3, 15, 6] : [18, 9, 21, 9, 21, 21, 9, 21, 9, 18]);
      case Icons.border_outer || Icons.crop_square:
        caja(4, 4, 16, 16, 1);
      case Icons.palette_outlined:
        aro(12, 12, 9);
        aro(8, 10, 1.1 + t * .3);
        aro(12, 7.5, 1.1 + t * .3);
        aro(16, 10, 1.1 + t * .3);
        aro(15, 16, 2);
      case Icons.horizontal_rule || Icons.remove:
        linea([4 - t, 12, 20 + t, 12]);
      case Icons.insert_page_break:
        linea([5, 9, 5, 3, 19, 3, 19, 9]);
        linea([5, 15, 5, 21, 19, 21, 19, 15]);
        for (final x in const [3.0, 9.0, 15.0]) {
          linea([x, 12, x + 4, 12]);
        }
      case Icons.sticky_note_2_outlined:
        linea([4, 4, 20, 4, 20, 14, 14, 20, 4, 20, 4, 4]);
        linea([20, 14, 14, 14, 14, 20]);
        linea([8, 9, 16 - t, 9]);
      case Icons.zoom_in:
        aro(10, 10, 7);
        linea([15.2, 15.2, 21, 21]);
        linea([7, 10, 13, 10]);
        linea([10, 7 - t, 10, 13 + t]);
      case Icons.animation:
        caja(9 + t, 5, 12, 10, 1);
        linea([6, 8, 6, 18, 18, 18]);
        linea([3, 11, 3, 21, 15, 21]);
      default:
        linea([5, 21, 5, 3, 14, 3, 19, 8, 19, 21, 5, 21]);
        linea([14, 3, 14, 8, 19, 8]);
        linea([9, 12, 15, 12]);
        linea([9, 16, 13 + t * 2, 16]);
    }
  }

  void girarFijo(Canvas c) {
    c.translate(12, 12);
    c.rotate(math.pi / 2);
    c.translate(-12, -12);
  }

  @override
  bool shouldRepaint(_Trazo old) =>
      old.tipo != tipo || old.color != color || old.pulso != pulso;
}
