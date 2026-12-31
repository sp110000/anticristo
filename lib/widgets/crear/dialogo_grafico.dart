// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/crear/dialogo_grafico.dart
//
// Hacer o cambiar un gráfico viendo cómo queda. En una hoja los datos salen de sus celdas;
// en un documento o una diapositiva se escriben aquí.

import 'package:flutter/material.dart';

import '../../app_colors.dart';
import '../../services/crear/grafico.dart';
import '../../services/crear/hoja.dart';
import 'barra.dart';
import 'lienzo_pantalla.dart';

class _Dialogo extends StatefulWidget {
  final Grafico grafico;
  final GraficoHoja? enHoja;
  final Hoja? hoja;
  const _Dialogo(this.grafico, {this.enHoja, this.hoja});
  @override
  State<_Dialogo> createState() => _DialogoState();
}

class _DialogoState extends State<_Dialogo> {
  late Grafico _g = widget.grafico;
  late GraficoHoja? _h = widget.enHoja;
  late final _titulo = TextEditingController(text: _g.titulo);
  late final _ejeX = TextEditingController(text: _g.ejeX);
  late final _ejeY = TextEditingController(text: _g.ejeY);
  late final _zona = TextEditingController(text: _h?.datos.texto ?? '');
  late final _tabla =
      TextEditingController(text: _g.tabla.map((f) => f.join('; ')).join('\n'));

  @override
  void dispose() {
    for (final c in [_titulo, _ejeX, _ejeY, _zona, _tabla]) {
      c.dispose();
    }
    super.dispose();
  }

  Grafico get _visto {
    final h = _h;
    return h == null ? _g : widget.hoja!.graficoDe(h.con(estilo: _g));
  }

  void _pon(Grafico g) => setState(() => _g = g);

  @override
  Widget build(BuildContext context) {
    final v = _visto;
    Widget campo(
            TextEditingController c, String e, Grafico Function(String) f) =>
        Padding(
            padding: const EdgeInsets.only(top: 10),
            child: TextField(
                controller: c,
                decoration: InputDecoration(labelText: e, isDense: true),
                onChanged: (t) => _pon(f(t))));
    Widget marca(String t, bool v, ValueChanged<bool> f) => CheckboxListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(t),
        value: v,
        onChanged: (x) => setState(() => f(x!)));
    return AlertDialog(
        title: const Text('Gráfico'),
        content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  Container(
                      height: 240,
                      decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: AppColors.line)),
                      child: ClipRect(
                          child: CustomPaint(
                              painter: Dibujo((l, s) =>
                                  v.dibuja(l, 0, 0, s.width, s.height))))),
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final t in TipoGrafico.values)
                      ChoiceChip(
                          label: Text(t.nombre),
                          selected: _g.tipo == t,
                          onSelected: (_) => _pon(_g.con(tipo: t))),
                  ]),
                  campo(_titulo, 'Título', (t) => _g.con(titulo: t)),
                  if (_h case final h?) ...[
                    Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: TextField(
                            controller: _zona,
                            decoration: InputDecoration(
                                labelText: 'Datos',
                                hintText: 'A1:C9',
                                isDense: true,
                                errorText: Zona.lee(_zona.text) == null
                                    ? 'Escribe un rango, como A1:C9'
                                    : null),
                            onChanged: (t) => setState(() {
                                  if (Zona.lee(t) case final z?) {
                                    _h = h.con(datos: z);
                                  }
                                }))),
                    marca('La primera fila son los nombres', h.cabecera,
                        (x) => _h = h.con(cabecera: x)),
                    marca('La primera columna son las categorías', h.categorias,
                        (x) => _h = h.con(categorias: x)),
                    marca('Los datos van en filas', h.enFilas,
                        (x) => _h = h.con(enFilas: x)),
                  ] else
                    Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: TextField(
                            controller: _tabla,
                            minLines: 4,
                            maxLines: 10,
                            style: const TextStyle(
                                fontFamily: 'JetBrainsMono', fontSize: 13),
                            decoration: const InputDecoration(
                                labelText: 'Datos',
                                helperText:
                                    'Una línea por categoría, separado por «;». La primera, los nombres de las series.',
                                helperMaxLines: 3),
                            onChanged: (t) => _pon(_g.conTabla([
                                  for (final f in t.split('\n'))
                                    if (f.trim().isNotEmpty)
                                      [
                                        for (final c
                                            in f.split(RegExp('[;\t]')))
                                          c.trim()
                                      ]
                                ])))),
                  if (!_g.tipo.redondo) ...[
                    campo(
                        _ejeX,
                        _g.tipo.tumbado
                            ? 'Nombre del eje de categorías'
                            : 'Nombre del eje horizontal',
                        (t) => _g.con(ejeX: t)),
                    campo(
                        _ejeY,
                        _g.tipo.tumbado
                            ? 'Nombre del eje de valores'
                            : 'Nombre del eje vertical',
                        (t) => _g.con(ejeY: t)),
                  ],
                  marca('Leyenda', _g.leyenda, (x) => _g = _g.con(leyenda: x)),
                  marca('Poner los valores', _g.valores,
                      (x) => _g = _g.con(valores: x)),
                  if (!_g.tipo.redondo)
                    Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final (i, s) in v.series.indexed.take(8))
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              SelectorColor(
                                  'Color de ${s.nombre}', v.colorDe(i), (c) {
                                final n = [
                                  for (var j = 0; j < v.series.length; j++)
                                    Serie(
                                        v.series[j].nombre,
                                        _h == null
                                            ? _g.series[j].valores
                                            : const [],
                                        j == i ? c : v.series[j].color)
                                ];
                                _pon(_g.con(series: n));
                              }, icono: Icons.palette_outlined),
                              Text(s.nombre,
                                  style: const TextStyle(fontSize: 13)),
                              const SizedBox(width: 10),
                            ]),
                        ]),
                ]))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () =>
                  Navigator.pop(context, (_g, _h?.con(estilo: _g))),
              child: const Text('Aceptar')),
        ]);
  }
}

Future<Grafico?> editarGrafico(BuildContext context, Grafico g) async =>
    (await showDialog<(Grafico, GraficoHoja?)>(
            context: context, builder: (_) => _Dialogo(g)))
        ?.$1;

Future<GraficoHoja?> editarGraficoHoja(
        BuildContext context, Hoja h, GraficoHoja g) async =>
    (await showDialog<(Grafico, GraficoHoja?)>(
            context: context,
            builder: (_) => _Dialogo(g.estilo, enHoja: g, hoja: h)))
        ?.$2;
