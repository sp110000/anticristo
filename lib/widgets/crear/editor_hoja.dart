// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/crear/editor_hoja.dart
//
// La cuadrícula. Se dibuja entera en un lienzo, solo lo que se ve: con miles de filas va
// igual de rápido. Se escribe en la barra de arriba, que tiene el foco mientras se está en
// una celda; por eso funcionan los acentos y cualquier teclado.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_colors.dart';
import '../../services/crear/estilo.dart';
import '../../services/crear/formato_numero.dart';
import '../../services/crear/formula.dart';
import '../../services/crear/funciones.dart';
import '../../services/crear/grafico.dart';
import '../../services/crear/hoja.dart';
import '../../services/crear/libro.dart';
import '../../services/crear/lienzo.dart';
import '../../services/crear/pinta_hoja.dart';
import '../icono_lili.dart';
import '../pedir_texto.dart';
import 'barra.dart';
import 'dialogo_grafico.dart';
import 'lienzo_pantalla.dart';

const _raya = PintaHoja.raya, _marca = 0x257DE0;

enum _Arrastre {
  nada,
  celdas,
  columnas,
  filas,
  ancho,
  alto,
  relleno,
  grafico,
  tamano,
  formula
}

class EditorHoja extends StatefulWidget {
  final Libro libro;

  /// `null` mientras escribe el modelo.
  final ValueChanged<Libro>? alCambiar;
  final VoidCallback? deshacer, rehacer;
  const EditorHoja(
      {super.key,
      required this.libro,
      this.alCambiar,
      this.deshacer,
      this.rehacer});

  Hoja get hoja => libro.hoja;
  @override
  State<EditorHoja> createState() => EditorHojaState();
}

class EditorHojaState extends State<EditorHoja> {
  static const _cabeza = 26.0;

  double _altoVista = 600;

  /// Lo que ocupan los números de fila: más cuanto más abajo.
  double get _margen {
    final n = '${_y.en((_dy + _altoVista) / _zoom) + 1}'.length;
    return 44.0 + math.max(0, n - 4) * 8;
  }

  final _barra = TextEditingController();
  final _foco = FocusNode(debugLabel: 'celda');
  final _lado = ScrollController(), _abajo = ScrollController();
  final _lienzo = GlobalKey();

  /// La celda activa y el otro extremo de lo elegido.
  int _f = 0, _c = 0, _f2 = 0, _c2 = 0;

  /// Se ha tecleado algo que aún no está en la hoja.
  bool _sucio = false;

  /// Las flechas se mueven por el texto y no por la hoja.
  bool _dentro = false;
  double _zoom = 1;
  int? _grafico;
  Recorte? _copiado;
  String? _textoCopiado;
  Sitios get _x => _hoja.sitiosColumnas;
  Sitios get _y => _hoja.sitiosFilas;

  /// Hasta dónde deja mover la barra, en puntos de la hoja. Crece al acercarse: con
  /// un millón de filas desde el principio, un dedo de barra serían miles.
  double _finX = 0, _finY = 0;

  Libro get _libro => widget.libro;
  Hoja get _hoja => widget.hoja;
  bool get _edita => widget.alCambiar != null;

  Zona get seleccion {
    var z = Zona.entre(_f, _c, _f2, _c2);
    for (var otra = true; otra;) {
      otra = false;
      for (final u in _hoja.uniones) {
        if (u.toca(z) && z.con(u) != z) {
          z = z.con(u);
          otra = true;
        }
      }
    }
    return z;
  }

  /// Lo elegido; de unas columnas o filas enteras, la parte con datos.
  Zona get _enHoja => _hoja.enUso(seleccion);

  @override
  void initState() {
    super.initState();
    _crece();
    _lado.addListener(_alMover);
    _abajo.addListener(_alMover);
    _barra.text = _hoja.texto(0, 0);
  }

  @override
  void didUpdateWidget(EditorHoja oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.libro, widget.libro)) return;
    if (oldWidget.libro.actual != _libro.actual) _grafico = null;
    if ((_grafico ?? -1) >= _hoja.graficos.length) _grafico = null;
    _crece();
    if (!_sucio) _lee();
  }

  static const _masAlla = 3000.0;

  /// La hoja llega hasta lo escrito, lo elegido y lo que se ve, y un trozo más.
  void _crece() {
    final u = _hoja.usada, z = Zona.entre(_f, _c, _f2, _c2);
    double fin(
            Sitios s, int? dato, int sel, bool entera, double vista) =>
        math.min(
            s.total,
            _masAlla +
                math.max(vista / _zoom,
                    math.max(s.fin(dato ?? 0), entera ? 0 : s.fin(sel))));
    _finY = fin(_y, u?.f2, z.f2, z.deColumnas, _dy);
    _finX = fin(_x, u?.c2, z.c2, z.deFilas, _dx);
  }

  void _alMover() {
    bool cerca(ScrollController s, double fin, double total) =>
        s.hasClients &&
        fin < total &&
        s.position.hasContentDimensions &&
        s.offset > s.position.maxScrollExtent - 800;
    final x = cerca(_lado, _finX, _x.total), y = cerca(_abajo, _finY, _y.total);
    if (!x && !y) return;
    // Cuanto más lejos, más de golpe: llegar abajo del todo no es eterno.
    double mas(double v, double total) =>
        math.min(total, v + math.max(_masAlla, v / 2));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        if (x) _finX = mas(_finX, _x.total);
        if (y) _finY = mas(_finY, _y.total);
      });
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void dispose() {
    _barra.dispose();
    _foco.dispose();
    _lado.dispose();
    _abajo.dispose();
    super.dispose();
  }

  // ─────────────────────────────── Cambios ───────────────────────────────

  void _lee() {
    final t = _hoja.texto(_f, _c);
    if (_barra.text != t || !_sucio) {
      _barra.value = TextEditingValue(
          text: t,
          selection: TextSelection(baseOffset: 0, extentOffset: t.length));
    }
    _sucio = _dentro = false;
  }

  void _pon(Hoja h) => widget.alCambiar?.call(_libro.conHoja(h));

  /// Lo tecleado en la celda pasa a la hoja. Devuelve la hoja con ello.
  Libro _conLoEscrito() {
    if (!_edita || !_sucio) return _libro;
    _sucio = _dentro = false;
    final t = Hoja.limpia(_barra.text);
    if (t == _hoja.texto(_f, _c)) return _libro;
    var h = _hoja.escribe(_f, _c, t);
    // Escrito con su moneda o su fecha en una celda que tenía otro formato: manda lo escrito.
    final u = leerNumero(t)?.unidad ?? '';
    final f = h.formato(_f, _c);
    if (f.numero.isNotEmpty &&
        f.numero != '@' &&
        (u.isNotEmpty && !f.numero.contains(u) ||
            leerFecha(t) != null && !esFormatoFecha(f.numero))) {
      h = h.formatea(Zona.celda(_f, _c), (x) => x.con(numero: ''));
    }
    return _libro.conHoja(h);
  }

  void guardaCelda() {
    final l = _conLoEscrito();
    if (!identical(l, _libro)) widget.alCambiar!(l);
  }

  /// Cambia la hoja contando con lo que se estuviera escribiendo.
  void _con(Hoja Function(Hoja) f) {
    if (!_edita) return;
    final l = _conLoEscrito();
    final h = f(l.hoja);
    if (!identical(h, _hoja)) widget.alCambiar!(l.conHoja(h));
  }

  void _conLibro(Libro Function(Libro) f) {
    if (!_edita) return;
    final l = _conLoEscrito(), n = f(l);
    if (!identical(n, _libro)) widget.alCambiar!(n);
  }

  void _formatea(FormatoCelda Function(FormatoCelda) f) =>
      _con((h) => h.formatea(seleccion, f));

  // ─────────────────────────────── Moverse ───────────────────────────────

  static bool get _tactil =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  void _va(int f, int c, {bool extiende = false, bool foco = true}) {
    guardaCelda();
    f = f.clamp(0, maxFilasHoja - 1);
    c = c.clamp(0, maxColumnasHoja - 1);
    setState(() {
      _grafico = null;
      if (extiende) {
        _f2 = f;
        _c2 = c;
      } else {
        _f = _f2 = f;
        _c = _c2 = c;
      }
      _crece();
    });
    // Lo recién escrito llega con el siguiente dibujo.
    if (!extiende) {
      _lee();
      // En un teléfono, que el teclado no salte con solo mirar una celda.
      if (foco && _edita && (!_tactil || _foco.hasFocus)) _foco.requestFocus();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _alaVista(f, c));
  }

  void _alaVista(int f, int c) {
    if (!mounted || !_abajo.hasClients || !_lado.hasClients) return;
    void lleva(ScrollController s, double a, double b, double tapado) {
      final p = s.position;
      if (a - tapado < p.pixels) {
        s.jumpTo(math.max(0, a - tapado));
      } else if (b > p.pixels + p.viewportDimension) {
        s.jumpTo(math.min(p.maxScrollExtent, b - p.viewportDimension));
      }
    }

    final h = _hoja;
    if (f >= h.filasFijas) {
      lleva(_abajo, _y.inicio(f) * _zoom, _y.fin(f) * _zoom + _cabeza + 6,
          _y.inicio(h.filasFijas) * _zoom);
    }
    if (c >= h.columnasFijas) {
      lleva(_lado, _x.inicio(c) * _zoom, _x.fin(c) * _zoom + _margen + 6,
          _x.inicio(h.columnasFijas) * _zoom);
    }
  }

  /// Una celda más allá, saltando las escondidas y las unidas.
  void _paso(int df, int dc, {bool extiende = false, bool salta = false}) {
    var f = extiende ? _f2 : _f, c = extiende ? _c2 : _c;
    final u = extiende ? null : _hoja.unionDe(f, c);
    if (u != null) {
      if (df > 0) f = u.f2;
      if (dc > 0) c = u.c2;
    }
    bool llena(int f, int c) => _hoja.texto(f, c).isNotEmpty;
    var nf = df == 0 ? f : _y.otra(f, df), nc = dc == 0 ? c : _x.otra(c, dc);
    if (salta && (nf != f || nc != c)) {
      // Hasta el borde del bloque, como con Ctrl en cualquier hoja.
      if (llena(f, c) && llena(nf, nc)) {
        while (true) {
          final sf = df == 0 ? nf : _y.otra(nf, df),
              sc = dc == 0 ? nc : _x.otra(nc, dc);
          if (sf == nf && sc == nc || !llena(sf, sc)) break;
          nf = sf;
          nc = sc;
        }
      } else if (df != 0) {
        nf = _hoja.celdas.cercana(f, c, df) ?? (df > 0 ? maxFilasHoja - 1 : 0);
        if (!_y.visible(nf)) nf = _y.otra(nf, df);
      } else {
        final fila = _hoja.celdas.fila(f);
        nc = dc > 0
            ? fila.entre(c + 1, maxColumnasHoja - 1).firstOrNull?.$1 ??
                maxColumnasHoja - 1
            : math.max(0, fila.anterior(c));
        if (!_x.visible(nc)) nc = _x.otra(nc, dc);
      }
    }
    if (!extiende) {
      if (_hoja.unionDe(nf, nc) case final z?) {
        nf = z.f1;
        nc = z.c1;
      }
    }
    _va(nf, nc, extiende: extiende);
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final t = HardwareKeyboard.instance;
    final ctrl = t.isControlPressed || t.isMetaPressed, may = t.isShiftPressed;
    final k = e.logicalKey;
    bool hecho(VoidCallback f) {
      f();
      return true;
    }

    final cambia = _edita && !_dentro;
    final si = switch (k) {
      LogicalKeyboardKey.arrowDown =>
        hecho(() => _paso(1, 0, extiende: may, salta: ctrl)),
      LogicalKeyboardKey.arrowUp =>
        hecho(() => _paso(-1, 0, extiende: may, salta: ctrl)),
      LogicalKeyboardKey.arrowRight when !_dentro =>
        hecho(() => _paso(0, 1, extiende: may, salta: ctrl)),
      LogicalKeyboardKey.arrowLeft when !_dentro =>
        hecho(() => _paso(0, -1, extiende: may, salta: ctrl)),
      LogicalKeyboardKey.tab => hecho(() => _paso(0, may ? -1 : 1)),
      LogicalKeyboardKey.enter ||
      LogicalKeyboardKey.numpadEnter when may =>
        hecho(() => _paso(-1, 0)),
      LogicalKeyboardKey.pageDown => hecho(() => _va(_f + 20, _c)),
      LogicalKeyboardKey.pageUp => hecho(() => _va(_f - 20, _c)),
      LogicalKeyboardKey.home when !_dentro =>
        hecho(() => _va(ctrl ? 0 : _f, 0, extiende: may)),
      LogicalKeyboardKey.end when !_dentro && ctrl => hecho(() {
          final u = _hoja.usada;
          _va(u?.f2 ?? 0, u?.c2 ?? 0, extiende: may);
        }),
      LogicalKeyboardKey.f2 => hecho(_entra),
      LogicalKeyboardKey.escape => hecho(() {
          setState(() {
            _copiado = null;
            _sucio = false;
            _grafico = null;
          });
          _lee();
        }),
      LogicalKeyboardKey.delete ||
      LogicalKeyboardKey.backspace when cambia && !_sucio =>
        hecho(_borra),
      LogicalKeyboardKey.keyC when ctrl && !_dentro => hecho(copia),
      LogicalKeyboardKey.keyX when ctrl && cambia =>
        hecho(() => copia(cortando: true)),
      LogicalKeyboardKey.keyV when ctrl && cambia => hecho(pega),
      LogicalKeyboardKey.keyA when ctrl && !_dentro => hecho(_todo),
      LogicalKeyboardKey.keyD when ctrl && cambia =>
        hecho(() => _rellena(true)),
      LogicalKeyboardKey.keyR when ctrl && cambia =>
        hecho(() => _rellena(false)),
      LogicalKeyboardKey.keyF when ctrl => hecho(() => unawaited(_busca())),
      LogicalKeyboardKey.keyZ when ctrl && !_sucio =>
        hecho(() => (may ? widget.rehacer : widget.deshacer)?.call()),
      LogicalKeyboardKey.keyY when ctrl && !_sucio =>
        hecho(() => widget.rehacer?.call()),
      LogicalKeyboardKey.keyB when ctrl && cambia => hecho(() => _letra(
          (l, si) => l.con(negrita: si ? true : null), (l) => l.esNegrita)),
      LogicalKeyboardKey.keyI when ctrl && cambia =>
        hecho(() => _letra((l, si) => l.con(cursiva: si), (l) => l.cursiva)),
      LogicalKeyboardKey.keyU when ctrl && cambia => hecho(
          () => _letra((l, si) => l.con(subrayado: si), (l) => l.subrayado)),
      _ => false
    };
    return si ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  void _letra(Letra Function(Letra, bool) f, bool Function(Letra) ya) {
    final si = !ya(_hoja.formato(_f, _c).letra);
    _formatea((x) => x.con(letra: f(x.letra, si)));
  }

  void _entra() {
    if (!_edita) return;
    setState(() => _dentro = true);
    _barra.selection = TextSelection.collapsed(offset: _barra.text.length);
    _foco.requestFocus();
  }

  void _borra() {
    if (_grafico case final i?) {
      setState(() => _grafico = null);
      return _pon(_hoja.con(graficos: [..._hoja.graficos]..removeAt(i)));
    }
    _con((h) => h.borra(seleccion));
  }

  void _todo() => setState(() {
        // Los datos; si ya estaban elegidos o no hay, la hoja entera.
        final u = _hoja.usada, z = seleccion;
        final todo = u == null || z == u ? Zona.toda : u;
        _f = _c = 0;
        _f2 = todo.f2;
        _c2 = todo.c2;
      });

  // ─────────────────────────────── Copiar y pegar ───────────────────────────────

  void copia({bool cortando = false}) {
    guardaCelda();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final r = _hoja.recorta(seleccion, cortado: cortando);
      setState(() {
        _copiado = r;
        _textoCopiado = r.texto;
      });
      unawaited(Clipboard.setData(ClipboardData(text: r.texto)));
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  static const _muchas = 3000000;
  Future<void> pega({String que = 'todo', bool gira = false}) async {
    String? t;
    try {
      t = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      // El navegador puede no dejar leerlo: queda lo copiado aquí.
    }
    if (!mounted) return;
    final r = _copiado;
    // Si en el portapapeles hay otra cosa, se ha copiado después en otro programa.
    final suyo =
        r != null && (t == null || t.replaceAll('\r\n', '\n') == _textoCopiado);
    if (suyo) {
      final z = seleccion;
      if (que != 'formato' && Hoja.alPegar(r, z, gira: gira) > _muchas) {
        return _aviso('Son demasiadas celdas para pegarlas de una vez.');
      }
      _con((h) => h.pega(r, z, que: que, gira: gira));
      setState(() {
        if (z.unica) {
          _f2 = math.min(_f + (gira ? r.ancho : r.alto) - 1, maxFilasHoja - 1);
          _c2 =
              math.min(_c + (gira ? r.alto : r.ancho) - 1, maxColumnasHoja - 1);
        }
        if (r.cortado) _copiado = null;
      });
    } else if (t != null && t.isNotEmpty) {
      _con((h) => h.pegaTexto(t!, _f, _c));
    }
  }

  void _rellena(bool abajo) {
    final z = _enHoja;
    if (abajo ? z.alto > 1 : z.ancho > 1) {
      _con((h) => h.rellena(
          abajo ? Zona(z.f1, z.c1, z.f1, z.c2) : Zona(z.f1, z.c1, z.f2, z.c1),
          z,
          serie: false));
    } else if (abajo) {
      _con((h) => h.copiaAbajo(_f, _c));
    }
  }

  // ─────────────────────────────── Órdenes ───────────────────────────────

  void _aviso(String t) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));

  /// Pone una suma debajo (o al lado) de los números elegidos, o de los que haya encima.
  void suma([String funcion = 'SUM']) {
    final es = funciones[funcion]!.es;
    final z = _enHoja;
    _con((h) {
      if (!z.unica) {
        final columna = z.alto > 1;
        var t = h;
        if (columna) {
          // Si lo último elegido está vacío, el total va ahí.
          final vacia = [for (var c = z.c1; c <= z.c2; c++) h.texto(z.f2, c)]
              .every((x) => x.isEmpty);
          final f = vacia ? z.f2 : z.f2 + 1, hasta = vacia ? z.f2 - 1 : z.f2;
          for (var c = z.c1; c <= z.c2; c++) {
            t = t.escribe(f, c, '=$es(${Zona(z.f1, c, hasta, c).nombre})');
          }
          return t;
        }
        return t.escribe(z.f1, z.c2 + 1, '=$es(${z.nombre})');
      }
      bool numero(int f, int c) => f >= 0 && c >= 0 && h.valor(f, c) is double;
      var f = _f - 1;
      while (numero(f, _c)) {
        f--;
      }
      if (f < _f - 1) {
        return h.escribe(_f, _c, '=$es(${Zona(f + 1, _c, _f - 1, _c).texto})');
      }
      var c = _c - 1;
      while (numero(_f, c)) {
        c--;
      }
      return c < _c - 1
          ? h.escribe(_f, _c, '=$es(${Zona(_f, c + 1, _f, _c - 1).texto})')
          : h;
    });
    // Sin nada que sumar cerca, se deja la fórmula empezada.
    if (z.unica && _hoja.texto(_f, _c).isEmpty) {
      final v = _hoja.valor(_f - 1, _c), l = _hoja.valor(_f, _c - 1);
      if (v is! double && l is! double) {
        _empieza('=$es()', _barra.text.length + es.length + 2);
      }
    }
  }

  void _empieza(String t, int cursor) {
    setState(() => _sucio = _dentro = true);
    _barra.value = TextEditingValue(
        text: t,
        selection: TextSelection.collapsed(offset: math.min(cursor, t.length)));
    _foco.requestFocus();
  }

  /// La tabla en la que está la celda: hasta la primera fila y columna vacías.
  Zona get _tabla {
    return _enHoja.unica ? _hoja.tabla(_f, _c) : _enHoja;
  }

  /// ¿Es la primera fila un encabezado? Texto arriba y algún número debajo.
  bool _tieneCabecera(Zona z) =>
      z.alto > 1 &&
      [for (var c = z.c1; c <= z.c2; c++) _hoja.valor(z.f1, c)]
          .every((v) => v is! double) &&
      ([for (var c = z.c1; c <= z.c2; c++) _hoja.valor(z.f1 + 1, c)]
              .any((v) => v is double) ||
          _hoja.formato(z.f1, z.c1).letra.esNegrita);

  void _ordena(bool sube) {
    final z = _tabla;
    _con((h) => h.ordena(z, [(_c, sube)], cabecera: _tieneCabecera(z)));
  }

  Future<void> _ordenaPor() async {
    final z = _tabla;
    var cabecera = _tieneCabecera(z);
    final por = <(int, bool)>[(_c, true)];
    final r = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, pon) => AlertDialog(
                    title: const Text('Ordenar'),
                    content: SizedBox(
                        width: 380,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              for (final (i, (c, s)) in por.indexed)
                                Row(children: [
                                  Expanded(
                                      child: DropdownButton<int>(
                                          isExpanded: true,
                                          value: c,
                                          items: [
                                            for (var k = z.c1; k <= z.c2; k++)
                                              DropdownMenuItem(
                                                  value: k,
                                                  child: Text(
                                                      cabecera &&
                                                              _hoja
                                                                  .visto(
                                                                      z.f1, k)
                                                                  .isNotEmpty
                                                          ? _hoja.visto(z.f1, k)
                                                          : 'Columna ${letraColumna(k)}',
                                                      overflow: TextOverflow
                                                          .ellipsis))
                                          ],
                                          onChanged: (v) =>
                                              pon(() => por[i] = (v!, s)))),
                                  TextButton(
                                      onPressed: () =>
                                          pon(() => por[i] = (c, !s)),
                                      child: Text(s
                                          ? 'De menor a mayor'
                                          : 'De mayor a menor')),
                                ]),
                              Row(children: [
                                if (por.length < 3)
                                  TextButton(
                                      onPressed: () =>
                                          pon(() => por.add((z.c1, true))),
                                      child: const Text('Añadir otra columna')),
                                if (por.length > 1)
                                  TextButton(
                                      onPressed: () => pon(por.removeLast),
                                      child: const Text('Quitar')),
                              ]),
                              CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text(
                                      'La primera fila es la cabecera'),
                                  value: cabecera,
                                  onChanged: (v) => pon(() => cabecera = v!)),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancelar')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Ordenar')),
                    ])));
    if (r == true) _con((h) => h.ordena(z, por, cabecera: cabecera));
  }

  void _filtra() {
    if (_hoja.filtro != null) {
      return _con((h) => h.con(filtro: null, filtrados: const {}));
    }
    final z = _tabla;
    if (z.alto < 2) return _aviso('Ponte en una tabla para filtrarla.');
    _con((h) => h.con(filtro: z, filtrados: const {}));
  }

  Future<void> _filtraColumna(int c) async {
    final z = _hoja.filtro!;
    final valores = {
      for (var f = z.f1 + 1; f <= math.min(z.f2, _hoja.filas - 1); f++)
        _hoja.visto(f, c): _hoja.valor(f, c),
      if (z.f2 >= _hoja.filas) '': null
    };
    final orden = valores.keys.toList()
      ..sort((a, b) => comparaValores(valores[a], valores[b]));
    final fuera = {...?_hoja.filtrados[c]};
    var busca = '';
    final r = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, pon) {
              final v = [
                for (final o in orden)
                  if (o.toLowerCase().contains(busca)) o
              ];
              return AlertDialog(
                  title: Text('Filtrar ${_hoja.visto(z.f1, c)}'),
                  content: SizedBox(
                      width: 340,
                      height: 380,
                      child: Column(children: [
                        TextField(
                            decoration: const InputDecoration(
                                labelText: 'Buscar', isDense: true),
                            onChanged: (t) =>
                                pon(() => busca = t.toLowerCase())),
                        Row(children: [
                          TextButton(
                              onPressed: () => pon(() => fuera.removeAll(v)),
                              child: const Text('Todos')),
                          TextButton(
                              onPressed: () => pon(() => fuera.addAll(v)),
                              child: const Text('Ninguno')),
                        ]),
                        Expanded(
                            child: ListView.builder(
                                itemCount: v.length,
                                itemBuilder: (_, i) => CheckboxListTile(
                                    dense: true,
                                    controlAffinity:
                                        ListTileControlAffinity.leading,
                                    title:
                                        Text(v[i].isEmpty ? '(vacías)' : v[i]),
                                    value: !fuera.contains(v[i]),
                                    onChanged: (x) => pon(() => x!
                                        ? fuera.remove(v[i])
                                        : fuera.add(v[i]))))),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancelar')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Aplicar')),
                  ]);
            }));
    if (r != true) return;
    _con((h) {
      final m = {...h.filtrados};
      fuera.isEmpty ? m.remove(c) : m[c] = fuera;
      return h.con(filtrados: m);
    });
  }

  Future<void> _condicion() async {
    final z = _enHoja;
    var regla = Regla.mayor;
    var color = 0xF9C9C9;
    final a = TextEditingController(), b = TextEditingController();
    final r = await showDialog<String>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, pon) => AlertDialog(
                    title: Text('Color según el valor · ${z.texto}'),
                    content: SizedBox(
                        width: 360,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              DropdownButton<Regla>(
                                  isExpanded: true,
                                  value: regla,
                                  items: [
                                    for (final x in Regla.values)
                                      DropdownMenuItem(
                                          value: x, child: Text(x.nombre))
                                  ],
                                  onChanged: (v) => pon(() => regla = v!)),
                              if (regla != Regla.repetido &&
                                  regla != Regla.escala)
                                TextField(
                                    controller: a,
                                    decoration: const InputDecoration(
                                        labelText: 'Valor')),
                              if (regla == Regla.entre)
                                TextField(
                                    controller: b,
                                    decoration:
                                        const InputDecoration(labelText: 'Y')),
                              const SizedBox(height: 12),
                              Row(children: [
                                const Text('Color'),
                                const SizedBox(width: 12),
                                InkWell(
                                    onTap: () async {
                                      final c = await elegirColor(
                                          ctx, 'Color', color,
                                          ninguno: null);
                                      if (c?.$1 case final x?) {
                                        pon(() => color = x);
                                      }
                                    },
                                    child: Container(
                                        width: 60,
                                        height: 32,
                                        decoration: BoxDecoration(
                                            color: colorDe(color),
                                            border: Border.all(
                                                color: AppColors.lineStrong)))),
                              ]),
                            ]))),
                    actions: [
                      if (_hoja.condiciones.any((k) => k.zona.toca(z)))
                        TextButton(
                            onPressed: () => Navigator.pop(ctx, 'quita'),
                            child: const Text('Quitar las que hay')),
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancelar')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, 'pon'),
                          child: const Text('Aplicar')),
                    ])));
    if (r == 'quita') {
      _con((h) => h.con(condiciones: [
            for (final k in h.condiciones)
              if (!k.zona.toca(z)) k
          ]));
    } else if (r == 'pon') {
      _con((h) => h.con(condiciones: [
            ...h.condiciones,
            Condicion(z, regla, a.text.trim(), b.text.trim(), color)
          ]));
    }
  }

  Future<void> _nota() async {
    final k = Hoja.clave(_f, _c);
    final r = await pedirVarios(context, 'Nota en ${letraColumna(_c)}${_f + 1}',
        [('Nota', _hoja.notas[k] ?? '')],
        lineas: 6);
    if (r == null) return;
    _con((h) {
      final m = {...h.notas};
      r[0].trim().isEmpty ? m.remove(k) : m[k] = r[0].trim();
      return h.con(notas: m);
    });
  }

  Future<void> _opciones() async {
    final z = seleccion;
    final r = await pedirVarios(
        context,
        'Lista para elegir en ${z.texto}',
        [
          (
            'Opciones, una por línea',
            (_hoja.listas.en(_f, _c) ?? const []).join('\n')
          )
        ],
        lineas: 8,
        nota:
            'En esas celdas se podrá elegir una. Déjalo vacío para quitar la lista.');
    if (r == null) return;
    final op = [
      for (final l in r[0].split('\n'))
        if (l.trim().isNotEmpty) l.trim()
    ];
    _con((h) =>
        h.con(listas: h.listas.cambia(z, (_) => op.isEmpty ? null : op)));
  }

  Future<void> _funcion() async {
    var busca = '';
    final e = await showDialog<String>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, pon) {
              final q = busca.toUpperCase();
              final v = [
                for (final e in funciones.entries)
                  if (q.isEmpty ||
                      e.value.es.contains(q) ||
                      e.key.contains(q) ||
                      e.value.ayuda.toUpperCase().contains(q))
                    e
              ];
              return AlertDialog(
                  title: const Text('Insertar función'),
                  content: SizedBox(
                      width: 480,
                      height: 440,
                      child: Column(children: [
                        TextField(
                            autofocus: true,
                            decoration: const InputDecoration(
                                labelText: 'Buscar',
                                hintText: 'media, fecha, buscar…',
                                isDense: true),
                            onChanged: (t) => pon(() => busca = t)),
                        const SizedBox(height: 8),
                        Expanded(
                            child: ListView.builder(
                                itemCount: v.length,
                                itemBuilder: (_, i) {
                                  final d = v[i].value;
                                  final nuevo =
                                      i == 0 || v[i - 1].value.grupo != d.grupo;
                                  return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (nuevo)
                                          Padding(
                                              padding: const EdgeInsets.only(
                                                  top: 10, bottom: 2),
                                              child: Text(d.grupo,
                                                  style: TextStyle(
                                                      color: AppColors.muted,
                                                      fontWeight:
                                                          FontWeight.w600))),
                                        ListTile(
                                            dense: true,
                                            contentPadding: EdgeInsets.zero,
                                            title: Text('${d.es}(${d.uso})'),
                                            subtitle: Text(d.ayuda),
                                            onTap: () =>
                                                Navigator.pop(ctx, d.es)),
                                      ]);
                                })),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancelar'))
                  ]);
            }));
    if (e == null || !mounted) return;
    final t = _barra.text;
    if (_sucio && t.startsWith('=')) {
      _pontexto('$e(');
    } else {
      _empieza('=$e()', e.length + 2);
    }
  }

  void _pontexto(String que) {
    final s = _barra.selection.isValid
        ? _barra.selection
        : TextSelection.collapsed(offset: _barra.text.length);
    _barra.value = TextEditingValue(
        text: _barra.text.replaceRange(s.start, s.end, que),
        selection: TextSelection.collapsed(offset: s.start + que.length));
    setState(() => _sucio = true);
    _foco.requestFocus();
  }

  Future<void> _insertaGrafico() async {
    final z = _tabla;
    final num = [for (var c = z.c1; c <= z.c2; c++) _hoja.valor(z.f2, c)];
    if (z.unica || num.every((v) => v is! double)) {
      return _aviso('Elige primero las celdas con los números.');
    }
    final x =
        math.max(20.0, _lado.hasClients ? _lado.offset / _zoom + 60 : 60.0);
    final y =
        math.max(20.0, _abajo.hasClients ? _abajo.offset / _zoom + 60 : 60.0);
    final g = await editarGraficoHoja(
        context,
        _hoja,
        GraficoHoja(z, const Grafico(TipoGrafico.columnas, [], []),
            cabecera: _tieneCabecera(z),
            categorias: num.first is! double,
            x: math.max(x, math.min(_x.fin(z.c2) + 24, x + 300)),
            y: y));
    if (g == null) return;
    _con((h) => h.con(graficos: [...h.graficos, g]));
    setState(() => _grafico = _hoja.graficos.length);
  }

  Future<void> _cambiaGrafico(int i) async {
    final g = await editarGraficoHoja(context, _hoja, _hoja.graficos[i]);
    if (g != null) _con((h) => h.con(graficos: [...h.graficos]..[i] = g));
  }

  Future<void> _busca() async {
    final que = TextEditingController(), por = TextEditingController();
    var todas = false;
    await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, pon) {
              void siguiente() {
                final q = que.text.toLowerCase();
                if (q.isEmpty) return;
                final h = _hoja;
                // Desde la celda activa hasta el final, y vuelta a empezar.
                for (final despues in [true, false]) {
                  final z = despues
                      ? Zona(_f, 0, maxFilasHoja - 1, maxColumnasHoja - 1)
                      : Zona(0, 0, _f, maxColumnasHoja - 1);
                  for (final (f, c, t) in h.escritas(z)) {
                    if (despues && f == _f && c <= _c) continue;
                    if (t.toLowerCase().contains(q) ||
                        h.visto(f, c).toLowerCase().contains(q)) {
                      return _va(f, c, foco: false);
                    }
                  }
                }
                _aviso('No está «${que.text}».');
              }

              return AlertDialog(
                  title: const Text('Buscar y reemplazar'),
                  content: SizedBox(
                      width: 360,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        TextField(
                            controller: que,
                            autofocus: true,
                            decoration:
                                const InputDecoration(labelText: 'Buscar'),
                            onSubmitted: (_) => siguiente()),
                        if (_edita) ...[
                          TextField(
                              controller: por,
                              decoration: const InputDecoration(
                                  labelText: 'Cambiar por')),
                          if (_libro.hojas.length > 1)
                            CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text('En todas las hojas'),
                                value: todas,
                                onChanged: (v) => pon(() => todas = v!)),
                        ],
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cerrar')),
                    if (_edita)
                      TextButton(
                          onPressed: () {
                            var n = 0;
                            _conLibro((l) {
                              final r = l.reemplaza(que.text, por.text,
                                  soloHoja: !todas);
                              n = r.cuantas;
                              return r.libro;
                            });
                            _aviso(n == 0
                                ? 'No está «${que.text}».'
                                : 'Cambiado $n veces.');
                          },
                          child: const Text('Cambiar todo')),
                    FilledButton(
                        onPressed: siguiente, child: const Text('Siguiente')),
                  ]);
            }));
  }

  Future<void> _mide(bool filas) async {
    final z = seleccion;
    final r = await pedirVarios(
        context,
        filas ? 'Alto de fila' : 'Ancho de columna',
        [
          (
            'Puntos',
            '${(filas ? _hoja.altoDe(_f) : _hoja.anchoDe(_c)).round()}'
          )
        ],
        nota: 'Déjalo vacío para que se ajuste solo.');
    if (r == null) return;
    final v = leerNumero(r[0])?.valor;
    final m = v?.clamp(8, 900).toDouble();
    _con((h) => filas
        ? h.con(altos: h.altos.pon(z.f1, z.f2, m))
        : h.con(anchos: h.anchos.pon(z.c1, z.c2, m)));
  }

  void _esconde(bool filas) {
    final z = seleccion;
    _con((h) {
      final n = filas
          ? h.con(filasOcultas: h.filasOcultas.pon(z.f1, z.f2, true))
          : h.con(columnasOcultas: h.columnasOcultas.pon(z.c1, z.c2, true));
      // Toda la hoja escondida no se podría volver a enseñar.
      return (filas ? n.sitiosFilas : n.sitiosColumnas).total == 0 ? h : n;
    });
  }

  void _ensena() => _con((h) => h.con(
      filasOcultas: Tramos.todo(maxFilasHoja, false),
      columnasOcultas: Tramos.todo(maxColumnasHoja, false)));

  void _inmoviliza(int f, int c) => _con((h) =>
      h.con(filasFijas: math.min(f, 30), columnasFijas: math.min(c, 12)));

  Future<void> _formatoPropio() async {
    final r = await pedirVarios(context, 'Formato de número',
        [('Código', _hoja.formato(_f, _c).numero)],
        nota: 'Por ejemplo: #.##0,00 "kg", 0,0% o dd/mm/aaaa');
    if (r != null) _formatea((f) => f.con(numero: codigoDe(r[0].trim())));
  }

  void _lineas(bool filas, bool antes) {
    final z = seleccion;
    _conLibro((l) => l.lineas(
        filas,
        filas ? (antes ? z.f1 : z.f2 + 1) : (antes ? z.c1 : z.c2 + 1),
        filas ? z.alto : z.ancho));
  }

  void _quitaLineas(bool filas) {
    final z = seleccion;
    _conLibro((l) =>
        l.lineas(filas, filas ? z.f1 : z.c1, -(filas ? z.alto : z.ancho)));
    setState(() {
      _f2 = _f;
      _c2 = _c;
    });
  }

  List<(String, List<Orden>)> get _menus {
    final h = _hoja, fo = h.formato(_f, _c), z = seleccion;
    SingleActivator ctrl(LogicalKeyboardKey k, [bool may = false]) =>
        SingleActivator(k, control: true, shift: may);
    return [
      (
        'Editar',
        [
          Orden('Deshacer', widget.deshacer,
              atajo: ctrl(LogicalKeyboardKey.keyZ)),
          Orden('Rehacer', widget.rehacer,
              atajo: ctrl(LogicalKeyboardKey.keyY)),
          const Orden.raya(),
          Orden('Cortar', () => copia(cortando: true),
              atajo: ctrl(LogicalKeyboardKey.keyX)),
          Orden('Copiar', copia, atajo: ctrl(LogicalKeyboardKey.keyC)),
          Orden('Pegar', pega, atajo: ctrl(LogicalKeyboardKey.keyV)),
          Orden('Pegar solo', null, dentro: [
            Orden('Los valores', () => pega(que: 'valores')),
            Orden('El formato', () => pega(que: 'formato')),
            Orden('Girado: filas por columnas', () => pega(gira: true)),
          ]),
          const Orden.raya(),
          Orden('Buscar y reemplazar…', _busca,
              atajo: ctrl(LogicalKeyboardKey.keyF)),
          Orden('Elegir todo', _todo, atajo: ctrl(LogicalKeyboardKey.keyA)),
          const Orden.raya(),
          Orden('Borrar el contenido', _borra),
          Orden('Borrar el formato', () => _formatea((_) => FormatoCelda.liso)),
          Orden('Borrar las filas elegidas', () => _quitaLineas(true)),
          Orden('Borrar las columnas elegidas', () => _quitaLineas(false)),
        ]
      ),
      (
        'Insertar',
        [
          Orden('Fila encima', () => _lineas(true, true)),
          Orden('Fila debajo', () => _lineas(true, false)),
          Orden('Columna a la izquierda', () => _lineas(false, true)),
          Orden('Columna a la derecha', () => _lineas(false, false)),
          const Orden.raya(),
          Orden('Gráfico…', _insertaGrafico),
          Orden('Función…', _funcion),
          Orden('Fecha de hoy', () {
            final d = DateTime.now();
            _con((h) => h.escribe(_f, _c,
                conFormato(serieDe(d.year, d.month, d.day), 'dd/mm/yyyy')!));
          }),
          Orden('Nota…', _nota),
          Orden('Lista para elegir…', _opciones),
          const Orden.raya(),
          Orden('Hoja nueva', () => _conLibro((l) => l.anade())),
        ]
      ),
      (
        'Formato',
        [
          Orden('Número', null, dentro: [
            for (final (n, c) in formatosNumero)
              Orden(n, () => _formatea((f) => f.con(numero: c)),
                  activa: fo.numero == c),
            Orden('Otro…', _formatoPropio),
          ]),
          Orden('Bordes', null, dentro: [
            for (final (n, c) in const [
              ('Todos', 'todos'),
              ('Alrededor', 'fuera'),
              ('Arriba', 'arriba'),
              ('Abajo', 'abajo'),
              ('Ninguno', 'ninguno')
            ])
              Orden(n, () => _con((h) => h.conBordes(z, c))),
            Orden('Alrededor, gruesos',
                () => _con((h) => h.conBordes(z, 'fuera', grosor: 2))),
            Orden('Color de los bordes…', () async {
              final c = await elegirColor(
                  context, 'Color de los bordes', fo.colorBorde);
              if (c != null) _formatea((f) => f.con(colorBorde: c.$1));
            }),
          ]),
          Orden('En vertical', null, dentro: [
            for (final (n, v) in const [
              ('Arriba', -1),
              ('En medio', 0),
              ('Abajo', 1)
            ])
              Orden(n, () => _formatea((f) => f.con(vertical: v)),
                  activa: fo.vertical == v),
          ]),
          Orden('Texto en varias líneas',
              () => _formatea((f) => f.con(ajusta: !fo.ajusta)),
              activa: fo.ajusta),
          const Orden.raya(),
          Orden('Unir celdas', () => _con((h) => h.une(z))),
          Orden('Separar celdas', () => _con((h) => h.separa(z))),
          const Orden.raya(),
          Orden('Color según el valor…', _condicion),
          const Orden.raya(),
          Orden('Alto de fila…', () => _mide(true)),
          Orden('Ancho de columna…', () => _mide(false)),
          Orden('Esconder filas', () => _esconde(true)),
          Orden('Esconder columnas', () => _esconde(false)),
          Orden('Enseñar todo lo escondido', _ensena),
        ]
      ),
      (
        'Datos',
        [
          Orden('Ordenar de menor a mayor', () => _ordena(true)),
          Orden('Ordenar de mayor a menor', () => _ordena(false)),
          Orden('Ordenar por…', _ordenaPor),
          const Orden.raya(),
          Orden('Filtro', _filtra, activa: h.filtro != null),
          Orden('Quitar filas repetidas', () {
            final t = _tabla;
            int llenas(Hoja h) => h.celdas.entre(t.f1, t.f2).length;
            final antes = llenas(_hoja);
            var despues = antes;
            _con((h) {
              final r = h.sinRepetidas(t, cabecera: _tieneCabecera(t));
              despues = llenas(r);
              return r;
            });
            _aviso('Quitadas ${antes - despues}.');
          }),
          const Orden.raya(),
          Orden('Rellenar hacia abajo', () => _rellena(true),
              atajo: ctrl(LogicalKeyboardKey.keyD)),
          Orden('Rellenar hacia la derecha', () => _rellena(false),
              atajo: ctrl(LogicalKeyboardKey.keyR)),
          const Orden.raya(),
          for (final (n, f) in const [
            ('Sumar', 'SUM'),
            ('Promedio', 'AVERAGE'),
            ('Contar', 'COUNT'),
            ('Máximo', 'MAX'),
            ('Mínimo', 'MIN')
          ])
            Orden(n, () => suma(f)),
        ]
      ),
      (
        'Ver',
        [
          Orden('Inmovilizar la primera fila', () => _inmoviliza(1, 0),
              activa: h.filasFijas == 1 && h.columnasFijas == 0),
          Orden('Inmovilizar la primera columna', () => _inmoviliza(0, 1),
              activa: h.filasFijas == 0 && h.columnasFijas == 1),
          Orden('Inmovilizar hasta esta celda', () => _inmoviliza(_f, _c)),
          Orden('No inmovilizar', () => _inmoviliza(0, 0)),
          const Orden.raya(),
          for (final v in const [.5, .75, 1.0, 1.25, 1.5, 2.0])
            Orden('${(v * 100).round()} %', () => setState(() => _zoom = v),
                activa: _zoom == v),
        ]
      ),
    ];
  }

  Widget _botones() {
    final fo = _hoja.formato(_f, _c), z = _enHoja;
    void letra(Letra l) => _formatea((f) => f.con(
        letra: f.letra.con(
            negrita: l.negrita,
            cursiva: l.cursiva,
            subrayado: l.subrayado,
            tachado: l.tachado)));
    return Barra([
      Boton('Sumar', suma, icono: Icons.functions),
      Boton('Función', _funcion,
          letra: 'fx', estilo: const TextStyle(fontStyle: FontStyle.italic)),
      Boton('Gráfico', _insertaGrafico, icono: Icons.insert_chart_outlined),
      const RayaBarra(),
      SelectorFamilia(fo.letra.familia,
          (v) => _formatea((f) => f.con(letra: f.letra.con(familia: v)))),
      SelectorCuerpo(
          fo.letra.cuerpo ?? 11,
          (v) => _formatea(
              (f) => f.con(letra: f.letra.con(cuerpo: v == 11 ? null : v)))),
      ...botonesLetra(letra: fo.letra, alCambiar: letra),
      SelectorColor('Color de la letra', fo.letra.color,
          (v) => _formatea((f) => f.con(letra: f.letra.con(color: v))),
          letra: 'A'),
      SelectorColor(
          'Color del fondo', fo.fondo, (v) => _formatea((f) => f.con(fondo: v)),
          icono: Icons.format_color_fill, ninguno: 'Sin color'),
      const RayaBarra(),
      for (final (a, i) in const [
        (Alinea.izquierda, Icons.format_align_left),
        (Alinea.centro, Icons.format_align_center),
        (Alinea.derecha, Icons.format_align_right)
      ])
        Boton(a.nombre,
            () => _formatea((f) => f.con(alinea: fo.alinea == a ? null : a)),
            icono: i, activo: fo.alinea == a),
      Boton('Texto en varias líneas',
          () => _formatea((f) => f.con(ajusta: !fo.ajusta)),
          icono: Icons.wrap_text, activo: fo.ajusta),
      Boton(_hoja.unionDe(_f, _c) == null ? 'Unir celdas' : 'Separar celdas',
          () => _con((h) => h.unionDe(_f, _c) == null ? h.une(z) : h.separa(z)),
          icono: Icons.call_merge, activo: _hoja.unionDe(_f, _c) != null),
      Desplegable<String>(
          'Bordes',
          const IconoLili(Icons.border_all, size: 19),
          const [
            ('todos', 'Todos'),
            ('fuera', 'Alrededor'),
            ('arriba', 'Arriba'),
            ('abajo', 'Abajo'),
            ('ninguno', 'Ninguno')
          ],
          (v) => _con((h) => h.conBordes(z, v))),
      const RayaBarra(),
      Desplegable<String>(
          'Formato de número',
          const Text('123', textScaler: TextScaler.noScaling),
          [for (final (n, c) in formatosNumero) (c, n)],
          (v) => _formatea((f) => f.con(numero: v)),
          actual: fo.numero),
      Boton('Euros', () => _formatea((f) => f.con(numero: '#,##0.00 "€"')),
          letra: '€'),
      Boton('Porcentaje', () => _formatea((f) => f.con(numero: '0%')),
          letra: '%'),
      Boton('Más decimales',
          () => _formatea((f) => f.con(numero: conDecimales(f.numero, 1))),
          letra: ',00'),
      Boton('Menos decimales',
          () => _formatea((f) => f.con(numero: conDecimales(f.numero, -1))),
          letra: ',0'),
      const RayaBarra(),
      Boton('Ordenar de menor a mayor', () => _ordena(true), icono: Icons.sort),
      Boton('Filtro', _filtra,
          icono: Icons.filter_alt_outlined, activo: _hoja.filtro != null),
      Boton('Color según el valor', _condicion, icono: Icons.palette_outlined),
      Boton('Nota', _nota,
          icono: Icons.sticky_note_2_outlined,
          activo: _hoja.notas.containsKey(Hoja.clave(_f, _c))),
    ]);
  }

  // ─────────────────────────────── Ratón y dedo ───────────────────────────────

  var _que = _Arrastre.nada;
  int _cual = 0;
  Offset _desde = Offset.zero;
  double _valor0 = 0;
  Zona? _hasta;
  GraficoHoja? _antes;
  int _ultimoToque = 0;
  Offset _donde = Offset.zero;

  double get _dx => _lado.hasClients ? _lado.offset : 0;
  double get _dy => _abajo.hasClients ? _abajo.offset : 0;

  /// De un punto de la vista a la hoja, contando lo inmovilizado.
  Offset _enPunto(Offset p) {
    final x = (p.dx - _margen) / _zoom, y = (p.dy - _cabeza) / _zoom;
    return Offset(x < _x.inicio(_hoja.columnasFijas) ? x : x + _dx / _zoom,
        y < _y.inicio(_hoja.filasFijas) ? y : y + _dy / _zoom);
  }

  (int, int) _celdaEn(Offset p) {
    final q = _enPunto(p);
    return (_y.en(q.dy), _x.en(q.dx));
  }

  int? _graficoEn(Offset p) {
    if (p.dx < _margen || p.dy < _cabeza) return null;
    final q = _enPunto(p);
    for (var i = _hoja.graficos.length - 1; i >= 0; i--) {
      final g = _hoja.graficos[i];
      if (Rect.fromLTWH(g.x, g.y, g.ancho, g.alto).inflate(6).contains(q)) {
        return i;
      }
    }
    return null;
  }

  /// El borde de una columna o una fila en la cabecera, para cambiarle el tamaño.
  int? _bordeEn(Offset p, bool deFilas) {
    final s = deFilas ? _y : _x, q = deFilas ? _enPunto(p).dy : _enPunto(p).dx;
    final i = s.en(q), antes = s.otra(i, -1);
    if ((s.fin(i) - q).abs() * _zoom < 6) return i;
    if (antes != i && (q - s.inicio(i)).abs() * _zoom < 6) return antes;
    return null;
  }

  Offset get _tirador {
    final z = seleccion;
    return Offset(_x.fin(z.c2), _y.fin(z.f2));
  }

  void _baja(Offset p, {bool extiende = false, bool raton = true}) {
    _desde = p;
    _que = _Arrastre.nada;
    _hasta = null;
    final (f, c) = _celdaEn(p);
    if (p.dy < _cabeza && p.dx < _margen) return _todo();
    if (p.dy < _cabeza || p.dx < _margen) {
      final deFilas = p.dx < _margen;
      final b = raton && _edita ? _bordeEn(p, deFilas) : null;
      if (b != null) {
        _que = deFilas ? _Arrastre.alto : _Arrastre.ancho;
        _cual = b;
        _valor0 = deFilas ? _hoja.altoDe(b) : _hoja.anchoDe(b);
        return;
      }
      guardaCelda();
      setState(() {
        _grafico = null;
        if (deFilas) {
          if (!extiende) _f = f;
          _f2 = f;
          _c = 0;
          _c2 = maxColumnasHoja - 1;
        } else {
          if (!extiende) _c = c;
          _c2 = c;
          _f = 0;
          _f2 = maxFilasHoja - 1;
        }
      });
      _lee();
      if (!_tactil) _foco.requestFocus();
      _que = deFilas ? _Arrastre.filas : _Arrastre.columnas;
      return;
    }
    final g = _graficoEn(p);
    if (g != null) {
      guardaCelda();
      setState(() => _grafico = g);
      final x = _hoja.graficos[g], q = _enPunto(p);
      _antes = x;
      _que = !_edita
          ? _Arrastre.nada
          : (q - Offset(x.x + x.ancho, x.y + x.alto)).distance * _zoom < 16
              ? _Arrastre.tamano
              : _Arrastre.grafico;
      return;
    }
    if (raton &&
        _edita &&
        !_sucio &&
        (_enPunto(p) - _tirador).distance * _zoom < 7) {
      _que = _Arrastre.relleno;
      return;
    }
    // Escribiendo una fórmula, tocar una celda pone su nombre.
    if (_edita && _sucio && _barra.text.startsWith('=') && _pideCelda) {
      _que = _Arrastre.formula;
      _inicioRef = _barra.selection.isValid
          ? _barra.selection.start
          : _barra.text.length;
      _finRef = _inicioRef;
      _ponRef(Zona.celda(f, c));
      return;
    }
    final flecha = _hoja.filtro;
    if (flecha != null &&
        f == flecha.f1 &&
        c >= flecha.c1 &&
        c <= flecha.c2 &&
        _edita &&
        _enPunto(p).dx > _x.fin(c) - 22) {
      unawaited(_filtraColumna(c));
      return;
    }
    final otra = f == _f && c == _c && _f2 == _f && _c2 == _c;
    if (extiende) {
      _va(f, c, extiende: true);
    } else {
      final u = _hoja.unionDe(f, c);
      _va(u?.f1 ?? f, u?.c1 ?? c, foco: raton);
      if (!raton && otra && _edita) _entra();
      if (_hoja.listas.en(_f, _c) != null && otra) {
        unawaited(_eligeDeLista());
      }
    }
    _que = _Arrastre.celdas;
  }

  bool get _pideCelda {
    final i =
        _barra.selection.isValid ? _barra.selection.start : _barra.text.length;
    return RegExp(r'[=+\-*/^&(;:<>,]\s*$')
        .hasMatch(_barra.text.substring(0, i));
  }

  int _inicioRef = 0, _finRef = 0;
  void _ponRef(Zona z) {
    _barra.value = TextEditingValue(
        text: _barra.text.replaceRange(_inicioRef, _finRef, z.nombre),
        selection:
            TextSelection.collapsed(offset: _inicioRef + z.nombre.length));
    _finRef = _inicioRef + z.nombre.length;
    setState(() {});
    _foco.requestFocus();
  }

  void _arrastra(Offset p) {
    final d = (p - _desde) / _zoom;
    if (_que != _Arrastre.nada) _empuja(p);
    final (f, c) = _celdaEn(p);
    switch (_que) {
      case _Arrastre.celdas:
        if (f != _f2 || c != _c2) {
          setState(() {
            _f2 = f;
            _c2 = c;
          });
        }
      case _Arrastre.columnas:
        setState(() => _c2 = c);
      case _Arrastre.filas:
        setState(() => _f2 = f);
      case _Arrastre.formula:
        final (f0, c0) = _celdaEn(_desde);
        _ponRef(Zona.entre(f0, c0, f, c));
      case _Arrastre.ancho:
        setState(() => _tamano = (_valor0 + d.dx).clamp(16, 900));
      case _Arrastre.alto:
        setState(() => _tamano = (_valor0 + d.dy).clamp(12, 700));
      case _Arrastre.relleno:
        final z = _enHoja;
        // Hacia donde más se aleja.
        final df = math.max(f - z.f2, z.f1 - f),
            dc = math.max(c - z.c2, z.c1 - c);
        setState(() => _hasta = df <= 0 && dc <= 0
            ? null
            : df >= dc
                ? Zona(math.min(z.f1, f), z.c1, math.max(z.f2, f), z.c2)
                : Zona(z.f1, math.min(z.c1, c), z.f2, math.max(z.c2, c)));
      case _Arrastre.grafico:
        final a = _antes!;
        setState(() => _movido =
            a.con(x: math.max(0, a.x + d.dx), y: math.max(0, a.y + d.dy)));
      case _Arrastre.tamano:
        final a = _antes!;
        setState(() => _movido = a.con(
            ancho: math.max(120, a.ancho + d.dx),
            alto: math.max(90, a.alto + d.dy)));
      case _Arrastre.nada:
        break;
    }
  }

  double? _tamano;
  GraficoHoja? _movido;

  /// Al llegar al borde, la hoja se mueve.
  void _empuja(Offset p) {
    final s = (_lienzo.currentContext?.findRenderObject() as RenderBox?)?.size;
    if (s == null || !_lado.hasClients || !_abajo.hasClients) return;
    void m(ScrollController c, double v, double fin, double ini) {
      final d = v > fin - 12
          ? 14.0
          : v < ini && v > ini - 60 && c.offset > 0
              ? -14.0
              : 0.0;
      if (d != 0) c.jumpTo((c.offset + d).clamp(0, c.position.maxScrollExtent));
    }

    if (_que != _Arrastre.filas && _que != _Arrastre.alto) {
      m(_lado, p.dx, s.width, _margen + 6);
    }
    if (_que != _Arrastre.columnas && _que != _Arrastre.ancho) {
      m(_abajo, p.dy, s.height, _cabeza + 6);
    }
  }

  void _suelta() {
    final que = _que;
    _que = _Arrastre.nada;
    final t = _tamano, m = _movido, z = _hasta;
    _tamano = null;
    _movido = null;
    _hasta = null;
    switch (que) {
      case _Arrastre.ancho when t != null:
        _con((h) => h.con(anchos: h.anchos.pon(_cual, _cual, t)));
      case _Arrastre.alto when t != null:
        _con((h) => h.con(altos: h.altos.pon(_cual, _cual, t)));
      case _Arrastre.relleno when z != null:
        final de = _enHoja;
        _con((h) => h.rellena(de, z));
        _f = z.f1;
        _c = z.c1;
        _f2 = z.f2;
        _c2 = z.c2;
        WidgetsBinding.instance
            .addPostFrameCallback((_) => mounted ? setState(_lee) : null);
      case _Arrastre.grafico || _Arrastre.tamano
          when m != null && _grafico != null:
        final i = _grafico!;
        _con((h) => h.con(graficos: [...h.graficos]..[i] = m));
      default:
    }
    setState(() {});
  }

  void _doble(Offset p) {
    if (p.dy < _cabeza || p.dx < _margen) {
      final deFilas = p.dx < _margen, b = _bordeEn(p, deFilas);
      if (b != null) {
        // El tamaño justo.
        _con((h) => deFilas
            ? h.con(altos: h.altos.pon(b, b, null))
            : h.con(anchos: h.anchos.pon(b, b, null)));
      }
      return;
    }
    if (_graficoEn(p) case final g? when _edita) {
      unawaited(_cambiaGrafico(g));
      return;
    }
    if (_edita) _entra();
  }

  Future<void> _eligeDeLista() async {
    final op = _hoja.listas.en(_f, _c)!;
    final r = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
                title: Text('${letraColumna(_c)}${_f + 1}'),
                children: [
                  for (final o in op)
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, o), child: Text(o))
                ]));
    if (r != null) _con((h) => h.escribe(_f, _c, r));
  }

  Future<void> _menu(Offset global, Offset p) async {
    if (!_edita) return;
    final (f, c) = _celdaEn(p);
    final g = _graficoEn(p);
    if (g == null && !seleccion.tiene(f, c)) _baja(p);
    _que = _Arrastre.nada;
    final caja = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final ordenes = g != null
        ? [
            Orden('Cambiar el gráfico…', () => _cambiaGrafico(g)),
            Orden('Quitar el gráfico', () {
              setState(() => _grafico = null);
              _con((h) => h.con(graficos: [...h.graficos]..removeAt(g)));
            }),
          ]
        : [
            Orden('Cortar', () => copia(cortando: true)),
            Orden('Copiar', copia),
            Orden('Pegar', pega),
            Orden('Pegar solo los valores', () => pega(que: 'valores')),
            Orden('Borrar el contenido', _borra),
            Orden('Fila encima', () => _lineas(true, true)),
            Orden('Fila debajo', () => _lineas(true, false)),
            Orden('Columna a la izquierda', () => _lineas(false, true)),
            Orden('Columna a la derecha', () => _lineas(false, false)),
            Orden('Borrar filas', () => _quitaLineas(true)),
            Orden('Borrar columnas', () => _quitaLineas(false)),
            Orden('Nota…', _nota),
          ];
    final r = await showMenu<VoidCallback>(
        context: context,
        position:
            RelativeRect.fromRect(global & Size.zero, Offset.zero & caja.size),
        items: [
          for (final o in ordenes)
            PopupMenuItem(value: o.alTocar, height: 40, child: Text(o.texto))
        ]);
    r?.call();
  }

  // ─────────────────────────────── Pantalla ───────────────────────────────

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_edita) ...[
          Menus(_menus),
          _botones(),
          _barraFormula(),
          if (_sucio) _ayudaFuncion()
        ],
        Expanded(
            child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration:
                    BoxDecoration(border: Border.all(color: AppColors.line)),
                child: _cuadricula())),
        _pie(),
      ]);

  Widget _barraFormula() => Row(children: [
        InkWell(
          onTap: () async {
            final t = await pedirTexto(context,
                titulo: 'Ir a', pista: 'B12', boton: 'Ir');
            if (t == null) return;
            final z = Zona.lee(t.toUpperCase());
            if (z == null) {
              return _aviso('Esa celda no existe.');
            }
            _va(z.f1, z.c1);
            _va(z.f2, z.c2, extiende: true);
          },
          child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 52, minHeight: 36),
              child: Center(
                  widthFactor: 1,
                  child: Text(
                      seleccion.unica
                          ? '${letraColumna(_c)}${_f + 1}'
                          : seleccion.nombre,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w600)))),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: _tecla,
            child: TextField(
                key: const ValueKey('celda'),
                controller: _barra,
                focusNode: _foco,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Escribe un valor o una fórmula: =SUMA(B2:B9)',
                    suffixIcon: _hoja.listas.en(_f, _c) != null
                        ? IconButton(
                            tooltip: 'Elegir de la lista',
                            onPressed: _eligeDeLista,
                            icon: const IconoLili(Icons.expand_more, size: 18))
                        : IconButton(
                            tooltip: 'Escribir en la celda',
                            onPressed: () => _paso(1, 0),
                            icon: const IconoLili(Icons.check_circle_outline,
                                size: 18))),
                // Pulsar fuera no pierde lo escrito.
                onTapOutside: (_) {},
                onTap: () => setState(() => _dentro = true),
                onChanged: (_) => setState(() => _sucio = true),
                // Sin esto el foco se iría a otro sitio al pulsar Intro.
                onEditingComplete: () {},
                onSubmitted: (_) => _paso(1, 0)),
          ),
        ),
      ]);

  /// Mientras se escribe una fórmula, las funciones que empiezan así o qué pide la de ahora.
  Widget _ayudaFuncion() {
    final t = _barra.text;
    if (!t.startsWith('=')) return const SizedBox();
    final i = _barra.selection.isValid ? _barra.selection.start : t.length;
    final antes = t.substring(0, i);
    final m = RegExp(
            r'(?:^|[^\wÁÉÍÓÚÑáéíóúñ.$!])([A-Za-zÁÉÍÓÚÑáéíóúñ][\wÁÉÍÓÚÑáéíóúñ.]*)$')
        .firstMatch(antes);
    if (m != null) {
      final q = m[1]!.toUpperCase();
      final v = [
        for (final e in funciones.entries)
          if (e.value.es.startsWith(q) || e.key.startsWith(q)) e.value
      ]..sort((a, b) => a.es.length - b.es.length);
      if (v.isEmpty) return const SizedBox();
      return SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final d in v.take(8))
              Padding(
                  padding: const EdgeInsets.only(right: 6, top: 3),
                  child: ActionChip(
                      visualDensity: VisualDensity.compact,
                      tooltip: d.ayuda,
                      label: Text(d.es),
                      onPressed: () {
                        _barra.selection = TextSelection(
                            baseOffset: i - m[1]!.length, extentOffset: i);
                        _pontexto('${d.es}(');
                      })),
          ]));
    }
    // El paréntesis que sigue abierto.
    var hondo = 0;
    for (var k = antes.length - 1; k > 0; k--) {
      if (antes[k] == ')') hondo++;
      if (antes[k] == '(' && --hondo < 0) {
        final n = RegExp(r'([\wÁÉÍÓÚÑáéíóúñ.]+)$')
            .firstMatch(antes.substring(0, k))?[1]
            ?.toUpperCase();
        final d = funciones[aIngles[n] ?? n];
        if (d == null) break;
        return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text('${d.es}(${d.uso}) · ${d.ayuda}',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted)));
      }
    }
    return const SizedBox();
  }

  Widget _cuadricula() => LayoutBuilder(builder: (context, hueco) {
        _altoVista = hueco.maxHeight;
        final total = Size(
            _finX * _zoom + _margen + (_finX < _x.total ? 0 : 40),
            _finY * _zoom + _cabeza + (_finY < _y.total ? 0 : 40));
        Offset local(Offset g) =>
            (_lienzo.currentContext!.findRenderObject()! as RenderBox)
                .globalToLocal(g);
        return Stack(key: _lienzo, children: [
          Positioned.fill(
              child: ClipRect(
                  child: CustomPaint(
                      painter: Dibujo(_pinta,
                          voz: _voz,
                          ademas: Listenable.merge([_lado, _abajo, _barra]))))),
          Positioned.fill(
            child: MouseRegion(
              cursor: _cursor,
              onHover: (e) {
                final p = e.localPosition;
                final c = p.dy < _cabeza &&
                        p.dx > _margen &&
                        _bordeEn(p, false) != null
                    ? SystemMouseCursors.resizeColumn
                    : p.dx < _margen &&
                            p.dy > _cabeza &&
                            _bordeEn(p, true) != null
                        ? SystemMouseCursors.resizeRow
                        : p.dx > _margen &&
                                p.dy > _cabeza &&
                                (_enPunto(p) - _tirador).distance * _zoom < 7
                            ? SystemMouseCursors.precise
                            : p.dx > _margen && p.dy > _cabeza
                                ? SystemMouseCursors.cell
                                : MouseCursor.defer;
                final (f, k) = _celdaEn(p);
                final nota = p.dx > _margen && p.dy > _cabeza
                    ? _hoja.notas[Hoja.clave(f, k)]
                    : null;
                if (c != _cursor || nota != _notaVista) {
                  setState(() {
                    _cursor = c;
                    _notaVista = nota;
                    _donde = p;
                  });
                }
              },
              child: Listener(
                onPointerDown: (e) {
                  if (e.kind != PointerDeviceKind.mouse) return;
                  final p = local(e.position);
                  // Encima de las barras de desplazamiento.
                  if (p.dx > hueco.maxWidth - 12 ||
                      p.dy > hueco.maxHeight - 12) {
                    return;
                  }
                  if (e.buttons == kSecondaryMouseButton) {
                    unawaited(_menu(e.position, p));
                    return;
                  }
                  final ahora = e.timeStamp.inMilliseconds;
                  if (ahora - _ultimoToque < 350 && (p - _desde).distance < 6) {
                    _ultimoToque = 0;
                    _que = _Arrastre.nada;
                    return _doble(p);
                  }
                  _ultimoToque = ahora;
                  _baja(p, extiende: HardwareKeyboard.instance.isShiftPressed);
                },
                onPointerMove: (e) => e.kind == PointerDeviceKind.mouse
                    ? _arrastra(local(e.position))
                    : null,
                onPointerUp: (e) =>
                    e.kind == PointerDeviceKind.mouse ? _suelta() : null,
                child: GestureDetector(
                  supportedDevices: const {
                    PointerDeviceKind.touch,
                    PointerDeviceKind.stylus
                  },
                  behavior: HitTestBehavior.translucent,
                  onTapUp: (d) {
                    final p = local(d.globalPosition);
                    final g = _graficoEn(p), ya = g != null && g == _grafico;
                    _baja(p, raton: false);
                    _que = _Arrastre.nada;
                    if (ya && _edita) unawaited(_cambiaGrafico(g));
                  },
                  // Con el dedo, mantener y arrastrar elige; soltar sin mover abre el menú.
                  onLongPressStart: (d) {
                    unawaited(HapticFeedback.selectionClick());
                    _baja(local(d.globalPosition), raton: false);
                  },
                  onLongPressMoveUpdate: (d) =>
                      _arrastra(local(d.globalPosition)),
                  onLongPressEnd: (d) {
                    final p = local(d.globalPosition),
                        quieto = (p - _desde).distance < 12;
                    _suelta();
                    if (quieto) unawaited(_menu(d.globalPosition, p));
                  },
                  child: Scrollbar(
                    controller: _abajo,
                    child: Scrollbar(
                      controller: _lado,
                      notificationPredicate: (n) => n.depth == 1,
                      child: SingleChildScrollView(
                        controller: _abajo,
                        child: SingleChildScrollView(
                          controller: _lado,
                          scrollDirection: Axis.horizontal,
                          child: SizedBox.fromSize(size: total),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_notaVista case final n?)
            Positioned(
                left:
                    math.min(_donde.dx + 14, math.max(0, hueco.maxWidth - 240)),
                top: _donde.dy + 14,
                child: IgnorePointer(
                    child: Container(
                        constraints: const BoxConstraints(maxWidth: 230),
                        padding: const EdgeInsets.all(8),
                        color: const Color(0xFFFFF6C2),
                        child: Text(n,
                            style: const TextStyle(
                                color: Color(0xFF111111), fontSize: 13))))),
        ]);
      });

  MouseCursor _cursor = MouseCursor.defer;
  String? _notaVista;

  void _pinta(Lienzo l, Size s) {
    final h = _hoja, z = _zoom;
    final fx = _x.inicio(h.columnasFijas) * z, fy = _y.inicio(h.filasFijas) * z;
    l.rect(0, 0, s.width, s.height, relleno: 0xFFFFFF);
    // Cuatro partes: la que se mueve, las inmovilizadas y la esquina.
    void parte(double x, double y, double w, double al, double dx, double dy) {
      if (w <= 0 || al <= 0) return;
      l.recortado(x, y, w, al, () => _celdas(l, x, y, w, al, dx, dy));
    }

    parte(_margen + fx, _cabeza + fy, s.width - _margen - fx,
        s.height - _cabeza - fy, _dx + fx, _dy + fy);
    parte(_margen + fx, _cabeza, s.width - _margen - fx, fy, _dx + fx, 0);
    parte(_margen, _cabeza + fy, fx, s.height - _cabeza - fy, 0, _dy + fy);
    parte(_margen, _cabeza, fx, fy, 0, 0);
    if (fy > 0) {
      l.linea(0, _cabeza + fy, s.width, _cabeza + fy, color: 0x888888);
    }
    if (fx > 0) {
      l.linea(_margen + fx, 0, _margen + fx, s.height, color: 0x888888);
    }

    // Las cabeceras.
    int c(Color x) => x.toARGB32() & 0xFFFFFF;
    final fondo = c(AppColors.surfaceGrey),
        activo = c(AppColors.lineStrong),
        raya = c(AppColors.lineStrong);
    final tinta = c(AppColors.text), sel = seleccion;
    final letra = Letra(familia: 'Arial', cuerpo: 11, color: tinta);
    l.rect(0, 0, s.width, _cabeza, relleno: fondo);
    l.rect(0, 0, _margen, s.height, relleno: fondo);
    void cabeceras(Sitios t, int fijas, double fijo, double d, double largo,
        bool deFilas) {
      void una(int i, double a) {
        final w = t.tamanos[i] * z;
        final si =
            deFilas ? i >= sel.f1 && i <= sel.f2 : i >= sel.c1 && i <= sel.c2;
        final n = deFilas ? '${i + 1}' : letraColumna(i);
        if (deFilas) {
          if (si) l.rect(0, a, _margen, w, relleno: activo);
          l.linea(0, a + w, _margen, a + w, color: raya);
          if (w > 9) {
            l.textoEn(n, _margen / 2, a + w / 2 - 6.7, letra, Alinea.centro);
          }
        } else {
          if (si) l.rect(a, 0, w, _cabeza, relleno: activo);
          l.linea(a + w, 0, a + w, _cabeza, color: raya);
          if (w > 9) {
            l.textoEn(n, a + w / 2, _cabeza / 2 - 6.7, letra, Alinea.centro);
          }
        }
      }

      final m = deFilas ? _cabeza : _margen;
      void suelto() {
        final a0 = math.max(fijas, t.en((d + fijo) / z)),
            b0 = t.en((d + largo) / z);
        for (final i in a0 <= b0 ? t.vistas(a0, b0) : const <int>[]) {
          una(i, m + t.inicio(i) * z - d);
        }
      }

      deFilas
          ? l.recortado(0, m + fijo, _margen, largo, suelto)
          : l.recortado(m + fijo, 0, largo, _cabeza, suelto);
      for (final i in fijas > 0 ? t.vistas(0, fijas - 1) : const <int>[]) {
        una(i, m + t.inicio(i) * z);
      }
    }

    cabeceras(_x, h.columnasFijas, fx, _dx, s.width, false);
    cabeceras(_y, h.filasFijas, fy, _dy, s.height, true);
    l.rect(0, 0, _margen, _cabeza, relleno: fondo, borde: raya);
    if (_tamano case final t?) {
      final x = _que == _Arrastre.ancho
          ? _margen +
              (_x.inicio(_cual) + t) * z -
              (_cual < h.columnasFijas ? 0 : _dx)
          : null;
      final y = _que == _Arrastre.alto
          ? _cabeza +
              (_y.inicio(_cual) + t) * z -
              (_cual < h.filasFijas ? 0 : _dy)
          : null;
      if (x != null) l.linea(x, 0, x, s.height, color: _marca, aRayas: true);
      if (y != null) l.linea(0, y, s.width, y, color: _marca, aRayas: true);
    }
  }

  /// Las celdas que caen en un trozo de la vista. [dx], [dy]: qué punto de la hoja está en su esquina.
  void _celdas(
      Lienzo l, double x, double y, double w, double al, double dx, double dy) {
    final h = _hoja, z = _zoom;
    double px(double v) => x + v * z - dx;
    double py(double v) => y + v * z - dy;
    final cs = _x.vistas(_x.en(dx / z), _x.en((dx + w) / z)).toList();
    final fs = _y.vistas(_y.en(dy / z), _y.en((dy + al) / z)).toList();
    final sel = seleccion;
    PintaHoja(h).celdas(l, x, y, w, al, dx, dy, z,
        activa: _sucio ? (_f, _c) : null, escrito: _barra.text);
    // Notas, listas y filtro.
    for (final f in fs) {
      for (final c in cs) {
        final k = Hoja.clave(f, c);
        final d = px(_x.fin(c)), b = py(_y.inicio(f)), e = py(_y.fin(f));
        if (h.notas.containsKey(k)) {
          l.poligono([(d - 8 * z, b), (d, b), (d, b + 8 * z)],
              relleno: 0xE65100);
        }
        final filtro = h.filtro != null &&
            f == h.filtro!.f1 &&
            c >= h.filtro!.c1 &&
            c <= h.filtro!.c2;
        if (filtro || f == _f && c == _c && h.listas.en(f, c) != null) {
          final si = filtro && (h.filtrados[c]?.isNotEmpty ?? false);
          final m = (b + e) / 2;
          l.rect(d - 20 * z, m - 8 * z, 16 * z, 16 * z,
              relleno: si ? _marca : 0xFFFFFF, borde: 0x999999, radio: 3 * z);
          l.poligono([
            (d - 16 * z, m - 2 * z),
            (d - 8 * z, m - 2 * z),
            (d - 12 * z, m + 3 * z)
          ], relleno: si ? 0xFFFFFF : 0x444444);
        }
      }
    }
    // Lo elegido.
    // Una columna entera mide millones de puntos: se dibuja lo que cae a la vista.
    (double, double, double, double) hueco(Zona s) => (
          math.max(x - 20, px(_x.inicio(s.c1))),
          math.max(y - 20, py(_y.inicio(s.f1))),
          math.min(x + w + 20, px(_x.fin(s.c2))),
          math.min(y + al + 20, py(_y.fin(s.f2)))
        );
    void marco(Zona s, {bool lleno = false, bool rayas = false}) {
      final (a, b, c, d) = hueco(s);
      if (c < a || d < b) return;
      if (lleno) l.rect(a, b, c - a, d - b, relleno: _marca, opaco: .12);
      l.poligono([(a, b), (c, b), (c, d), (a, d)],
          borde: _marca, grueso: rayas ? 1.5 : 2, aRayas: rayas);
    }

    if (_edita && _grafico == null) {
      marco(sel, lleno: !sel.unica);
      if (!_sucio && !_tactil) {
        final a = px(_tirador.dx), b = py(_tirador.dy);
        l.rect(a - 4, b - 4, 8, 8, relleno: _marca, borde: 0xFFFFFF);
      }
      if (_hasta case final t?) marco(t, rayas: true);
      if (_copiado case final r?) marco(r.zona, rayas: true);
    }
    // Las celdas que usa la fórmula que se está escribiendo, cada una de un color.
    if (_sucio && _barra.text.startsWith('=')) {
      final n = Nodo.lee(_barra.text) ?? Nodo.lee('${_barra.text})');
      var i = 0;
      for (final x in n?.dentro ?? const <Nodo>[]) {
        final r = switch (x) {
          Ref r when r.hoja == null => Zona.celda(r.fila, r.columna),
          Rango r when r.a.hoja == null =>
            Zona.entre(r.a.fila, r.a.columna, r.b.fila, r.b.columna),
          _ => null
        };
        if (r == null) continue;
        final k = coloresSerie[i++ % coloresSerie.length];
        final (a, b, c, d) = hueco(r);
        if (c < a || d < b) continue;
        l.rect(a, b, c - a, d - b, relleno: k, opaco: .1);
        l.rect(a, b, c - a, d - b, borde: k, grueso: 1.5);
      }
    }
    for (final (i, g0) in h.graficos.indexed) {
      final g = i == _grafico && _movido != null ? _movido! : g0;
      final a = px(g.x), b = py(g.y), gw = g.ancho * z, gh = g.alto * z;
      if (a > x + w || b > y + al || a + gw < x || b + gh < y) continue;
      l.rect(a, b, gw, gh,
          relleno: 0xFFFFFF,
          borde: i == _grafico ? _marca : _raya,
          grueso: i == _grafico ? 2 : 1);
      l.recortado(a, b, gw, gh,
          () => h.graficoDe(g).dibuja(l, a, b, gw, gh, escala: z * 1.2));
      if (i == _grafico && _edita) {
        l.rect(a + gw - 6, b + gh - 6, 12, 12,
            relleno: _marca, borde: 0xFFFFFF);
      }
    }
  }

  /// Las celdas a la vista, para un lector de pantalla.
  List<(Rect, String)> _voz(Size s) {
    final out = <(Rect, String)>[];
    final cs =
        _x.vistas(_x.en(_dx / _zoom), _x.en((_dx + s.width) / _zoom)).toList();
    for (final f
        in _y.vistas(_y.en(_dy / _zoom), _y.en((_dy + s.height) / _zoom))) {
      for (final c in cs) {
        final t = _hoja.visto(f, c);
        if (t.isEmpty && (f != _f || c != _c)) continue;
        out.add((
          Rect.fromLTRB(
              _margen + _x.inicio(c) * _zoom - _dx,
              _cabeza + _y.inicio(f) * _zoom - _dy,
              _margen + _x.fin(c) * _zoom - _dx,
              _cabeza + _y.fin(f) * _zoom - _dy),
          '${letraColumna(c)}${f + 1}: ${t.isEmpty ? 'vacía' : t}'
        ));
      }
    }
    return out;
  }

  /// La suma de lo elegido. En una columna entera cuesta: se guarda.
  (Hoja, Zona)? _deResumen;
  var _resumen = '';
  String _resume(Zona z) {
    var s = 0.0, n = 0, llenas = 0;
    (int, int)? primera;
    for (final (f, c, _) in _hoja.escritas(z)) {
      final v = _hoja.valor(f, c);
      if (v != null && v != '') llenas++;
      if (v is! double) continue;
      s += v;
      n++;
      primera ??= (f, c);
    }
    if (primera == null) return llenas == 0 ? '' : 'Celdas: $llenas';
    final u = _hoja.unidad(primera.$1, primera.$2);
    String e(double v) => escribirNumero(v, unidad: u);
    return 'Suma: ${e(s)} · Promedio: ${e(s / n)} · Celdas: $llenas';
  }

  Widget _pie() {
    final z = seleccion;
    if (!identical(_deResumen?.$1, _hoja) || _deResumen?.$2 != z) {
      _deResumen = (_hoja, z);
      _resumen = z.unica ? '' : _resume(z);
    }

    return SizedBox(
      height: 40,
      child: Row(children: [
        Expanded(
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final (i, h) in _libro.hojas.indexed)
              Padding(
                padding: const EdgeInsets.only(right: 4, top: 4),
                child: InkWell(
                  onTap: () => i == _libro.actual
                      ? _menuHoja()
                      : _conLibro((l) => l.ver(i)),
                  onLongPress: i == _libro.actual ? _menuHoja : null,
                  onSecondaryTap: i == _libro.actual ? _menuHoja : null,
                  child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color:
                              i == _libro.actual ? AppColors.surfaceGrey : null,
                          border: Border(
                              top: BorderSide(
                                  width: 3,
                                  color: h.colorPestana != null
                                      ? colorDe(h.colorPestana!)
                                      : i == _libro.actual
                                          ? AppColors.text
                                          : Colors.transparent))),
                      child: Row(children: [
                        Text(h.titulo, style: const TextStyle(fontSize: 13)),
                        if (i == _libro.actual && _edita)
                          const IconoLili(Icons.expand_less, size: 14),
                      ])),
                ),
              ),
            if (_edita)
              Boton('Hoja nueva', () => _conLibro((l) => l.anade()),
                  icono: Icons.add),
          ]),
        ),
        Flexible(
            child: Text(_resumen,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: AppColors.muted))),
      ]),
    );
  }

  Future<void> _menuHoja() async {
    if (!_edita) return;
    final l = _libro;
    final r = await showModalBottomSheet<VoidCallback>(
        context: context,
        builder: (ctx) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              for (final o in [
                Orden('Cambiar el nombre…', () async {
                  final t = await pedirTexto(context,
                      titulo: 'Nombre de la hoja',
                      pista: 'Gastos',
                      boton: 'Cambiar',
                      inicial: l.hoja.titulo);
                  if (t != null) _conLibro((l) => l.renombra(t));
                }),
                Orden('Duplicar', () => _conLibro((l) => l.duplica())),
                Orden('Color de la pestaña…', () async {
                  final c = await elegirColor(
                      context, 'Color de la pestaña', l.hoja.colorPestana,
                      ninguno: 'Sin color');
                  if (c != null) _con((h) => h.con(colorPestana: c.$1));
                }),
                if (l.actual > 0)
                  Orden('Mover a la izquierda',
                      () => _conLibro((l) => l.mueve(-1))),
                if (l.actual < l.hojas.length - 1)
                  Orden(
                      'Mover a la derecha', () => _conLibro((l) => l.mueve(1))),
                if (l.hojas.length > 1)
                  Orden('Borrar la hoja', () => _conLibro((l) => l.quita())),
              ])
                ListTile(
                    title: Text(o.texto),
                    onTap: () => Navigator.pop(ctx, o.alTocar)),
            ])));
    r?.call();
  }

  /// Para las pruebas: el centro de una celda en la pantalla.
  @visibleForTesting
  Offset centroDe(int f, int c) {
    final b = _lienzo.currentContext!.findRenderObject()! as RenderBox;
    double q(Sitios s, int i) => (s.inicio(i) + s.fin(i)) / 2 * _zoom;
    return b.localToGlobal(Offset(
        _margen + q(_x, c) - (c < _hoja.columnasFijas ? 0 : _dx),
        _cabeza + q(_y, f) - (f < _hoja.filasFijas ? 0 : _dy)));
  }
}
