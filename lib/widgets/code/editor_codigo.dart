// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/code/editor_codigo.dart
//
// Editor de código: resaltado, números de línea, búsqueda y sangría. Un
// TextField normal, para que funcione igual con teclado físico y virtual.

import 'dart:convert';
import '../../services/code/simbolos_stub.dart'
    if (dart.library.io) '../../services/code/simbolos_io.dart'
    if (dart.library.js_interop) '../../services/code/simbolos_web.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_colors.dart';
import '../code_block.dart';

TextStyle get estiloCodigo => TextStyle(
    fontFamily: 'JetBrainsMono',
    fontSize: 13,
    height: 1.5,
    color: AppColors.text);
const _altoLinea = 13 * 1.5;

class ControladorCodigo extends TextEditingController {
  ControladorCodigo({super.text, this.lenguaje});
  String? lenguaje;
  String? _texto;
  bool? _oscuro;
  List<TextSpan> _spans = const [];

  @override
  TextSpan buildTextSpan(
      {required BuildContext context,
      TextStyle? style,
      required bool withComposing}) {
    // Volver a colorear archivos enormes en cada pulsación no compensa.
    if (text.length > 60000) return TextSpan(style: style, text: text);
    if (_texto != text || _oscuro != AppColors.oscuro) {
      _texto = text;
      _oscuro = AppColors.oscuro;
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

  /// Pide al modelo que escriba en el cursor. Devuelve lo insertado.
  final Future<(int, int)?> Function(int cursor)? alEscribir;

  /// Ir a donde se define la palabra del cursor (F12).
  final void Function(String nombre)? alDefinir;
  final void Function(String nombre, int linea, int columna)? alDefinirEn;

  /// Líneas (base 0) que difieren del proyecto guardado.
  final Set<int> cambiadas;

  /// Aviso junto al número de línea, p. ej. que el agente no toca el archivo.
  final String? nota;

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
      this.alEscribir,
      this.alDefinir,
      this.alDefinirEn,
      this.cambiadas = const {},
      this.nota,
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

  bool _analizando = false;

  Future<void> _mapa() async {
    final original = _c.text;
    final ruta = widget.ruta;
    setState(() => _analizando = true);
    try {
      final datos = jsonDecode(await sintaxis(ruta, original)) as Map;
      if (!mounted || ruta != widget.ruta || original != _c.text) return;
      final errores = datos['items'] as List;
      final entradas = [...errores, ...datos['symbols'] as List];
      final lugar = await showModalBottomSheet<(int, int)>(
        context: context,
        showDragHandle: true,
        backgroundColor: AppColors.surface,
        builder: (ctx) => SafeArea(child: Column(children: [
          ListTile(
            title: const Text('Mapa del archivo'),
            subtitle: Text('$motorSintaxis · Diagnósticos: ${errores.length}'),
          ),
          if (entradas.isEmpty) const ListTile(title: Text('Sin símbolos ni errores detectados')),
          Expanded(child: ListView.builder(
            itemCount: entradas.length,
            itemBuilder: (context, i) {
              final item = entradas[i];
              final inicio = (item['selectionRange'] ?? item['range'])['start'];
              final fila = inicio['line'] as int;
              final col = inicio['character'] as int;
              final error = i < errores.length;
              return ListTile(
                leading: Icon(error ? Icons.error_outline : Icons.code,
                  color: error ? AppColors.danger : Theme.of(context).colorScheme.primary),
                title: Text((item['message'] ?? item['name']) as String,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Text('${fila + 1}:${col + 1}'),
                onTap: () => Navigator.pop(ctx, (fila, col)),
              );
            },
          )),
        ])),
      );
      if (lugar == null || !mounted || ruta != widget.ruta || original != _c.text) return;
      final lineas = original.split('\n');
      final (fila, col) = lugar;
      if (fila >= lineas.length) return;
      final offset = lineas.take(fila).fold<int>(0, (n, s) => n + s.length + 1);
      _c.selection = TextSelection.collapsed(offset: offset + math.min(col, lineas[fila].length));
      _foco.requestFocus();
      _mostrarLinea(fila);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No se pudo analizar este archivo. Puedes seguir usando la búsqueda.')));
      }
    } finally {
      if (mounted) setState(() => _analizando = false);
    }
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

  void _definicion() {
    final s = _c.selection;
    if (!s.isValid) return;
    for (final m in RegExp(r'[\p{L}\p{N}_$]+', unicode: true).allMatches(_c.text)) {
      if (m.start <= s.extentOffset && m.end >= s.extentOffset) {
        final resolver = widget.alDefinirEn;
        if (resolver == null) return widget.alDefinir?.call(m[0]!);
        final inicio = _c.text.substring(0, m.start);
        return resolver(m[0]!, '\n'.allMatches(inicio).length + 1, m.start - inicio.lastIndexOf('\n'));
      }
      if (m.start > s.extentOffset) return;
    }
  }

  Future<void> _escribirAqui() async {
    final f = widget.alEscribir;
    if (f == null) return;
    final s = _c.selection;
    final r = await f(s.isValid ? s.extentOffset : _c.text.length);
    if (r == null || !mounted) return;
    // Seleccionado: con una tecla se borra y con una flecha se acepta.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || r.$2 > _c.text.length) return;
      _foco.requestFocus();
      _c.selection = TextSelection(baseOffset: r.$1, extentOffset: r.$2);
      _mostrarLinea('\n'.allMatches(_c.text.substring(0, r.$1)).length);
    });
  }

  void _tabulador() {
    if (widget.soloLectura) return;
    final s = _c.selection;
    if (!s.isValid) return;
    _c.value = TextEditingValue(
        text: _c.text.replaceRange(s.start, s.end, '  '),
        selection: TextSelection.collapsed(offset: s.start + 2));
  }

  /// Números de línea; los de las líneas cambiadas van resaltados.
  List<TextSpan> _numeros(int n) {
    const marca = TextStyle(color: AppColors.orange, fontWeight: FontWeight.w700);
    final out = <TextSpan>[];
    final tramo = StringBuffer();
    var marcado = false;
    for (var i = 0; i < n; i++) {
      final m = widget.cambiadas.contains(i);
      if (m != marcado && tramo.isNotEmpty) {
        out.add(TextSpan(text: '$tramo', style: marcado ? marca : null));
        tramo.clear();
      }
      marcado = m;
      tramo.write('${i + 1}${i == n - 1 ? '' : '\n'}');
    }
    out.add(TextSpan(text: '$tramo', style: marcado ? marca : null));
    return out;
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
            const SingleActivator(LogicalKeyboardKey.space, control: true): _escribirAqui,
            const SingleActivator(LogicalKeyboardKey.f12): _definicion,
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
                      child: Text.rich(
                        TextSpan(children: _numeros(lineas)),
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
        decoration: BoxDecoration(color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.line))),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          IconButton(
              tooltip: 'Buscar en el archivo',
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => _buscando = !_buscando),
              icon: Icon(Icons.search, size: 18, color: _buscando ? AppColors.teal : AppColors.textMuted)),
          Expanded(
            child: Text(
                (widget.soloLectura
                    ? 'Solo lectura'
                    : sel.isValid
                        ? 'Línea ${linea(sel.extentOffset.clamp(0, _c.text.length))}'
                        : '$lineas líneas') +
                    (widget.nota == null ? '' : ' · ${widget.nota}'),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ),
          if (!hay && admiteSintaxis(widget.ruta) && _c.text.length <= 500000)
            IconButton(
              tooltip: 'Símbolos y diagnósticos',
              visualDensity: VisualDensity.compact,
              onPressed: _analizando ? null : _mapa,
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: _analizando
                    ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.account_tree_outlined, size: 18),
              ),
            ),
          if (!hay && widget.alEscribir != null)
            TextButton.icon(
                onPressed: _escribirAqui,
                icon: const Icon(Icons.edit_note, size: 18),
                label: const Text('Escribir aquí')),
          if (hay)
            TextButton(
                onPressed: () => widget.alPedir(linea(sel.start), linea(sel.end)),
                child: const Text('Pedir cambio en la selección')),
        ]),
      ),
    ]);
  }
}
