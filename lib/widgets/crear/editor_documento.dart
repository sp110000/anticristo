// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/crear/editor_documento.dart
//
// El documento se escribe sobre la página. Cada párrafo es una casilla sin borde;
// Intro empieza otro. La negrita se ve al escribirla.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/crear/documento.dart';
import '../icono_lili.dart';
import '../pedir_texto.dart';

const _tinta = Color(0xFF111111);

TextStyle _letra(TipoParrafo t) => switch (t) {
      TipoParrafo.titulo => const TextStyle(
          color: _tinta,
          fontSize: 28,
          height: 1.25,
          fontWeight: FontWeight.w700),
      TipoParrafo.apartado => const TextStyle(
          color: _tinta,
          fontSize: 20,
          height: 1.3,
          fontWeight: FontWeight.w700),
      TipoParrafo.subapartado => const TextStyle(
          color: _tinta,
          fontSize: 17,
          height: 1.3,
          fontWeight: FontWeight.w700),
      _ => const TextStyle(color: _tinta, fontSize: 16, height: 1.5),
    };

TextSpan _pinta(String s, TextStyle estilo, {required bool marcas}) =>
    TextSpan(style: estilo, children: [
      for (final t in Parrafo.trozos(s, marcas: marcas))
        TextSpan(
            text: t.t,
            style: TextStyle(
                color: t.marca ? const Color(0xFFB0B0B0) : null,
                fontWeight: t.negrita ? FontWeight.w700 : null,
                fontStyle: t.cursiva ? FontStyle.italic : null)),
    ]);

/// Enseña la negrita y la cursiva mientras se escribe, con sus asteriscos en gris.
class _ConLetra extends TextEditingController {
  _ConLetra(String t) : super(text: t);
  @override
  TextSpan buildTextSpan(
          {required BuildContext context,
          TextStyle? style,
          required bool withComposing}) =>
      _pinta(text, style ?? const TextStyle(), marcas: true);
}

class _Bloque {
  TipoParrafo tipo;
  final List<List<String>> filas;
  final _ConLetra texto;
  final foco = FocusNode();
  final clave = UniqueKey();
  _Bloque(Parrafo p)
      : tipo = p.tipo,
        filas = p.filas,
        texto = _ConLetra(p.texto);
  Parrafo get parrafo => Parrafo(tipo, texto.text, filas);
  void cierra() {
    texto.dispose();
    foco.dispose();
  }
}

class EditorDocumento extends StatefulWidget {
  final Documento documento;

  /// `null` mientras escribe el modelo.
  final ValueChanged<Documento>? alCambiar;
  const EditorDocumento({super.key, required this.documento, this.alCambiar});

  @override
  State<EditorDocumento> createState() => _EditorDocumentoState();
}

class _EditorDocumentoState extends State<EditorDocumento> {
  late var _bloques = [for (final p in widget.documento.parrafos) _Bloque(p)];
  late Documento _mio = widget.documento;
  int _i = 0;
  bool get _edita => widget.alCambiar != null;

  @override
  void didUpdateWidget(EditorDocumento o) {
    super.didUpdateWidget(o);
    // Lo que no ha escrito esta pantalla: el modelo, deshacer o un archivo abierto.
    if (identical(widget.documento, _mio)) return;
    for (final b in _bloques) {
      // Aún puede estar dibujado en este cuadro.
      WidgetsBinding.instance.addPostFrameCallback((_) => b.cierra());
    }
    _mio = widget.documento;
    _bloques = [for (final p in _mio.parrafos) _Bloque(p)];
    _i = _i.clamp(0, _bloques.length - 1);
  }

  @override
  void dispose() {
    for (final b in _bloques) {
      b.cierra();
    }
    super.dispose();
  }

  void _avisa() {
    _mio = widget.documento.conParrafos([for (final b in _bloques) b.parrafo]);
    widget.alCambiar!(_mio);
  }

  void _escrito(int i, String t) {
    if (t.contains('\n')) {
      final partes = t.split('\n');
      final b = _bloques[i];
      b.texto.text = partes.first;
      // Intro en un punto vacío termina la lista.
      final lista = b.tipo == TipoParrafo.punto || b.tipo == TipoParrafo.numero;
      if (lista && partes.every((p) => p.isEmpty)) {
        setState(() => b.tipo = TipoParrafo.texto);
        return _avisa();
      }
      final nuevos = [
        for (final p in partes.skip(1))
          _Bloque(Parrafo(lista ? b.tipo : TipoParrafo.texto, p))
      ];
      setState(() => _bloques.insertAll(i + 1, nuevos));
      _al(i + nuevos.length, principio: true);
    }
    _avisa();
  }

  void _al(int i, {bool principio = false}) {
    setState(() => _i = i);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || i >= _bloques.length) return;
      final b = _bloques[i];
      b.foco.requestFocus();
      b.texto.selection =
          TextSelection.collapsed(offset: principio ? 0 : b.texto.text.length);
    });
  }

  void _marca(String m) {
    final b = _bloques[_i];
    if (b.tipo == TipoParrafo.tabla) return;
    final t = b.texto.text;
    final s = b.texto.selection.isValid
        ? b.texto.selection
        : TextSelection(baseOffset: 0, extentOffset: t.length);
    final q = s.textInside(t);
    if (q.trim().isEmpty) return;
    final pone = q.startsWith(m) && q.endsWith(m) && q.length > 2 * m.length
        ? q.substring(m.length, q.length - m.length)
        : '$m${q.trim()}$m${q.endsWith(' ') ? ' ' : ''}';
    b.texto.value = TextEditingValue(
        text: s.textBefore(t) + pone + s.textAfter(t),
        selection: TextSelection(
            baseOffset: s.start, extentOffset: s.start + pone.length));
    b.foco.requestFocus();
    setState(() {});
    _avisa();
  }

  void _quita(int i) {
    if (_bloques.length == 1) return;
    final b = _bloques[i];
    setState(() => _bloques.removeAt(i));
    WidgetsBinding.instance.addPostFrameCallback((_) => b.cierra());
    _al(i == 0 ? 0 : i - 1);
    _avisa();
  }

  void _mueve(int cuanto) {
    final a = _i + cuanto;
    if (a < 0 || a >= _bloques.length) return;
    setState(() {
      _bloques.insert(a, _bloques.removeAt(_i));
      _i = a;
    });
    _avisa();
  }

  void _pon(TipoParrafo t) {
    final b = _bloques[_i];
    if (t == TipoParrafo.tabla || b.tipo == TipoParrafo.tabla) {
      final nuevo = _Bloque(t == TipoParrafo.tabla
          ? Parrafo(t, '', [
              for (var f = 0; f < 3; f++) ['', '', '']
            ])
          : Parrafo(t, ''));
      setState(() => _bloques.insert(_i + 1, nuevo));
      _i++;
      if (t != TipoParrafo.tabla) _al(_i);
    } else {
      setState(() => b.tipo = t);
      b.foco.requestFocus();
    }
    _avisa();
  }

  Widget _barra() => Wrap(
          spacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PopupMenuButton<TipoParrafo>(
              tooltip: 'Tipo de párrafo',
              onSelected: _pon,
              itemBuilder: (_) => [
                for (final t in TipoParrafo.values)
                  PopupMenuItem(value: t, child: Text(t.nombre))
              ],
              child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(_bloques[_i].tipo.nombre),
                    const SizedBox(width: 4),
                    const IconoLili(Icons.expand_more, size: 16),
                  ])),
            ),
            IconButton(
                tooltip: 'Negrita',
                onPressed: () => _marca('**'),
                icon: const Text('N',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            IconButton(
                tooltip: 'Cursiva',
                onPressed: () => _marca('*'),
                icon: const Text('K',
                    style:
                        TextStyle(fontStyle: FontStyle.italic, fontSize: 16))),
            IconButton(
                tooltip: 'Subir párrafo',
                onPressed: _i == 0 ? null : () => _mueve(-1),
                icon: const IconoLili(Icons.arrow_upward_rounded, size: 18)),
            IconButton(
                tooltip: 'Bajar párrafo',
                onPressed: _i == _bloques.length - 1 ? null : () => _mueve(1),
                icon: const IconoLili(Icons.arrow_downward_rounded, size: 18)),
            IconButton(
                tooltip: 'Borrar párrafo',
                onPressed: _bloques.length == 1 ? null : () => _quita(_i),
                icon: const IconoLili(Icons.delete_outline_rounded, size: 18)),
          ]);

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_edita) _barra(),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: ColoredBox(
              color: Colors.white,
              child: LayoutBuilder(
                builder: (_, c) => ListView.builder(
                  padding: EdgeInsets.symmetric(
                      horizontal: c.maxWidth > 640 ? 64 : 20,
                      vertical: c.maxWidth > 640 ? 48 : 24),
                  itemCount: _bloques.length,
                  itemBuilder: (_, i) =>
                      KeyedSubtree(key: _bloques[i].clave, child: _bloque(i)),
                ),
              ),
            ),
          ),
        ),
      ]);

  Widget _bloque(int i) {
    final b = _bloques[i];
    if (b.tipo == TipoParrafo.tabla) return _tabla(i);
    var numero = 1;
    for (var j = i - 1; j >= 0 && _bloques[j].tipo == TipoParrafo.numero; j--) {
      numero++;
    }
    final lista = b.tipo == TipoParrafo.punto || b.tipo == TipoParrafo.numero;
    final estilo = _letra(b.tipo);
    return Padding(
      padding: EdgeInsets.only(
          top: b.tipo == TipoParrafo.apartado ||
                  b.tipo == TipoParrafo.subapartado
              ? 14
              : 0,
          bottom: lista ? 2 : 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (lista)
          SizedBox(
              width: 30,
              child: Text(b.tipo == TipoParrafo.numero ? '$numero.' : '•',
                  style: estilo)),
        Expanded(
          child: !_edita
              ? Text.rich(_pinta(b.texto.text, estilo, marcas: false))
              : CallbackShortcuts(
                  bindings: {
                    // Borrar en un párrafo vacío lo quita, como en cualquier editor.
                    if (b.texto.text.isEmpty)
                      const SingleActivator(LogicalKeyboardKey.backspace): () =>
                          _quita(i),
                    for (final (k, m) in const [
                      (LogicalKeyboardKey.keyB, '**'),
                      (LogicalKeyboardKey.keyI, '*')
                    ]) ...{
                      SingleActivator(k, control: true): () => _marca(m),
                      SingleActivator(k, meta: true): () => _marca(m),
                    }
                  },
                  child: TextField(
                      controller: b.texto,
                      focusNode: b.foco,
                      maxLines: null,
                      cursorColor: _tinta,
                      style: estilo,
                      decoration: InputDecoration(
                          isCollapsed: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          hintText: i == _i || _bloques.length < 3
                              ? b.tipo.nombre
                              : null,
                          hintStyle:
                              estilo.copyWith(color: const Color(0xFF9A9A9A))),
                      onTap: () => setState(() => _i = i),
                      onChanged: (t) => _escrito(i, t)),
                ),
        ),
      ]),
    );
  }

  Widget _tabla(int i) {
    final b = _bloques[i];
    final n = b.filas.fold(1, (m, f) => f.length > m ? f.length : m);
    for (final f in b.filas) {
      while (f.length < n) {
        f.add('');
      }
    }
    void cambia(VoidCallback f) {
      setState(() {
        _i = i;
        f();
      });
      _avisa();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Table(
            border: TableBorder.all(color: const Color(0xFFBBBBBB)),
            children: [
              for (final (f, fila) in b.filas.indexed)
                TableRow(children: [
                  for (var c = 0; c < n; c++)
                    InkWell(
                      onTap: !_edita
                          ? null
                          : () async {
                              final t = await pedirTexto(context,
                                  titulo: 'Celda',
                                  pista: 'Texto',
                                  boton: 'Poner',
                                  inicial: fila[c],
                                  vacio: true);
                              if (t != null && mounted) {
                                cambia(() => fila[c] = t);
                              }
                            },
                      child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text.rich(_pinta(
                              fila[c].isEmpty ? ' ' : fila[c],
                              _letra(TipoParrafo.texto).copyWith(
                                  fontSize: 15,
                                  fontWeight: f == 0 ? FontWeight.w700 : null),
                              marcas: false))),
                    ),
                ]),
            ]),
        if (_edita)
          Theme(
            data: ThemeData(
                textButtonTheme: TextButtonThemeData(
                    style: TextButton.styleFrom(foregroundColor: _tinta))),
            child: Wrap(children: [
              TextButton(
                  onPressed: () => cambia(
                      () => b.filas.add(List.filled(n, '', growable: true))),
                  child: const Text('+ Fila')),
              TextButton(
                  onPressed: n > 9
                      ? null
                      : () => cambia(() {
                            for (final f in b.filas) {
                              f.add('');
                            }
                          }),
                  child: const Text('+ Columna')),
              if (b.filas.length > 1)
                TextButton(
                    onPressed: () => cambia(b.filas.removeLast),
                    child: const Text('− Fila')),
              TextButton(
                  onPressed: () => _quita(i),
                  child: const Text('Borrar tabla')),
            ]),
          ),
      ]),
    );
  }
}
