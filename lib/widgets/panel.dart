// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/panel.dart
//
// El estilo de Ajustes y de todo lo que se abre desde ahí: título arriba, texto
// gris debajo, grupos de filas redondeados y botones en gris.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import 'icono_lili.dart';
import 'movimiento.dart';

const _anchoPanel = 760.0;

/// Inter es un solo archivo de grosor variable: el grosor se pide por su eje. Con
/// `FontWeight.w600` el sistema engrosa la letra a mano y queda borrosa.
const semiNegrita = TextStyle(fontWeight: FontWeight.w500, fontVariations: [FontVariation('wght', 600)]);

/// Márgenes que centran el contenido en el hueco de verdad: al lado puede estar
/// el menú.
EdgeInsets margenPanel(double ancho) =>
    EdgeInsets.fromLTRB(math.max(20, (ancho - _anchoPanel) / 2), 8, math.max(20, (ancho - _anchoPanel) / 2), 32);

/// Botones, tarjetas y listas de estas pantallas, sin tocar los del resto.
class TemaPanel extends StatelessWidget {
  const TemaPanel({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
    const letra = TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w500);
    ButtonStyle gris() => FilledButton.styleFrom(
        backgroundColor: AppColors.surfaceGrey,
        foregroundColor: AppColors.text,
        elevation: 0,
        minimumSize: const Size(48, 42),
        textStyle: letra,
        shape: forma);
    return Theme(
      data: t.copyWith(
        filledButtonTheme: FilledButtonThemeData(style: gris()),
        elevatedButtonTheme: ElevatedButtonThemeData(style: gris()),
        outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.text,
                side: BorderSide(color: AppColors.line),
                minimumSize: const Size(48, 42),
                textStyle: letra,
                shape: forma)),
        cardTheme: CardThemeData(
            color: AppColors.surface,
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 10),
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
        listTileTheme: t.listTileTheme.copyWith(
            iconColor: AppColors.muted,
            titleTextStyle: TextStyle(fontFamily: 'Inter', fontSize: 15, letterSpacing: -.16, color: AppColors.text),
            subtitleTextStyle: TextStyle(fontFamily: 'Inter', fontSize: 13, height: 1.45, color: AppColors.muted)),
      ),
      child: child,
    );
  }
}

/// Título y explicación, como empieza cada pantalla.
class CabeceraPanel extends StatelessWidget {
  const CabeceraPanel(this.titulo, {super.key, this.texto, this.accion});
  final String titulo;
  final String? texto;
  final Widget? accion;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Entrada(
                  child: Semantics(
                      header: true,
                      child: Text(titulo,
                          style: semiNegrita.copyWith(fontSize: 23, letterSpacing: -.5)))),
              if (accion != null) accion!,
            ],
          ),
          if (texto != null) ...[const SizedBox(height: 8), TextoPanel(texto!)],
        ]),
      );
}

class TextoPanel extends StatelessWidget {
  const TextoPanel(this.texto, {super.key});
  final String texto;

  @override
  Widget build(BuildContext context) =>
      Text(texto, style: TextStyle(fontSize: 14, height: 1.55, color: AppColors.muted));
}

/// Una pantalla de Ajustes entera.
class PaginaPanel extends StatelessWidget {
  const PaginaPanel(
      {super.key, required this.titulo, this.texto, this.accion, this.acciones, required this.children});
  final String titulo;
  final String? texto;

  /// Al lado del título.
  final Widget? accion;

  /// En la barra de arriba.
  final List<Widget>? acciones;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => TemaPanel(
        child: Scaffold(
          backgroundColor: AppColors.bg,
          appBar: AppBar(actions: acciones),
          body: LayoutBuilder(
              builder: (_, hueco) => ListView(padding: margenPanel(hueco.maxWidth), children: [
                    CabeceraPanel(titulo, texto: texto, accion: accion),
                    ...children,
                  ])),
        ),
      );
}

/// Rótulo gris y, debajo, su grupo de filas.
class GrupoPanel extends StatelessWidget {
  const GrupoPanel({super.key, this.titulo, required this.children, this.relleno = const EdgeInsets.all(6)});
  final String? titulo;
  final EdgeInsets relleno;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (titulo != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Text(titulo!, style: TextStyle(fontSize: 13, color: AppColors.placeholder)),
            ),
          Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: Padding(
                padding: relleno, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
          ),
        ]),
      );
}

class FilaPanel extends StatelessWidget {
  const FilaPanel(this.icono, this.titulo, {super.key, this.detalle, required this.alTocar});
  final IconData icono;
  final String titulo;
  final String? detalle;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: alTocar,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(children: [
            IconoLili(icono, size: 20, color: AppColors.text),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: const TextStyle(fontSize: 15, letterSpacing: -.16, height: 1.35)),
                if (detalle != null)
                  Text(detalle!, style: TextStyle(fontSize: 12.5, height: 1.4, color: AppColors.placeholder)),
              ]),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right, size: 19, color: AppColors.placeholder),
          ]),
        ),
      );
}

/// Dos o más vistas de la misma pantalla.
class SelectorPanel extends StatelessWidget {
  const SelectorPanel({super.key, required this.opciones, required this.elegida, required this.alElegir});
  final List<String> opciones;
  final int elegida;
  final ValueChanged<int> alElegir;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final (i, o) in opciones.indexed)
              Flexible(child: Semantics(
                selected: i == elegida,
                button: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => alElegir(i),
                    child: AnimatedContainer(
                      duration: ritmo(context),
                      constraints: const BoxConstraints(minHeight: 38),
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      decoration: BoxDecoration(
                          color: i == elegida ? AppColors.lineStrong : Colors.transparent,
                          borderRadius: BorderRadius.circular(9)),
                      child: Center(widthFactor: 1, heightFactor: 1, child: Text(o,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: i == elegida ? AppColors.white : AppColors.muted))),
                    ),
                  ),
                ),
              )),
          ]),
        ),
      );
}
