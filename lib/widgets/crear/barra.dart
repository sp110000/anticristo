// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/crear/barra.dart
//
// Los menús y la barra de botones de los tres editores, y sus selectores de letra y color.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_colors.dart';
import '../../services/crear/estilo.dart';
import '../../services/crear/letras.dart';
import '../icono_lili.dart';
import 'lienzo_pantalla.dart';

/// Una orden de un menú. Sin [alTocar] y con [dentro], un submenú; sin nada, una raya.
class Orden {
  final String texto;
  final VoidCallback? alTocar;
  final List<Orden>? dentro;
  final bool activa;
  final MenuSerializableShortcut? atajo;
  const Orden(this.texto, this.alTocar,
      {this.dentro, this.activa = false, this.atajo});
  const Orden.raya() : this('', null);
}

class Menus extends StatelessWidget {
  final List<(String, List<Orden>)> menus;
  const Menus(this.menus, {super.key});

  static List<Widget> _de(List<Orden> o) => [
        for (final x in o)
          if (x.dentro != null)
            _Submenu(x.texto, _de(x.dentro!))
          else if (x.texto.isEmpty)
            const Divider(height: 8)
          else
            MenuItemButton(
                onPressed: x.alTocar,
                shortcut: x.atajo,
                leadingIcon: x.activa
                    ? const IconoLili(Icons.check_circle_outline, size: 16)
                    : null,
                child: Text(x.texto)),
      ];

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: MenuBar(
            style: const MenuStyle(
                elevation: WidgetStatePropertyAll(0),
                padding: WidgetStatePropertyAll(EdgeInsets.zero),
                shape: WidgetStatePropertyAll(LinearBorder.none),
                backgroundColor: WidgetStatePropertyAll(Colors.transparent)),
            children: [
              for (final (n, o) in menus)
                SubmenuButton(
                    menuChildren: _de(o),
                    menuStyle: const MenuStyle(
                        maximumSize: WidgetStatePropertyAll(Size(340, 520))),
                    child: Text(n)),
            ]),
      );
}

/// Se abre al pasar el ratón; pulsar entonces lo deja abierto, en vez de cerrarlo.
class _Submenu extends StatefulWidget {
  final String texto;
  final List<Widget> hijos;
  const _Submenu(this.texto, this.hijos);
  @override
  State<_Submenu> createState() => _SubmenuState();
}

class _SubmenuState extends State<_Submenu> {
  final _menu = MenuController();
  @override
  Widget build(BuildContext context) =>
      Stack(fit: StackFit.passthrough, children: [
        SubmenuButton(
            controller: _menu,
            menuChildren: widget.hijos,
            child: Text(widget.texto)),
        Positioned.fill(
            child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                excludeFromSemantics: true,
                onTap: _menu.open)),
      ]);
}

/// La fila de botones. En una pantalla estrecha se desliza.
class Barra extends StatelessWidget {
  final List<Widget> hijos;
  const Barra(this.hijos, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 44,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final h in hijos) Center(child: h),
        ]),
      );
}

class Boton extends StatelessWidget {
  final String ayuda;
  final IconData? icono;

  /// En vez de un icono: la N de negrita, el signo de euro…
  final String? letra;
  final TextStyle? estilo;
  final bool activo;
  final VoidCallback? alTocar;
  const Boton(this.ayuda, this.alTocar,
      {super.key, this.icono, this.letra, this.estilo, this.activo = false});
  @override
  Widget build(BuildContext context) => IconButton(
      tooltip: ayuda,
      isSelected: activo,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
          backgroundColor: activo ? AppColors.lineStrong : null,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
      onPressed: alTocar,
      icon: letra == null
          ? IconoLili(icono!, size: 19)
          : SizedBox(
              height: 20,
              child: Center(
                  widthFactor: 1,
                  child: Text(letra!,
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(fontSize: 16).merge(estilo)))));
}

/// Los cuatro botones de la letra, iguales en los tres editores.
List<Widget> botonesLetra(
        {required Letra letra, required ValueChanged<Letra>? alCambiar}) =>
    [
      Boton(
          'Negrita',
          alCambiar == null
              ? null
              : () =>
                  alCambiar(letra.con(negrita: letra.esNegrita ? null : true)),
          letra: 'N',
          activo: letra.esNegrita,
          estilo: const TextStyle(fontWeight: FontWeight.w800)),
      Boton(
          'Cursiva',
          alCambiar == null
              ? null
              : () => alCambiar(letra.con(cursiva: !letra.cursiva)),
          letra: 'K',
          activo: letra.cursiva,
          estilo: const TextStyle(fontStyle: FontStyle.italic)),
      Boton(
          'Subrayado',
          alCambiar == null
              ? null
              : () => alCambiar(letra.con(subrayado: !letra.subrayado)),
          letra: 'S',
          activo: letra.subrayado,
          estilo: const TextStyle(decoration: TextDecoration.underline)),
      Boton(
          'Tachado',
          alCambiar == null
              ? null
              : () => alCambiar(letra.con(tachado: !letra.tachado)),
          letra: 'T',
          activo: letra.tachado,
          estilo: const TextStyle(decoration: TextDecoration.lineThrough)),
    ];

class RayaBarra extends StatelessWidget {
  const RayaBarra({super.key});
  @override
  Widget build(BuildContext context) => Container(
      width: 1,
      height: 22,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      color: AppColors.lineStrong);
}

/// Un botón que despliega una lista corta.
class Desplegable<T> extends StatelessWidget {
  final String ayuda;
  final Widget hijo;
  final List<(T, String)> opciones;
  final T? actual;
  final ValueChanged<T>? alElegir;
  final Widget Function(T, String)? pinta;
  const Desplegable(this.ayuda, this.hijo, this.opciones, this.alElegir,
      {super.key, this.actual, this.pinta});
  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
      tooltip: ayuda,
      enabled: alElegir != null,
      initialValue: actual,
      constraints: const BoxConstraints(maxHeight: 460, minWidth: 120),
      onSelected: alElegir,
      itemBuilder: (_) => [
            for (final (v, t) in opciones)
              PopupMenuItem(
                  value: v, height: 40, child: pinta?.call(v, t) ?? Text(t))
          ],
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            hijo,
            const SizedBox(width: 2),
            const IconoLili(Icons.expand_more, size: 13),
          ])));
}

class SelectorFamilia extends StatelessWidget {
  final String? familia;
  final ValueChanged<String>? alElegir;
  const SelectorFamilia(this.familia, this.alElegir, {super.key});
  @override
  Widget build(BuildContext context) {
    final f = familiaDe(familia);
    // Una letra que no tenemos conserva su nombre: volverá igual al archivo.
    final ajena = familia != null && f.archivo != familia;
    return Desplegable<String>(
        'Tipo de letra',
        ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 110),
            child: Text(ajena ? familia! : f.nombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textScaler: TextScaler.noScaling)),
        [for (final x in familias) (x.archivo, x.nombre)],
        alElegir,
        actual: f.archivo,
        pinta: (v, t) => Text(t,
            style: TextStyle(fontFamily: Letras.enPantalla(v), fontSize: 16)));
  }
}

class SelectorCuerpo extends StatelessWidget {
  final double cuerpo;
  final ValueChanged<double>? alElegir;
  const SelectorCuerpo(this.cuerpo, this.alElegir, {super.key});
  static const cuerpos = [
    8,
    9,
    10,
    11,
    12,
    14,
    16,
    18,
    20,
    24,
    28,
    32,
    36,
    40,
    48,
    54,
    60,
    72,
    96
  ];
  @override
  Widget build(BuildContext context) => Desplegable<double>(
      'Tamaño de letra',
      Text(cuerpo == cuerpo.roundToDouble() ? '${cuerpo.toInt()}' : '$cuerpo',
          textScaler: TextScaler.noScaling),
      [for (final c in cuerpos) (c.toDouble(), '$c')],
      alElegir,
      actual: cuerpo);
}

/// Un color, o ninguno (`null`).
class SelectorColor extends StatelessWidget {
  final String ayuda, ninguno;
  final IconData? icono;
  final String? letra;
  final int? color;
  final ValueChanged<int?>? alElegir;
  const SelectorColor(this.ayuda, this.color, this.alElegir,
      {super.key, this.icono, this.letra, this.ninguno = 'Automático'});

  @override
  Widget build(BuildContext context) => IconButton(
      tooltip: ayuda,
      visualDensity: VisualDensity.compact,
      onPressed: alElegir == null
          ? null
          : () async {
              final r =
                  await elegirColor(context, ayuda, color, ninguno: ninguno);
              if (r != null) alElegir!(r.$1);
            },
      icon: SizedBox(
          width: 22,
          height: 24,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            letra == null
                ? IconoLili(icono!, size: 17)
                : Text(letra!,
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(
                        fontSize: 15,
                        height: 1.1,
                        fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Container(
                height: 3.5,
                decoration: BoxDecoration(
                    color: color == null ? null : colorDe(color!),
                    border: color == null
                        ? Border.all(color: AppColors.muted, width: .8)
                        : null)),
          ])));
}

/// `null`: no ha elegido. `(null,)`: ha elegido ninguno.
Future<(int?,)?> elegirColor(BuildContext context, String titulo, int? actual,
    {String? ninguno = 'Automático'}) {
  final c = TextEditingController(text: actual == null ? '' : hex(actual));
  return showDialog<(int?,)>(
      context: context,
      builder: (ctx) => AlertDialog(
              title: Text(titulo),
              content: SizedBox(
                  width: 300,
                  child: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final x in coloresPaleta)
                        Semantics(
                          button: true,
                          label: 'Color ${hex(x)}',
                          selected: x == actual,
                          child: InkWell(
                              onTap: () => Navigator.pop(ctx, (x,)),
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                      color: colorDe(x),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                          color: x == actual
                                              ? AppColors.text
                                              : AppColors.lineStrong,
                                          width: x == actual ? 3 : 1)))),
                        ),
                    ]),
                    const SizedBox(height: 14),
                    TextField(
                        controller: c,
                        maxLength: 6,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                              RegExp('[0-9a-fA-F]'))
                        ],
                        decoration: const InputDecoration(
                            labelText: 'Otro color',
                            prefixText: '#',
                            hintText: '1565C0',
                            counterText: ''),
                        onSubmitted: (t) {
                          if (deHex(t) case final x?) Navigator.pop(ctx, (x,));
                        }),
                  ]))),
              actions: [
                if (ninguno != null)
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, (null,)),
                      child: Text(ninguno)),
                FilledButton(
                    onPressed: () {
                      if (deHex(c.text) case final x?) {
                        Navigator.pop(ctx, (x,));
                      } else {
                        Navigator.pop(ctx);
                      }
                    },
                    child: const Text('Aceptar')),
              ]));
}

/// Un formulario corto: devuelve lo escrito en cada campo, o `null` si se cancela.
Future<List<String>?> pedirVarios(BuildContext context, String titulo,
    List<(String etiqueta, String inicial)> campos,
    {String boton = 'Aceptar', String? nota, int lineas = 1}) {
  final c = [for (final (_, i) in campos) TextEditingController(text: i)];
  return showDialog<List<String>>(
      context: context,
      builder: (ctx) {
        void acepta() => Navigator.pop(ctx, [for (final x in c) x.text]);
        return AlertDialog(
            title: Text(titulo),
            content: SizedBox(
                width: 400,
                child: SingleChildScrollView(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      if (nota != null)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(nota,
                                style: TextStyle(color: AppColors.muted))),
                      for (final (i, (e, _)) in campos.indexed)
                        Padding(
                            padding: const EdgeInsets.only(top: 6, bottom: 6),
                            child: TextField(
                                controller: c[i],
                                autofocus: i == 0,
                                minLines: 1,
                                maxLines: lineas,
                                decoration: InputDecoration(labelText: e),
                                onSubmitted:
                                    lineas > 1 ? null : (_) => acepta())),
                    ]))),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar')),
              FilledButton(onPressed: acepta, child: Text(boton)),
            ]);
      });
}
