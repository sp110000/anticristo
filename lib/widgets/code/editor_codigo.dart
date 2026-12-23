// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/code/editor_codigo.dart
//
// Editor de código: resaltado, números de línea, búsqueda y sangría. Un
// TextField normal, para que funcione igual con teclado físico y virtual.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_colors.dart';
import '../code_block.dart';

const estiloCodigo = TextStyle(
    fontFamily: 'JetBrainsMono',
    fontSize: 13,
    height: 1.5,
    color: Color(0xFF262626));
const _altoLinea = 13 * 1.5;

class ControladorCodigo extends TextEditingController {
  ControladorCodigo({super.text, this.lenguaje});
  String? lenguaje;
  String? _texto;
  List<TextSpan> _spans = const [];

  @override
  TextSpan buildTextSpan(
      {required BuildContext context,
      TextStyle? style,
      required bool withComposing}) {
    // Volver a colorear archivos enormes en cada pulsación no compensa.
    if (text.length > 60000) return TextSpan(style: style, text: text);
    if (_texto != text) {
      _texto = text;
      _spans = resaltar(text, lenguaje);
    }
    return TextSpan(style: style, children: _spans);
  }
}

class EditorCodigo extends StatefulWidget {
  final String ruta;
  final String texto;
  final bool soloLectura;
  final ValueChanged<String> alCambiar;

  /// Pide un cambio sobre las líneas seleccionadas (desde, hasta).
  final void Function(int desde, int hasta) alPedir;

  /// Línea (base 1) que hay que mostrar; se atiende una vez por [salto].
  final int? linea;
  final int salto;
  const EditorCodigo(
      {super.key,
      required this.ruta,
      required this.texto,
      required this.soloLectura,
      required this.alCambiar,
      required this.alPedir,
      this.linea,
      this.salto = 0});

  @override
  State<EditorCodigo> createState() => _EditorCodigoState();
}

class _EditorCodigoState extends State<EditorCodigo> {
  late final _c = ControladorCodigo(
      text: widget.texto, lenguaje: widget.ruta.split('.').last);
  final _foco = FocusNode();
  final _v = ScrollController(), _h = ScrollController();
  final _buscar = TextEditingController();
  bool _buscando = false;
  int _saltoVisto = 0;

  @override
  void initState() {
    super.initState();
    _c.addListener(_cambio);
    _saltar();
  }

  @override
  void didUpdateWidget(EditorCodigo old) {
    super.didUpdateWidget(old);
    // El agente, deshacer o rechazar un fragmento cambian el texto por fuera.
    if (widget.texto != _c.text) {
      final n = math.min(_c.selection.baseOffset, widget.texto.length);
      _c.value = TextEditingValue(
          text: widget.texto, selection: TextSelection.collapsed(offset: math.max(0, n)));
    }
    _saltar();
  }

  @override
  void dispose() {
    _c.dispose();
    _foco.dispose();
    _v.dispose();
    _h.dispose();
    _buscar.dispose();
    super.dispose();
  }

  void _cambio() {
    if (_c.text != widget.texto && !widget.soloLectura) {
      widget.alCambiar(_c.text);
    }
    if (mounted) setState(() {});
  }

  void _saltar() {
    final l = widget.linea;
    if (l == null || widget.salto == _saltoVisto) return;
    _saltoVisto = widget.salto;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final lineas = _c.text.split('\n');
      final i = (l - 1).clamp(0, lineas.length - 1);
      var ini = 0;
      for (var k = 0; k < i; k++) {
        ini += lineas[k].length + 1;
      }
      _c.selection =
          TextSelection(baseOffset: ini, extentOffset: ini + lineas[i].length);
      _mostrarLinea(i);
    });
  }

  void _mostrarLinea(int i) {
    if (!_v.hasClients) return;
    _v.jumpTo((i * _altoLinea - _v.position.viewportDimension / 3)
        .clamp(0, _v.position.maxScrollExtent));
  }

  void _siguiente() {
    final q = _buscar.text.toLowerCase();
    if (q.isEmpty) return;
    final t = _c.text.toLowerCase();
    var i = t.indexOf(q, math.max(0, _c.selection.end));
    if (i < 0) i = t.indexOf(q);
    if (i < 0) return;
    _c.selection = TextSelection(baseOffset: i, extentOffset: i + q.length);
    _mostrarLinea('\n'.allMatches(_c.text.substring(0, i)).length);
  }

  void _tabulador() {
    if (widget.soloLectura) return;
    final s = _c.selection;
    if (!s.isValid) return;
    _c.value = TextEditingValue(
        text: _c.text.replaceRange(s.start, s.end, '  '),
        selection: TextSelection.collapsed(offset: s.start + 2));
  }

  @override
  Widget build(BuildContext context) {
    final lineas = '\n'.allMatches(_c.text).length + 1;
    final sel = _c.selection;
    final hay = sel.isValid && !sel.isCollapsed;
    int linea(int o) => '\n'.allMatches(_c.text.substring(0, o)).length + 1;
    return Column(children: [
      if (_buscando)
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _buscar,
                autofocus: true,
                style: estiloCodigo,
                decoration: const InputDecoration(
                    hintText: 'Buscar en el archivo', border: InputBorder.none),
                onSubmitted: (_) => _siguiente(),
              ),
            ),
            IconButton(
                tooltip: 'Siguiente',
                onPressed: _siguiente,
                icon: const Icon(Icons.arrow_downward, size: 18)),
            IconButton(
                tooltip: 'Cerrar búsqueda',
                onPressed: () => setState(() => _buscando = false),
                icon: const Icon(Icons.close, size: 18)),
          ]),
        ),
      Expanded(
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.tab): _tabulador,
            const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
                setState(() => _buscando = true),
            const SingleActivator(LogicalKeyboardKey.keyF, meta: true): () =>
                setState(() => _buscando = true),
          },
          child: LayoutBuilder(
            builder: (context, box) => Scrollbar(
              controller: _v,
              child: SingleChildScrollView(
                controller: _v,
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 24 + lineas.toString().length * 8.0,
                    padding: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
                    child: ExcludeSemantics(
                      child: Text(
                        [for (var i = 1; i <= lineas; i++) '$i'].join('\n'),
                        textAlign: TextAlign.right,
                        strutStyle: StrutStyle.fromTextStyle(estiloCodigo,
                            forceStrutHeight: true),
                        style: estiloCodigo.copyWith(color: AppColors.placeholder),
                      ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: _h,
                      scrollDirection: Axis.horizontal,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                            minWidth: math.max(0, box.maxWidth - 60),
                            minHeight: box.maxHeight),
                        child: IntrinsicWidth(
                          child: TextField(
                            controller: _c,
                            focusNode: _foco,
                            readOnly: widget.soloLectura,
                            maxLines: null,
                            autocorrect: false,
                            enableSuggestions: false,
                            smartQuotesType: SmartQuotesType.disabled,
                            smartDashesType: SmartDashesType.disabled,
                            keyboardType: TextInputType.multiline,
                            style: estiloCodigo,
                            strutStyle: StrutStyle.fromTextStyle(estiloCodigo,
                                forceStrutHeight: true),
                            cursorColor: AppColors.orange,
                            decoration: const InputDecoration(
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                filled: false,
                                isDense: true,
                                contentPadding:
                                    EdgeInsets.fromLTRB(4, 8, 24, 8)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
      Container(
        height: 34,
        color: AppColors.surface,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          IconButton(
              tooltip: 'Buscar en el archivo',
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => _buscando = !_buscando),
              icon: const Icon(Icons.search, size: 18)),
          Expanded(
            child: Text(
                widget.soloLectura
                    ? 'Solo lectura'
                    : sel.isValid
                        ? 'Línea ${linea(sel.extentOffset.clamp(0, _c.text.length))}'
                        : '$lineas líneas',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ),
          if (hay)
            TextButton(
                onPressed: () => widget.alPedir(linea(sel.start), linea(sel.end)),
                child: const Text('Pedir cambio en la selección')),
        ]),
      ),
    ]);
  }
}
