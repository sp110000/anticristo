// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/crear/escritura.dart
//
// El teclado de un texto que dibujamos nosotros. Debajo del cursor va una casilla
// invisible con el párrafo en el que se está: así funcionan los acentos, el dictado, las
// sugerencias y los teclados de cualquier idioma, y lo que cambia pasa a la [Edicion].

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/crear/edicion.dart';
import '../../services/crear/estilo.dart';
import '../../services/crear/maqueta.dart';
import '../../services/crear/parrafo.dart';

/// Lo copiado con su formato. Vale mientras el portapapeles siga teniendo su texto.
class Portapapeles {
  static List<Parrafo> _parrafos = const [];
  static String _texto = '';

  static void pon(Edicion e) {
    if (e.vacia) return;
    _parrafos = e.fragmento;
    _texto = e.textoElegido;
    unawaited(Clipboard.setData(ClipboardData(text: _texto)));
  }

  /// [solo]: sin formato.
  static Future<Edicion?> pega(Edicion Function() e,
      {bool solo = false}) async {
    String? t;
    try {
      t = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      // El navegador puede no dejar leerlo: queda lo copiado aquí.
    }
    final suyo = _parrafos.isNotEmpty &&
        (t == null || t.replaceAll('\r\n', '\n') == _texto);
    if (suyo && !solo) return e().pega(_parrafos);
    final x = t ?? _texto;
    return x.isEmpty ? null : e().pegaTexto(x);
  }
}

class CampoEscritura extends StatefulWidget {
  final Edicion edicion;
  final Maqueta maqueta;
  final FocusNode foco;
  final String nombre;

  /// [tecleo]: lo que se escribe seguido se deshace de una vez.
  final void Function(Edicion e, {bool tecleo}) alCambiar;

  /// Teclas de quien lo usa, antes que las de aquí.
  final bool Function(KeyEvent e, {required bool ctrl, required bool may})?
      tecla;
  const CampoEscritura(
      {super.key,
      required this.edicion,
      required this.maqueta,
      required this.foco,
      required this.alCambiar,
      this.nombre = 'Texto',
      this.tecla});
  @override
  State<CampoEscritura> createState() => _CampoEscrituraState();
}

class _CampoEscrituraState extends State<CampoEscritura> {
  /// Delante del texto: al borrarlo se sabe que se ha pulsado borrar al principio.
  static const _cero = '\u200B', _varios = '\uFFFC';
  late final _c = TextEditingController.fromValue(_valor())..addListener(_oye);
  bool _poniendo = false;

  /// La vertical por la que se sube y se baja.
  double? _x;
  Edicion get _e => widget.edicion;

  /// ¿Cabe lo elegido en la casilla? Si no, va una señal en su lugar.
  bool get _local =>
      _e.a.mismo(_e.b) &&
      (_e.a.enCelda || _e.parrafo.tipo.conTexto || _e.vacia);
  String get _texto =>
      _e.cursor.enCelda || _e.parrafo.tipo.conTexto ? _e.rico.texto : '';

  TextEditingValue _valor() => _local
      ? TextEditingValue(
          text: '$_cero$_texto',
          selection: TextSelection(
              baseOffset: 1 + math.min(_e.ancla.i, _texto.length),
              extentOffset: 1 + math.min(_e.cursor.i, _texto.length)))
      : const TextEditingValue(
          text: '$_cero$_varios',
          selection: TextSelection(baseOffset: 1, extentOffset: 2));

  @override
  void didUpdateWidget(CampoEscritura oldWidget) {
    super.didUpdateWidget(oldWidget);
    final v = _valor();
    // Lo que ya coincide no se toca: cortaría un acento a medio escribir.
    if (v.text == _c.text && v.selection == _c.selection) return;
    _poniendo = true;
    _c.value = v;
    _poniendo = false;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _da(Edicion e, {bool tecleo = false}) {
    _x = null;
    widget.alCambiar(e, tecleo: tecleo);
  }

  void _oye() {
    if (_poniendo) return;
    final v = _c.value;
    if (!_local) {
      final t = v.text.replaceAll(RegExp('[$_cero$_varios]'), '');
      if (v.text == '$_cero$_varios') return;
      return _da(_escribe(_e.borra(), t), tecleo: true);
    }
    final viejo = _texto;
    final con = v.text.startsWith(_cero);
    final nuevo = v.text.replaceAll(_cero, '');
    if (nuevo == viejo) {
      if (!con) return _da(_e.va(_e.cursor.en(0)).atras());
      if (!v.selection.isValid) return;
      final a = math.max(0, v.selection.baseOffset - 1),
          b = math.max(0, v.selection.extentOffset - 1);
      if (a != _e.ancla.i || b != _e.cursor.i) {
        if (viejo.isNotEmpty) _da(_e.elige(_e.cursor.en(a), _e.cursor.en(b)));
      }
      return;
    }
    // Qué trozo ha cambiado, contando con dónde ha quedado el cursor.
    final fin = (v.selection.isValid
            ? v.selection.extentOffset - (con ? 1 : 0)
            : nuevo.length)
        .clamp(0, nuevo.length);
    var cola = nuevo.length - fin;
    if (cola > viejo.length || !viejo.endsWith(nuevo.substring(fin))) {
      cola = 0;
      while (cola < viejo.length &&
          cola < nuevo.length &&
          viejo[viejo.length - 1 - cola] == nuevo[nuevo.length - 1 - cola]) {
        cola++;
      }
    }
    var a = 0;
    final x = viejo.length - cola, y = nuevo.length - cola;
    while (a < x && a < y && viejo[a] == nuevo[a]) {
      a++;
    }
    final puesto = nuevo.substring(a, y);
    // Escribir encima de lo elegido conserva la letra que se haya pedido.
    final base = a == x && _e.vacia && a == _e.cursor.i
        ? _e
        : _e.elige(_e.cursor.en(a), _e.cursor.en(x));
    _da(puesto.isEmpty ? base.borra() : _escribe(base, puesto),
        tecleo: !puesto.contains('\n'));
  }

  Edicion _escribe(Edicion e, String t) {
    for (final (i, l) in t.split('\n').indexed) {
      if (i > 0) e = e.parte();
      if (l.isNotEmpty) e = e.escribe(l);
    }
    return e;
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent ev) {
    if (ev is KeyUpEvent) return KeyEventResult.ignored;
    final h = HardwareKeyboard.instance, k = ev.logicalKey;
    final ctrl = h.isControlPressed || h.isMetaPressed, may = h.isShiftPressed;
    if (_c.value.composing.isValid &&
        !_c.value.composing.isCollapsed &&
        !ctrl) {
      return KeyEventResult.ignored;
    }
    if (widget.tecla?.call(ev, ctrl: ctrl, may: may) ?? false) {
      return KeyEventResult.handled;
    }
    bool va(Sitio s) {
      _da(_e.va(s, extiende: may));
      return true;
    }

    bool vertical(bool abajo, [int veces = 1]) {
      final x = _x ?? widget.maqueta.cursor(_e.cursor).$2;
      var s = _e.cursor;
      for (var i = 0; i < veces; i++) {
        final n = widget.maqueta.vecino(s, abajo, x);
        if (n == null) {
          s = i > 0
              ? s
              : abajo
                  ? s.en(1 << 30)
                  : s.en(0);
          break;
        }
        s = n;
      }
      va(s);
      _x = x;
      return true;
    }

    bool da(Edicion e) {
      _da(e);
      return true;
    }

    bool marca(Letra Function(Letra, bool) f, bool Function(Letra) ya) =>
        da(_e.conLetra((l) => f(l, !ya(_e.letra))));

    final si = switch (k) {
      LogicalKeyboardKey.arrowLeft => va(!_e.vacia && !may
          ? _e.a
          : ctrl
              ? _e.palabra(_e.cursor, -1)
              : _e.anterior(_e.cursor)),
      LogicalKeyboardKey.arrowRight => va(!_e.vacia && !may
          ? _e.b
          : ctrl
              ? _e.palabra(_e.cursor, 1)
              : _e.siguiente(_e.cursor)),
      LogicalKeyboardKey.arrowUp => vertical(false),
      LogicalKeyboardKey.arrowDown => vertical(true),
      LogicalKeyboardKey.pageUp => vertical(false, 25),
      LogicalKeyboardKey.pageDown => vertical(true, 25),
      LogicalKeyboardKey.home => va(ctrl
          ? _e.principioDe(0)
          : _e.cursor
              .en(widget.maqueta.renglonDe(_e.cursor)?.linea.desde ?? 0)),
      LogicalKeyboardKey.end =>
        va(ctrl ? _e.finDe(_e.parrafos.length - 1) : _e.cursor.en(_finLinea())),
      LogicalKeyboardKey.backspace when ctrl =>
        da(_e.atras(palabraEntera: true)),
      LogicalKeyboardKey.backspace
          when !_local ||
              _e.cursor.i == 0 ||
              !_e.parrafo.tipo.conTexto && !_e.cursor.enCelda =>
        da(_e.atras()),
      LogicalKeyboardKey.delete => da(_e.adelante(palabraEntera: ctrl)),
      LogicalKeyboardKey.tab when _e.cursor.enCelda => _tabCelda(may),
      LogicalKeyboardKey.tab when _e.parrafo.tipo.esLista =>
        da(_e.conParrafo((p) => p.con(nivel: p.nivel + (may ? -1 : 1)))),
      LogicalKeyboardKey.tab when !may => da(_e.escribe('\t')),
      LogicalKeyboardKey.enter ||
      LogicalKeyboardKey.numpadEnter when may =>
        da(_e.escribe('\n')),
      LogicalKeyboardKey.enter when ctrl =>
        da(_e.inserta(const Parrafo.vacio(TipoParrafo.salto))),
      LogicalKeyboardKey.keyA when ctrl => da(_e.todo),
      LogicalKeyboardKey.keyC when ctrl => _copia(false),
      LogicalKeyboardKey.keyX when ctrl => _copia(true),
      LogicalKeyboardKey.keyV when ctrl => _pega(may),
      LogicalKeyboardKey.keyB when ctrl =>
        marca((l, s) => l.con(negrita: s), (l) => l.esNegrita),
      LogicalKeyboardKey.keyI when ctrl =>
        marca((l, s) => l.con(cursiva: s), (l) => l.cursiva),
      LogicalKeyboardKey.keyU when ctrl =>
        marca((l, s) => l.con(subrayado: s), (l) => l.subrayado),
      _ => false
    };
    return si ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  int _finLinea() {
    final r = widget.maqueta.renglonDe(_e.cursor);
    if (r == null) return 1;
    // En una línea que sigue en la siguiente, delante del espacio.
    final t = _texto;
    return r.linea.hasta < t.length &&
            r.linea.hasta > r.linea.desde &&
            t[r.linea.hasta - 1] == ' '
        ? r.linea.hasta - 1
        : r.linea.hasta;
  }

  bool _tabCelda(bool atras) {
    final s = _e.cursor, t = _e.parrafo.tabla!;
    if (atras) {
      final n = s.c > 0
          ? Sitio(s.p, 0, s.f, s.c - 1)
          : Sitio(s.p, 0, s.f - 1, 1 << 30);
      if (s.c > 0 || s.f > 0) _da(_e.va(n));
    } else if (s.c + 1 < t.filas[s.f].length) {
      _da(_e.va(Sitio(s.p, 0, s.f, s.c + 1)));
    } else {
      // En la última celda, otra fila.
      final e = s.f + 1 < t.filas.length
          ? _e
          : _e.conTabla((t) => t.ponFila(t.filas.length));
      _da(e.va(Sitio(s.p, 0, s.f + 1, 0)));
    }
    return true;
  }

  bool _copia(bool corta) {
    Portapapeles.pon(_e);
    if (corta) _da(_e.borra());
    return true;
  }

  bool _pega(bool solo) {
    unawaited(Portapapeles.pega(() => _e, solo: solo).then((e) {
      if (e != null && mounted) _da(e);
    }));
    return true;
  }

  @override
  Widget build(BuildContext context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _tecla,
        child: ClipRect(
          child: OverflowBox(
            maxWidth: 4000,
            maxHeight: 40,
            alignment: Alignment.topLeft,
            child: Opacity(
              opacity: 0,
              // Sin esto, con lector de pantalla no hay dónde escribir.
              alwaysIncludeSemantics: true,
              child: TextField(
                  key: const ValueKey('escritura'),
                  controller: _c,
                  focusNode: widget.foco,
                  maxLines: null,
                  showCursor: false,
                  enableInteractiveSelection: false,
                  scrollPhysics: const NeverScrollableScrollPhysics(),
                  // Tan pequeña que el cursor de verdad queda debajo del que se dibuja. Sin
                  // la separación entre letras del tema: con ella el ancho saldría negativo.
                  style: const TextStyle(
                      fontSize: .1, height: 1, letterSpacing: 0),
                  decoration: InputDecoration(
                      isCollapsed: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      semanticCounterText: widget.nombre),
                  onTapOutside: (_) {}),
            ),
          ),
        ),
      );
}

/// El cursor que parpadea.
class Parpadeo extends ChangeNotifier {
  Timer? _t;
  bool visible = true;
  void empieza() {
    visible = true;
    _t?.cancel();
    _t = Timer.periodic(const Duration(milliseconds: 530), (_) {
      visible = !visible;
      notifyListeners();
    });
    notifyListeners();
  }

  void para() {
    _t?.cancel();
    _t = null;
    visible = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }
}
