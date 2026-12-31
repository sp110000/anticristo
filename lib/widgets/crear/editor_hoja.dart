// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/crear/editor_hoja.dart
//
// La cuadrícula: se toca una celda y se escribe arriba, como en cualquier hoja.
// Solo se dibujan las filas que se ven.

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_colors.dart';
import '../../services/crear/formula.dart';
import '../../services/crear/hoja.dart';
import '../icono_lili.dart';

class EditorHoja extends StatefulWidget {
  final Hoja hoja;

  /// `null` mientras escribe el modelo.
  final ValueChanged<Hoja>? alCambiar;
  const EditorHoja({super.key, required this.hoja, this.alCambiar});

  @override
  State<EditorHoja> createState() => _EditorHojaState();
}

class _EditorHojaState extends State<EditorHoja> {
  static const _alto = 36.0, _margen = 44.0;
  final _barra = TextEditingController();
  final _foco = FocusNode();
  final _lado = ScrollController(), _abajo = ScrollController();
  int _f = 0, _c = 0;
  Hoja get _hoja => widget.hoja;
  bool get _edita => widget.alCambiar != null;
  late List<double> _anchos = _mide();

  @override
  void initState() {
    super.initState();
    _barra.text = _hoja.celdas[0][0];
  }

  @override
  void didUpdateWidget(EditorHoja o) {
    super.didUpdateWidget(o);
    if (o.hoja == _hoja) return;
    _f = math.min(_f, _hoja.filas - 1);
    _c = math.min(_c, _hoja.columnas - 1);
    _anchos = _mide();
    final t = _hoja.celdas[_f][_c];
    if (_barra.text != t) _barra.text = t;
  }

  @override
  void dispose() {
    _barra.dispose();
    _foco.dispose();
    _lado.dispose();
    _abajo.dispose();
    super.dispose();
  }

  List<double> _mide() => [
        for (var c = 0; c < _hoja.columnas; c++)
          ([
                        for (var f = 0; f < math.min(_hoja.filas, 200); f++)
                          _hoja.visto(f, c).length
                      ].reduce(math.max) *
                      8.0 +
                  24)
              .clamp(76.0, 280.0)
      ];

  void _escribe() {
    if (_edita && _barra.text.trim() != _hoja.celdas[_f][_c]) {
      widget.alCambiar!(_hoja.escribe(_f, _c, _barra.text));
    }
  }

  void _elige(int f, int c, {bool teclado = false}) {
    // Escribiendo una fórmula, tocar una celda pone su nombre.
    final t = _barra.text;
    if (!teclado &&
        _edita &&
        _foco.hasFocus &&
        t.startsWith('=') &&
        RegExp(r'[=+\-*/^&(;:<>,]\s*$').hasMatch(t)) {
      _barra.text = '$t${letraColumna(c)}${f + 1}';
      _barra.selection = TextSelection.collapsed(offset: _barra.text.length);
      _foco.requestFocus();
      return;
    }
    final otraVez = f == _f && c == _c;
    _escribe();
    if (f >= _hoja.filas || f < 0 || c < 0 || c >= _hoja.columnas) return;
    setState(() {
      _f = f;
      _c = c;
    });
    _barra.text = _hoja.celdas[f][c];
    _barra.selection =
        TextSelection(baseOffset: 0, extentOffset: _barra.text.length);
    // En un teléfono, que el teclado no salte con solo mirar una celda.
    final movil = defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    if (_edita && (teclado || !movil || otraVez)) _foco.requestFocus();
    if (teclado) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _alaVista());
    }
  }

  void _alaVista() {
    if (!mounted || !_abajo.hasClients || !_lado.hasClients) return;
    void lleva(ScrollController s, double a, double b) {
      final p = s.position;
      if (a < p.pixels) s.jumpTo(math.max(0, a));
      if (b > p.pixels + p.viewportDimension) {
        s.jumpTo(math.min(p.maxScrollExtent, b - p.viewportDimension));
      }
    }

    lleva(_abajo, _f * _alto, (_f + 1) * _alto);
    final x = _margen + _anchos.take(_c).fold(0.0, (a, b) => a + b);
    lleva(_lado, x - _margen, x + _anchos[_c]);
  }

  void _con(Hoja Function(Hoja) f) {
    _escribe();
    // Lo recién escrito llega con el siguiente dibujo.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _edita) widget.alCambiar!(f(_hoja));
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    final raya = BorderSide(color: AppColors.line);
    Widget cabeza(String t, double ancho, bool activa) => Container(
        width: ancho,
        height: _alto - 8,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: activa ? AppColors.lineStrong : AppColors.surface2,
            border: Border(right: raya, bottom: raya)),
        child: Text(t,
            style: TextStyle(
                fontSize: 12,
                color: activa ? AppColors.text : AppColors.muted)));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_edita)
        Row(children: [
          SizedBox(
              width: 48,
              child: Text('${letraColumna(_c)}${_f + 1}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: AppColors.muted, fontWeight: FontWeight.w600))),
          Expanded(
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                    _elige(_f + 1, _c, teclado: true),
                const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                    _elige(_f - 1, _c, teclado: true),
                const SingleActivator(LogicalKeyboardKey.tab): () =>
                    _elige(_f, _c + 1, teclado: true),
                const SingleActivator(LogicalKeyboardKey.tab, shift: true):
                    () => _elige(_f, _c - 1, teclado: true),
                const SingleActivator(LogicalKeyboardKey.escape): () =>
                    _barra.text = _hoja.celdas[_f][_c],
              },
              child: TextField(
                  controller: _barra,
                  focusNode: _foco,
                  autocorrect: false,
                  decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Escribe un valor o una fórmula: =SUMA(B2:B9)',
                      suffixIcon: IconButton(
                          tooltip: 'Escribir en la celda',
                          onPressed: () => _elige(_f + 1, _c, teclado: true),
                          icon: const IconoLili(Icons.check_circle_outline,
                              size: 18))),
                  // Pulsar fuera no pierde lo escrito.
                  onTapOutside: (_) {},
                  onSubmitted: (_) => _elige(_f + 1, _c, teclado: true)),
            ),
          ),
          PopupMenuButton<Hoja Function(Hoja)>(
            tooltip: 'Filas y columnas',
            icon: const IconoLili(Icons.more_horiz),
            onSelected: _con,
            itemBuilder: (_) => [
              PopupMenuItem(
                  value: (h) => h.conFila(_f + 1),
                  child: const Text('Añadir fila debajo')),
              PopupMenuItem(
                  value: (h) => h.conColumna(_c + 1),
                  child: const Text('Añadir columna a la derecha')),
              PopupMenuItem(
                  value: (h) => h.copiaAbajo(_f, _c),
                  child: const Text('Copiar celda hacia abajo')),
              PopupMenuItem(
                  value: (h) => h.sinFila(_f),
                  child: const Text('Borrar esta fila')),
              PopupMenuItem(
                  value: (h) => h.sinColumna(_c),
                  child: const Text('Borrar esta columna')),
            ],
          ),
        ]),
      if (_edita) const SizedBox(height: 8),
      Expanded(
        child: DecoratedBox(
          decoration: BoxDecoration(border: Border.all(color: AppColors.line)),
          child: Scrollbar(
            controller: _lado,
            child: SingleChildScrollView(
              controller: _lado,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: _margen + _anchos.fold(0.0, (a, b) => a + b),
                child: Column(children: [
                  Row(children: [
                    cabeza('', _margen, false),
                    for (var c = 0; c < _hoja.columnas; c++)
                      cabeza(letraColumna(c), _anchos[c], c == _c),
                  ]),
                  Expanded(
                    child: ListView.builder(
                      controller: _abajo,
                      itemExtent: _alto,
                      itemCount: _hoja.filas,
                      itemBuilder: (_, f) => Row(children: [
                        SizedBox(
                            height: _alto,
                            child: cabeza('${f + 1}', _margen, f == _f)),
                        for (var c = 0; c < _hoja.columnas; c++)
                          _celda(f, c, raya),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    ]);
  }

  Widget _celda(int f, int c, BorderSide raya) {
    final t = _hoja.visto(f, c), v = _hoja.valor(f, c);
    final elegida = _edita && f == _f && c == _c;
    return Semantics(
      button: _edita,
      selected: elegida,
      label: '${letraColumna(c)}${f + 1}: ${t.isEmpty ? 'vacía' : t}',
      excludeSemantics: true,
      onTap: _edita ? () => _elige(f, c) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _edita ? () => _elige(f, c) : null,
        child: Container(
          width: _anchos[c],
          height: _alto,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: v is double && f > 0
              ? Alignment.centerRight
              : Alignment.centerLeft,
          decoration: BoxDecoration(
              color: f == 0 ? AppColors.surface2 : null,
              border: elegida
                  ? Border.all(color: AppColors.text, width: 2)
                  : Border(right: raya, bottom: raya)),
          child: Text(t,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textScaler:
                  MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: f == 0 ? FontWeight.w600 : null,
                  color: v is ErrorHoja ? AppColors.danger : AppColors.text)),
        ),
      ),
    );
  }
}
