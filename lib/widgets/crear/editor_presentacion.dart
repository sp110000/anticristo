// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/crear/editor_presentacion.dart
//
// La lámina se edita sobre ella misma: tocar elige un objeto, arrastrar lo mueve, los
// tiradores lo agrandan y lo giran, y otro toque escribe dentro.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_colors.dart';
import '../../services/crear/edicion.dart';
import '../../services/crear/estilo.dart';
import '../../services/crear/formula.dart';
import '../../services/crear/grafico.dart';
import '../../services/crear/obra.dart';
import '../../services/crear/presentacion.dart';
import '../icono_lili.dart';
import 'barra.dart';
import 'dialogo_grafico.dart';
import 'escritura.dart';
import 'lienzo_pantalla.dart';
import 'ordenes.dart';
import 'pase.dart';

const _marca = 0x257DE0;

/// De dónde se tira: -1, el lado de menos; 1, el de más; 0, ese lado no se mueve.
typedef _Tirador = (int, int);
const _tiradores = <_Tirador>[
  (-1, -1), (1, -1), (1, 1), (-1, 1), (0, -1), (1, 0), (0, 1), (-1, 0) //
];

enum _Gesto { nada, mueve, tira, gira, marco, texto, dibuja, columna, vista }

class EditorPresentacion extends StatefulWidget {
  final Presentacion presentacion;

  /// `null` mientras escribe el modelo.
  final void Function(Presentacion p, {bool tecleo})? alCambiar;
  final VoidCallback? deshacer, rehacer;
  const EditorPresentacion(
      {super.key,
      required this.presentacion,
      this.alCambiar,
      this.deshacer,
      this.rehacer});

  @override
  State<EditorPresentacion> createState() => EditorPresentacionState();
}

class EditorPresentacionState extends State<EditorPresentacion> {
  final _foco = FocusNode(debugLabel: 'lámina'),
      _focoTexto = FocusNode(debugLabel: 'texto de la lámina'),
      _focoNotas = FocusNode(debugLabel: 'notas');
  final _parpadeo = Parpadeo();
  final _lienzo = GlobalKey();
  final _tira = ScrollController();
  final _notas = TextEditingController();
  int _i = 0;
  Set<int> _sel = {};

  /// El texto que se está escribiendo, de la pieza elegida.
  Edicion? _e;
  bool _verNotas = true;
  double _zoom = 1;
  Offset _corre = Offset.zero;
  Size _hueco = Size.zero;
  bool _dibujando = false;

  /// La de verdad mientras quien la guarda no nos devuelve la suya: así dos cambios
  /// seguidos parten uno del otro.
  late Presentacion _p = widget.presentacion;
  Lamina get _l => _p.laminas[_i];
  Tema get _t => _p.temaDe(_i);
  bool get _edita => widget.alCambiar != null;
  Pieza? get _una => _sel.length == 1 ? _l.piezas[_sel.first] : null;
  @visibleForTesting
  int get lamina => _i;
  @visibleForTesting
  Set<int> get elegidas => _sel;
  @visibleForTesting
  Edicion? get edicion => _e;
  static final _medidor = LienzoPantalla(Canvas(ui.PictureRecorder()));

  @override
  void initState() {
    super.initState();
    _notas.text = _l.notas;
    _focoTexto.addListener(
        () => _focoTexto.hasFocus ? _parpadeo.empieza() : _parpadeo.para());
  }

  @override
  void didUpdateWidget(EditorPresentacion oldWidget) {
    super.didUpdateWidget(oldWidget);
    _p = widget.presentacion;
    // El modelo escribe la última.
    if (!_edita) _i = _p.laminas.length - 1;
    if (_i >= _p.laminas.length) _i = _p.laminas.length - 1;
    if (_sel.any((k) => k >= _l.piezas.length)) {
      _sel = {};
      _e = null;
    }
    if (_e case final e?) {
      final t = _una?.texto ?? const [];
      if (t.isEmpty || !(_una?.conTexto ?? false)) {
        _e = null;
      } else if (!identical(t, e.parrafos)) {
        _e = Edicion(t, const Sitio(0, 0)).elige(e.ancla, e.cursor);
      }
    }
    if (!_focoNotas.hasFocus && _notas.text != _l.notas) _notas.text = _l.notas;
  }

  @override
  void dispose() {
    for (final f in [_foco, _focoTexto, _focoNotas]) {
      f.dispose();
    }
    _parpadeo.dispose();
    _tira.dispose();
    _notas.dispose();
    super.dispose();
  }

  // ─────────────────────────────── Cambios ───────────────────────────────

  void _da(Presentacion p, {bool tecleo = false}) {
    if (!_edita) return;
    _p = p;
    widget.alCambiar!(p, tecleo: tecleo);
  }

  void _lamina(Lamina l, {bool tecleo = false}) =>
      _da(_p.con(laminas: [..._p.laminas]..[_i] = l), tecleo: tecleo);

  /// Una caja que crece mide lo que mide su texto.
  Pieza _ajusta(Pieza p) => p.crece && p.conTexto && p.texto.isNotEmpty
      ? p.con(h: Acomodo(_medidor, p, _t).alto)
      : p;

  void _piezas(Pieza Function(Pieza) f, {bool tecleo = false}) => _lamina(
      _l.con(piezas: [
        for (final (k, p) in _l.piezas.indexed)
          _sel.contains(k) ? _ajusta(f(p)) : p
      ]),
      tecleo: tecleo);

  void _texto(Edicion e, {bool tecleo = false}) {
    final p = _una;
    if (p == null || !_edita) return;
    // En una tabla no caben párrafos fuera de ella.
    if (p.tabla != null && e.parrafos.length != 1) {
      final t = e.parrafos.where((x) => x.tabla != null).firstOrNull;
      if (t == null) return _borra();
      e = Edicion([t], const Sitio(0, 0)).elige(e.cursor, e.cursor);
    } else if (p.tabla != null && e.parrafos.first.tabla == null) {
      return _borra();
    } else if (p.tabla == null &&
        e.parrafos.any((x) => x.tabla != null || !x.tipo.conTexto)) {
      // Lo pegado de una hoja o un documento: su texto.
      e = Edicion([
        for (final x in e.parrafos)
          if (x.tabla case final t?)
            for (final f in t.filas)
              Parrafo(TipoParrafo.texto,
                  [for (final c in f) c.rico.texto].join('\t'))
          else if (x.tipo.conTexto)
            x
      ], const Sitio(0, 0))
          .elige(e.cursor, e.cursor);
    }
    final cambia = !identical(e.parrafos, p.texto);
    setState(() => _e = e);
    if (_focoTexto.hasFocus) _parpadeo.empieza();
    if (cambia) {
      _lamina(
          _l.conPieza(
              _sel.first,
              _ajusta(p.con(texto: [
                for (final x in e.parrafos)
                  // Solo hay texto y listas: un pegado con títulos se queda en texto.
                  x.tabla != null ||
                          x.tipo.esLista ||
                          x.tipo == TipoParrafo.texto
                      ? x
                      : x.con(tipo: TipoParrafo.texto)
              ]))),
          tecleo: tecleo);
      // Lo de fuera y lo de dentro son la misma lista, para no perder el cursor.
      final t = _l.piezas[_sel.first].texto;
      if (t.length == e.parrafos.length) {
        _e = Edicion(t, e.cursor, e.ancla, e.proxima);
      }
    }
  }

  /// A lo que se escribe, o a todo el texto de lo elegido.
  void _con(Edicion Function(Edicion) f) {
    if (_e case final e?) {
      _texto(f(e));
      _focoTexto.requestFocus();
      return;
    }
    _piezas((p) {
      if (!p.conTexto || p.texto.isEmpty) return p;
      final e = Edicion(p.texto, const Sitio(0, 0));
      final x = p.escrita ? f(e.todo).parrafos : f(e).parrafos;
      return p.con(texto: x);
    });
  }

  void _escribe(int k, {bool todo = false, Sitio? en}) {
    var p = _l.piezas[k];
    if (!p.conTexto || !_edita) return;
    if (p.texto.isEmpty) {
      p = p.con(texto: const [Parrafo.vacio()]);
      _lamina(_l.conPieza(k, p));
    }
    final e = Edicion(p.texto, const Sitio(0, 0));
    setState(() {
      _sel = {k};
      _e = todo ? e.todo : e.va(en ?? e.finDe(p.texto.length - 1));
    });
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _focoTexto.requestFocus());
  }

  void _deja() {
    if (_e == null) return;
    final p = _una;
    setState(() => _e = null);
    // Una caja sin nada escrito no se queda.
    if (p != null && p.crece && p.tabla == null && !p.escrita) _borra();
  }

  void _elige(Set<int> s) {
    if (_e != null && !setEquals(s, _sel)) _deja();
    setState(() {
      _sel = {
        for (final k in s)
          if (k < _l.piezas.length)
            for (final (j, p) in _l.piezas.indexed)
              if (j == k || p.grupo != 0 && p.grupo == _l.piezas[k].grupo) j
      };
    });
  }

  void _ve(int i) {
    if (i < 0 || i >= _p.laminas.length) return;
    _deja();
    setState(() {
      _i = i.clamp(0, _p.laminas.length - 1);
      _sel = {};
      _notas.text = _l.notas;
    });
  }

  void _borra() {
    final s = _sel;
    setState(() {
      _sel = {};
      _e = null;
    });
    _lamina(_l.con(piezas: [
      for (final (k, p) in _l.piezas.indexed)
        if (!s.contains(k)) p
    ]));
    _foco.requestFocus();
  }

  void _pone(List<Pieza> ps, {bool escribe = false}) {
    _deja();
    final n = _l.piezas.length;
    _lamina(_l.con(piezas: [..._l.piezas, for (final p in ps) _ajusta(p)]));
    setState(() => _sel = {for (var k = 0; k < ps.length; k++) n + k});
    escribe
        ? WidgetsBinding.instance.addPostFrameCallback((_) => _escribe(n))
        : _foco.requestFocus();
  }

  // ─────────────────────────────── Portapapeles ───────────────────────────────

  static List<Pieza> _copiadas = const [];
  static String _copiado = '';

  void _copia() {
    if (_e != null) return Portapapeles.pon(_e!);
    if (_sel.isEmpty) return;
    _copiadas = [for (final k in _sel.toList()..sort()) _l.piezas[k]];
    _copiado = [for (final p in _copiadas) p.llano].join('\n');
    // Aunque no haya texto, lo de antes ya no es lo último copiado.
    unawaited(Clipboard.setData(ClipboardData(text: _copiado)));
  }

  void _corta() {
    _copia();
    _e != null ? _con((e) => e.borra()) : _borra();
  }

  Future<void> _pega() async {
    if (_e != null) {
      final e = await Portapapeles.pega(() => _e!);
      if (e != null && mounted) _texto(e);
      return;
    }
    String? t;
    try {
      t = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      // Sin permiso para leerlo: lo copiado aquí.
    }
    if (!mounted) return;
    if (_copiadas.isNotEmpty && (t == null || t.isEmpty || t == _copiado)) {
      return _repite(_copiadas);
    }
    if (t != null && t.trim().isNotEmpty) {
      final c =
          const Edicion([Parrafo.vacio()], Sitio(0, 0)).pegaTexto(t).parrafos;
      final tabla = c.where((x) => x.tabla != null).firstOrNull;
      _pone([
        tabla != null
            ? Pieza.tabla(
                _p.ancho * .15, _p.alto * .3, _p.ancho * .7, tabla.tabla!)
            : Pieza(_p.ancho * .2, _p.alto * .35, _p.ancho * .6, 30, texto: c)
      ]);
    }
  }

  void _repite(List<Pieza> ps) {
    final g = _l.piezas.fold(0, (m, p) => math.max(m, p.grupo));
    _pone([
      for (final p in ps)
        p.con(
            x: p.x + 16,
            y: p.y + 16,
            papel: Papel.libre,
            grupo: p.grupo == 0 ? 0 : p.grupo + g,
            texto: p.papel == Papel.libre ? null : _suelto(p))
    ]);
  }

  /// El texto de un hueco del diseño, con su aspecto dicho para vivir fuera de él.
  List<Parrafo> _suelto(Pieza p) {
    final a = _t.formasDe(p)[TipoParrafo.texto]!,
        b = _t.formasDe(p.con(papel: Papel.libre))[TipoParrafo.texto]!;
    return [
      for (final x in p.texto)
        x.con(
            rico: Rico([
          for (final r in x.rico.tramos)
            Tramo(r.t, r.letra.sobre(a.letra).menos(b.letra))
        ]))
    ];
  }

  // ─────────────────────────────── Medidas ───────────────────────────────

  double get _k =>
      math.max(
          .05,
          math.min(
              (_hueco.width - 24) / _p.ancho, (_hueco.height - 24) / _p.alto)) *
      _zoom;
  Offset get _origen =>
      Offset((_hueco.width - _p.ancho * _k) / 2,
          (_hueco.height - _p.alto * _k) / 2) +
      _corre;
  Offset _dentro(Offset p) => (p - _origen) / _k;
  Offset _fuera(double x, double y) => _origen + Offset(x, y) * _k;

  Offset _global(Offset p) =>
      (_lienzo.currentContext!.findRenderObject()! as RenderBox)
          .localToGlobal(p);
  @visibleForTesting
  Offset puntoDe(double x, double y) => _global(_fuera(x, y));

  void _acerca(double z, [Offset? en]) => setState(() {
        final c = en ?? _hueco.center(Offset.zero), d = _dentro(c);
        _zoom = z.clamp(1, 8);
        _corre = _zoom == 1 ? Offset.zero : _corre + c - _fuera(d.dx, d.dy);
      });

  /// Dónde está cada tirador de la pieza elegida, en la pantalla.
  Map<_Tirador, Offset> _asas(Pieza p) {
    if (p.esLinea) {
      final [(a, b), (c, d)] = p.contorno;
      return {(-1, -1): _fuera(a, b), (1, 1): _fuera(c, d)};
    }
    final solo = p.crece || p.tabla != null;
    return {
      for (final (h, v) in _tiradores)
        if (!solo || v == 0)
          (h, v): () {
            final (x, y) =
                p.conGiro(p.x + p.w * (h + 1) / 2, p.y + p.h * (v + 1) / 2);
            return _fuera(x, y);
          }()
    };
  }

  Offset _asaGiro(Pieza p) {
    final (x, y) = p.conGiro(p.x + p.w / 2, p.y - 26 / _k);
    return _fuera(x, y);
  }

  int? _piezaEn(Offset p) {
    final d = _dentro(p);
    for (var k = _l.piezas.length - 1; k >= 0; k--) {
      if (_l.piezas[k].contiene(d.dx, d.dy, 4 / _k)) return k;
    }
    return null;
  }

  /// La pieza de ese punto. Si no es la que se escribe, esa se deja antes: una caja vacía
  /// desaparece y las demás cambian de número.
  int? _tocada(Offset p) {
    final k = _piezaEn(p);
    if (_e == null || _sel.contains(k)) return k;
    _deja();
    return _piezaEn(p);
  }

  // ─────────────────────────────── Gestos ───────────────────────────────

  _Gesto _g = _Gesto.nada;
  Offset _baja = Offset.zero, _hasta = Offset.zero;
  bool _dedo = false, _mayus = false, _movio = false;
  _Tirador _tirador = (0, 0);
  List<Pieza> _antes = const [];
  List<Offset> _trazo = [];
  final _guias = <(bool vertical, double donde)>[];
  int _toques = 0, _columna = 0;
  Duration _hora = Duration.zero;
  double _zoomAntes = 1;

  void _alBajar(PointerDownEvent e) {
    if (!_edita) return;
    _baja = e.localPosition;
    _dedo = e.kind == PointerDeviceKind.touch;
    _mayus = HardwareKeyboard.instance.isShiftPressed ||
        HardwareKeyboard.instance.isControlPressed;
    _toques = e.timeStamp - _hora < const Duration(milliseconds: 400) &&
            (e.localPosition - _hasta).distance < 12
        ? _toques + 1
        : 1;
    _hora = e.timeStamp;
    _hasta = e.localPosition;
    _movio = false;
  }

  void _alEmpezar(ScaleStartDetails d) {
    if (!_edita || d.pointerCount > 1) {
      _g = _Gesto.vista;
      _zoomAntes = _zoom;
      _hasta = d.localFocalPoint;
      return;
    }
    _movio = true;
    _antes = _l.piezas;
    _guias.clear();
    if (_dibujando) {
      _g = _Gesto.dibuja;
      _trazo = [_baja];
      return;
    }
    final una = _una, cerca = _dedo ? 24.0 : 9.0;
    if (una != null && _e == null) {
      if (!una.esLinea && (_asaGiro(una) - _baja).distance < cerca) {
        _g = _Gesto.gira;
        return;
      }
      final t = _asas(una).entries.toList()
        ..sort((a, b) =>
            (a.value - _baja).distance.compareTo((b.value - _baja).distance));
      if (t.isNotEmpty && (t.first.value - _baja).distance < cerca) {
        _g = _Gesto.tira;
        _tirador = t.first.key;
        return;
      }
    }
    final k = _tocada(_baja);
    if (una?.tabla != null && k == _sel.first) {
      final a = Acomodo(_medidor, una!, _t), q = _dentro(_baja);
      final (x, y) = una.sinGiro(q.dx, q.dy);
      final c = a.m.columnaEn(
          0, (x - a.x) / a.k, (y - a.y) / a.k, (_dedo ? 14 : 5) / _k);
      if (c != null) {
        _g = _Gesto.columna;
        _columna = c.$2;
        return;
      }
    }
    if (_e != null && k != null && _sel.contains(k)) {
      _g = _Gesto.texto;
      final q = _dentro(_baja);
      _texto(_e!.va(Acomodo(_medidor, una!, _t).en(q.dx, q.dy)));
      return;
    }
    if (k == null) {
      _deja();
      // Con la lámina ampliada, un dedo la mueve.
      _g = _dedo && _zoom > 1 ? _Gesto.vista : _Gesto.marco;
      _zoomAntes = _zoom;
      return;
    }
    if (!_sel.contains(k)) _elige(_mayus ? {..._sel, k} : {k});
    _g = _Gesto.mueve;
  }

  void _alMover(ScaleUpdateDetails d) {
    final p = d.localFocalPoint, q = _dentro(p), q0 = _dentro(_baja);
    final dx = q.dx - q0.dx, dy = q.dy - q0.dy;
    switch (_g) {
      case _Gesto.vista:
        final c = _dentro(_hasta);
        setState(() {
          _zoom = (_zoomAntes * d.scale).clamp(1, 8);
          _corre = _zoom == 1 ? Offset.zero : _corre + p - _fuera(c.dx, c.dy);
        });
      case _Gesto.dibuja:
        if ((p - _trazo.last).distance > 2) setState(() => _trazo.add(p));
      case _Gesto.marco:
        setState(() => _hasta = p);
      case _Gesto.texto:
        final s = Acomodo(_medidor, _una!, _t).en(q.dx, q.dy);
        if (s != _e!.cursor) _texto(_e!.va(s, extiende: true));
      case _Gesto.mueve:
        final (mx, my) = _imanes(dx, dy);
        _pinta(((k, p) => p.con(x: p.x + mx, y: p.y + my)));
      case _Gesto.gira:
        final x = _antes[_sel.first];
        final a = math.atan2(q.dy - x.y - x.h / 2, q.dx - x.x - x.w / 2) *
                180 /
                math.pi +
            90;
        // Se queda en los ángulos redondos si pasa cerca.
        final r = (a / 15).round() * 15.0;
        _pinta((k, p) =>
            p.con(giro: ((_mayus || (a - r).abs() < 3 ? r : a) % 360)));
      case _Gesto.columna:
        final x = _antes[_sel.first], t = x.tabla!;
        final par = t.anchos[_columna] + t.anchos[_columna + 1];
        final double a = (t.anchos[_columna] + dx / x.w)
            .clamp(math.min(.04, par / 2), par - math.min(.04, par / 2));
        _pinta((k, p) => p.con(texto: [
              p.texto.first.con(
                  tabla: t.con(
                      anchos: [...t.anchos]
                        ..[_columna] = a
                        ..[_columna + 1] = par - a))
            ]));
      case _Gesto.tira:
        _pinta((k, p) => _estira(p, q));
      case _Gesto.nada:
        break;
    }
  }

  void _pinta(Pieza Function(int, Pieza) f) => _lamina(
      _l.con(piezas: [
        for (final (k, p) in _antes.indexed)
          _sel.contains(k) ? _ajusta(f(k, p)) : p
      ]),
      tecleo: true);

  Pieza _estira(Pieza p, Offset q) {
    final (h, v) = _tirador;
    if (p.esLinea) {
      final [(a, b), (c, d)] = p.contorno;
      var (x1, y1, x2, y2) = (a, b, c, d);
      var x = q.dx, y = q.dy;
      final (fx, fy) = h < 0 ? (x2, y2) : (x1, y1);
      // Recta del todo si casi lo está, o con mayúsculas.
      if ((x - fx).abs() < 5 / _k ||
          _mayus && (x - fx).abs() < (y - fy).abs()) {
        x = fx;
      } else if ((y - fy).abs() < 5 / _k || _mayus) {
        y = fy;
      }
      if (h < 0) {
        (x1, y1) = (x, y);
      } else {
        (x2, y2) = (x, y);
      }
      return p.con(
          x: math.min(x1, x2),
          y: math.min(y1, y2),
          w: (x2 - x1).abs(),
          h: (y2 - y1).abs(),
          espejoH: x2 < x1,
          espejoV: y2 < y1);
    }
    final (px, py) = p.sinGiro(q.dx, q.dy);
    var (i, a, d, b) = (p.x, p.y, p.x + p.w, p.y + p.h);
    const min = 8.0;
    if (h < 0) i = math.min(px, d - min);
    if (h > 0) d = math.max(px, i + min);
    if (v < 0) a = math.min(py, b - min);
    if (v > 0) b = math.max(py, a + min);
    // Una foto no se deforma por las esquinas.
    if (h != 0 && v != 0 && (p.imagen != null || _mayus) && p.h > 0) {
      final e = math.max((d - i) / p.w, (b - a) / p.h);
      final w = p.w * e, alto = p.h * e;
      h < 0 ? i = d - w : d = i + w;
      v < 0 ? a = b - alto : b = a + alto;
    }
    // El lado contrario no se mueve, aunque esté girada.
    final (cx, cy) = p.conGiro((i + d) / 2, (a + b) / 2);
    final w = d - i, alto = b - a;
    return p.con(x: cx - w / 2, y: cy - alto / 2, w: w, h: alto);
  }

  /// Se pega a los bordes y centros de la lámina y de las demás piezas.
  (double, double) _imanes(double dx, double dy) {
    _guias.clear();
    var i = double.infinity, a = i, d = -i, b = -i;
    for (final k in _sel) {
      final p = _antes[k];
      i = math.min(i, p.x + dx);
      a = math.min(a, p.y + dy);
      d = math.max(d, p.x + p.w + dx);
      b = math.max(b, p.y + p.h + dy);
    }
    final xs = [0.0, _p.ancho / 2, _p.ancho], ys = [0.0, _p.alto / 2, _p.alto];
    for (final (k, p) in _antes.indexed) {
      if (_sel.contains(k) || p.giro != 0) continue;
      xs.addAll([p.x, p.x + p.w / 2, p.x + p.w]);
      ys.addAll([p.y, p.y + p.h / 2, p.y + p.h]);
    }
    (double, double?) mejor(List<double> mios, List<double> suyos) {
      var m = 6 / _k, r = 0.0;
      double? guia;
      for (final x in mios) {
        for (final y in suyos) {
          if ((y - x).abs() < m) {
            m = (y - x).abs();
            r = y - x;
            guia = y;
          }
        }
      }
      return (r, guia);
    }

    final (mx, gx) = mejor([i, (i + d) / 2, d], xs);
    final (my, gy) = mejor([a, (a + b) / 2, b], ys);
    if (gx != null) _guias.add((true, gx));
    if (gy != null) _guias.add((false, gy));
    return (dx + mx, dy + my);
  }

  void _alSoltar(ScaleEndDetails _) {
    if (_g == _Gesto.marco && _movio) {
      final r = Rect.fromPoints(_dentro(_baja), _dentro(_hasta));
      _elige({
        if (_mayus) ..._sel,
        for (final (k, p) in _l.piezas.indexed)
          if (r.contains(Offset(p.x, p.y)) &&
              r.contains(Offset(p.x + p.w, p.y + p.h)))
            k
      });
    }
    if (_g == _Gesto.dibuja && _trazo.length > 1) {
      final q = [for (final p in _trazo) _dentro(p)];
      final x0 = q.map((p) => p.dx).reduce(math.min),
          x1 = q.map((p) => p.dx).reduce(math.max),
          y0 = q.map((p) => p.dy).reduce(math.min),
          y1 = q.map((p) => p.dy).reduce(math.max);
      final w = math.max(1.0, x1 - x0), h = math.max(1.0, y1 - y0);
      _lamina(_l.con(piezas: [
        ..._l.piezas,
        Pieza(x0, y0, w, h,
            forma: FormaPieza.libre,
            borde: _t.acentos.first,
            grueso: 3,
            trazo: [for (final p in q) ((p.dx - x0) / w, (p.dy - y0) / h)])
      ]));
    }
    setState(() {
      _g = _Gesto.nada;
      _trazo = [];
      _guias.clear();
    });
  }

  void _alTocar(Offset p) {
    if (!_edita || _dibujando) return;
    final k = _tocada(p), q = _dentro(p);
    if (k == null) {
      _deja();
      _elige({});
      _foco.requestFocus();
      return;
    }
    if (_mayus && _e == null) {
      _elige(_sel.contains(k) ? ({..._sel}..remove(k)) : {..._sel, k});
      _foco.requestFocus();
      return;
    }
    final x = _l.piezas[k];
    if (_e != null && _sel.contains(k)) {
      final s = Acomodo(_medidor, x, _t).en(q.dx, q.dy);
      if (_toques == 2) {
        final (a, b) = _e!.palabraEn(s);
        _texto(_e!.elige(a, b));
      } else if (_toques > 2) {
        _texto(_e!.elige(s.en(0), s.en(1 << 30)));
      } else {
        _texto(_e!.va(s));
      }
      _focoTexto.requestFocus();
      return;
    }
    final ya = _sel.length == 1 && _sel.contains(k);
    // En un hueco vacío se escribe al primer toque.
    if (x.conTexto &&
        (ya || _toques > 1 || !x.escrita && x.papel != Papel.libre)) {
      _escribe(k,
          en: x.escrita ? Acomodo(_medidor, x, _t).en(q.dx, q.dy) : null);
      return;
    }
    _elige({k});
    _foco.requestFocus();
    if (_toques > 1) unawaited(_abre());
  }

  Future<void> _abre() async {
    final p = _una;
    if (p?.grafico case final g?) {
      final n = await editarGrafico(context, g);
      if (n != null) _piezas((x) => x.con(grafico: n));
    } else if (p?.imagen case final i?) {
      final r = await pedirVarios(
          context, 'Imagen', [('Qué se ve en ella', i.descripcion)],
          nota: 'Lo lee quien no puede verla.');
      if (r != null) {
        _piezas(
            (x) => x.con(imagen: Imagen(i.bytes, i.proporcion, r[0].trim())));
      }
    }
  }

  Future<void> _menuEn(Offset local) async {
    if (!_edita) return;
    final k = _tocada(local);
    if (k != null && !_sel.contains(k)) _elige({k});
    if (k == null) _elige({});
    final caja = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final p = _una;
    final f = await showMenu<VoidCallback>(
        context: context,
        position: RelativeRect.fromRect(
            _global(local) & Size.zero, Offset.zero & caja.size),
        items: [
          for (final o in [
            if (p != null && p.conTexto && _e == null)
              Orden('Escribir', () => _escribe(_sel.first)),
            if (p?.grafico != null) Orden('Cambiar el gráfico…', _abre),
            if (p?.imagen != null) Orden('Describir la imagen…', _abre),
            if (_sel.isNotEmpty) ...[
              Orden('Cortar', _corta),
              Orden('Copiar', _copia)
            ],
            Orden('Pegar', _pega),
            if (_e?.cursor.enCelda ?? false)
              ...ordenesTabla(context, _e!, _con).take(6)
            else if (_sel.isNotEmpty) ...[
              Orden('Duplicar', _duplica),
              Orden('Traer al frente', () => _orden(true, true)),
              Orden('Llevar al fondo', () => _orden(false, true)),
              Orden('Borrar', _borra)
            ] else
              Orden('Color de fondo…', _colorFondo),
          ])
            PopupMenuItem(value: o.alTocar, height: 40, child: Text(o.texto))
        ]);
    f?.call();
  }

  // ─────────────────────────────── Órdenes ───────────────────────────────

  void _aviso(String t) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));

  void _duplica() =>
      _repite([for (final k in _sel.toList()..sort()) _l.piezas[k]]);

  void _nueva(Diseno d) {
    _deja();
    final l = Lamina(d.piezas(_p.ancho, _p.alto),
        diseno: d, transicion: _l.transicion);
    _da(_p.con(laminas: [..._p.laminas]..insert(_i + 1, l)));
    _ve(_i + 1);
  }

  void _duplicaLamina() {
    _deja();
    _da(_p.con(laminas: [..._p.laminas]..insert(_i + 1, _l)));
    _ve(_i + 1);
  }

  void _borraLamina() {
    if (_p.laminas.length == 1) {
      return _da(Presentacion.vacia().con(tema: _p.tema));
    }
    final l = [..._p.laminas]..removeAt(_i);
    setState(() {
      _sel = {};
      _e = null;
      _i = math.min(_i, l.length - 1);
    });
    _da(_p.con(laminas: l));
  }

  void _pasa(int de, int a) {
    if (a < 0 || a >= _p.laminas.length || de == a) return;
    _deja();
    final l = [..._p.laminas];
    l.insert(a, l.removeAt(de));
    setState(() => _i = a);
    _da(_p.con(laminas: l));
  }

  /// [tope]: del todo; si no, un puesto.
  void _orden(bool alFrente, bool tope) {
    final n = _l.piezas.length;
    final idx = [for (var k = 0; k < n; k++) k];
    if (tope) {
      final s = idx.where(_sel.contains).toList(),
          r = idx.where((k) => !_sel.contains(k)).toList();
      idx
        ..clear()
        ..addAll(alFrente ? [...r, ...s] : [...s, ...r]);
    } else {
      final orden = alFrente ? idx.reversed.toList() : [...idx];
      for (final k in orden) {
        final a = idx.indexOf(k), b = alFrente ? a + 1 : a - 1;
        if (!_sel.contains(k) || b < 0 || b >= n || _sel.contains(idx[b])) {
          continue;
        }
        idx[a] = idx[b];
        idx[b] = k;
      }
    }
    _lamina(_l.con(piezas: [for (final k in idx) _l.piezas[k]]));
    setState(() => _sel = {
          for (final (a, k) in idx.indexed)
            if (_sel.contains(k)) a
        });
  }

  Rect _marco() => [
        for (final k in _sel)
          Rect.fromLTWH(
              _l.piezas[k].x, _l.piezas[k].y, _l.piezas[k].w, _l.piezas[k].h)
      ].reduce((a, b) => a.expandToInclude(b));

  /// A la lámina si hay una; entre ellas si hay varias.
  void _alinea(int h, int v) {
    final r =
        _sel.length > 1 ? _marco() : Rect.fromLTWH(0, 0, _p.ancho, _p.alto);
    _piezas((p) => p.con(
        x: switch (h) {
          1 => r.left,
          2 => r.center.dx - p.w / 2,
          3 => r.right - p.w,
          _ => null
        },
        y: switch (v) {
          1 => r.top,
          2 => r.center.dy - p.h / 2,
          3 => r.bottom - p.h,
          _ => null
        }));
  }

  void _reparte(bool ancho) {
    final o = _sel.toList()
      ..sort((a, b) => ancho
          ? _l.piezas[a].x.compareTo(_l.piezas[b].x)
          : _l.piezas[a].y.compareTo(_l.piezas[b].y));
    final r = _marco();
    double m(int k) => ancho ? _l.piezas[k].w : _l.piezas[k].h;
    final libre =
        ((ancho ? r.width : r.height) - o.fold(0.0, (s, k) => s + m(k))) /
            (o.length - 1);
    var en = ancho ? r.left : r.top;
    final n = [..._l.piezas];
    for (final k in o) {
      n[k] = ancho ? n[k].con(x: en) : n[k].con(y: en);
      en += m(k) + libre;
    }
    _lamina(_l.con(piezas: n));
  }

  Offset get _centro => Offset(_p.ancho / 2, _p.alto / 2);

  Future<void> _imagen() async {
    try {
      final i = await elegirImagen(context);
      if (i == null || !mounted) return;
      final m = Ooxml.medidas(i.bytes)!;
      final k = [
        .75, _p.ancho * .6 / m.$1, _p.alto * .6 / m.$2 //
      ].reduce(math.min);
      final w = m.$1 * k, h = m.$1 * k * i.proporcion;
      _pone([Pieza(_centro.dx - w / 2, _centro.dy - h / 2, w, h, imagen: i)]);
    } catch (e) {
      if (mounted) _aviso('No se pudo poner la imagen: $e');
    }
  }

  void _caja() => _pone([
        Pieza(_p.ancho * .3, _p.alto * .44, _p.ancho * .4, 30,
            texto: const [Parrafo.vacio()])
      ], escribe: true);

  void _forma(FormaPieza f) {
    final w = _p.ancho * .22, h = f == FormaPieza.linea ? 0.0 : _p.ancho * .13;
    _pone([
      f == FormaPieza.linea
          ? Pieza(_centro.dx - w / 2, _centro.dy, w, h,
              forma: f, borde: _t.acentos.first, grueso: 3)
          : Pieza(_centro.dx - w / 2, _centro.dy - h / 2, w, h,
              forma: f,
              relleno: Fondo(_t.acentos.first),
              ancla: Ancla.medio,
              texto: const [Parrafo.vacio()])
    ]);
  }

  Future<void> _tabla() async {
    final r = await pedirVarios(
        context, 'Tabla', [('Filas', '3'), ('Columnas', '3')]);
    if (r == null) return;
    final f = (int.tryParse(r[0].trim()) ?? 3).clamp(1, 40),
        c = (int.tryParse(r[1].trim()) ?? 3).clamp(1, 20);
    final a = _t.acentos.first;
    final t = Tabla([
      for (var i = 0; i < f; i++)
        [
          for (var k = 0; k < c; k++)
            CeldaTexto(Rico.vacio,
                fondo: i == 0
                    ? a
                    : i.isOdd
                        ? null
                        : mezcla(_t.fondo.medio, a, .1))
        ]
    ], borde: mezcla(_t.fondo.medio, a, .4));
    _pone([Pieza.tabla(_p.ancho * .15, _p.alto * .3, _p.ancho * .7, t)]);
  }

  Future<void> _grafico() async {
    final t = _una?.tabla;
    final g = await editarGrafico(
        context,
        t == null
            ? Grafico.ejemplo
            : Grafico.ejemplo.conTabla([
                for (final f in t.filas) [for (final c in f) c.rico.texto]
              ]));
    if (g != null) {
      _pone([
        Pieza(_p.ancho * .2, _p.alto * .27, _p.ancho * .6, _p.alto * .58,
            grafico: g)
      ]);
    }
  }

  Future<void> _colorFondo() async {
    final c = await elegirColor(context, 'Color de fondo', _l.fondo?.color,
        ninguno: 'El del tema');
    if (c != null) {
      _lamina(_l.con(fondo: c.$1 == null ? null : Fondo(c.$1!)));
    }
  }

  Future<void> _degradado() async {
    final a = await elegirColor(
        context, 'Degradado: arriba', _l.fondo?.color ?? _t.fondo.color,
        ninguno: null);
    if (a == null || !mounted) return;
    final b = await elegirColor(
        context, 'Degradado: abajo', _l.fondo?.hasta ?? _t.acentos.first,
        ninguno: null);
    if (b != null) _lamina(_l.con(fondo: Fondo(a.$1!, hasta: b.$1)));
  }

  Future<void> _fotoFondo() async {
    try {
      final i = await elegirImagen(context);
      if (i != null) {
        _lamina(_l.con(fondo: Fondo(_t.fondo.color, imagen: i.bytes)));
      }
    } catch (e) {
      if (mounted) _aviso('No se pudo poner la imagen: $e');
    }
  }

  Future<void> _temas() async {
    final t = await showDialog<Tema>(
        context: context,
        builder: (ctx) => AlertDialog(
            title: const Text('Tema'),
            content: SizedBox(
                width: 620,
                child: SingleChildScrollView(
                    child: Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final t in Tema.todos)
                    Semantics(
                        button: true,
                        label: 'Tema ${t.nombre}',
                        child: InkWell(
                            onTap: () => Navigator.pop(ctx, t),
                            child: SizedBox(
                                width: 190,
                                child: Column(children: [
                                  Container(
                                      height: 190 * _p.alto / _p.ancho + 4,
                                      padding: const EdgeInsets.all(1),
                                      decoration: BoxDecoration(
                                          border: Border.all(
                                              width:
                                                  identical(t, _p.tema) ? 3 : 1,
                                              color: identical(t, _p.tema)
                                                  ? AppColors.teal
                                                  : AppColors.lineStrong)),
                                      child: ExcludeSemantics(
                                          child:
                                              LaminaVista(_p.conTema(t), _i))),
                                  const SizedBox(height: 4),
                                  Text(t.nombre),
                                ]))))
                ])))));
    if (t != null) _da(_p.conTema(t));
  }

  Future<void> _medidas() async {
    final p = _una!;
    String n(double v) => escribirNumero((v * 10).round() / 10);
    final r = await pedirVarios(
        context,
        'Medidas y sitio, en puntos',
        [
          ('Desde la izquierda', n(p.x)),
          ('Desde arriba', n(p.y)),
          ('Ancho', n(p.w)),
          if (!p.crece) ('Alto', n(p.h)),
          if (!p.esLinea) ('Giro, en grados', n(p.giro)),
        ],
        nota: 'La lámina mide ${n(_p.ancho)} × ${n(_p.alto)}.');
    if (r == null) return;
    final v = [for (final t in r) leerNumero(t)?.valor];
    final alto = p.crece ? null : v[3];
    _piezas((x) => x.con(
        x: v[0]?.clamp(-_p.ancho, 2 * _p.ancho).toDouble(),
        y: v[1]?.clamp(-_p.alto, 2 * _p.alto).toDouble(),
        w: v[2]?.clamp(p.esLinea ? 0 : 8, 3 * _p.ancho).toDouble(),
        h: alto?.clamp(p.esLinea ? 0 : 8, 3 * _p.alto).toDouble(),
        giro: p.esLinea ? null : (v.last ?? p.giro) % 360));
  }

  Future<void> _recorta() async {
    final p = _una!, c = p.recorte ?? (i: 0.0, a: 0.0, d: 0.0, b: 0.0);
    String n(double v) => '${(v * 100).round()}';
    final r = await pedirVarios(context, 'Recortar, en tanto por ciento', [
      ('Izquierda', n(c.i)), ('Arriba', n(c.a)), ('Derecha', n(c.d)), //
      ('Abajo', n(c.b))
    ]);
    if (r == null) return;
    double v(int k) =>
        ((leerNumero(r[k])?.valor ?? 0) / 100).clamp(0, .9).toDouble();
    final x = (i: v(0), a: v(1), d: v(2), b: v(3));
    if (x.i + x.d > .95 || x.a + x.b > .95) {
      return _aviso('Con ese recorte no queda imagen.');
    }
    // Lo que queda no cambia de tamaño ni de sitio.
    final w = p.w / (1 - c.i - c.d), h = p.h / (1 - c.a - c.b);
    _piezas((p) => p.con(
        recorte: x.i + x.a + x.d + x.b == 0 ? null : x,
        x: p.x + (x.i - c.i) * w,
        y: p.y + (x.a - c.a) * h,
        w: w * (1 - x.i - x.d),
        h: h * (1 - x.a - x.b)));
  }

  Future<void> _transparencia() async {
    final r = await pedirVarios(context, 'Transparencia',
        [('Tanto por ciento', '${((1 - _una!.opaco) * 100).round()}')]);
    final v = r == null ? null : leerNumero(r[0])?.valor;
    if (v != null) {
      _piezas((p) => p.con(opaco: (1 - v / 100).clamp(0, 1).toDouble()));
    }
  }

  Future<void> _pieDe() async {
    final r = await pedirVarios(
        context, 'Pie de las láminas', [('Texto', _p.pie)],
        nota: 'Se repite en todas, menos en la portada.');
    if (r != null) _da(_p.con(pie: r[0].trim()));
  }

  Future<void> _sola() async {
    final r = await pedirVarios(context, 'Pasar sola',
        [('Segundos', _l.segundos == null ? '' : escribirNumero(_l.segundos!))],
        nota: 'Vacío, espera a que la pases tú.');
    if (r == null) return;
    final v = leerNumero(r[0])?.valor;
    _lamina(_l.con(
        segundos: v == null || v <= 0 ? null : v.clamp(.5, 3600).toDouble()));
  }

  void _enlace() => unawaited(() async {
        final e = _e ??
            (_una == null || _una!.texto.isEmpty
                ? null
                : Edicion(_una!.texto, const Sitio(0, 0)).todo);
        if (e == null) return _aviso('Elige antes un texto.');
        final f = await pedirEnlace(context, e);
        if (f != null) _con(f);
      }());

  void _busca() {
    var pieza = 0;
    unawaited(buscarYReemplazar(context, siguiente: (q) {
      final n = _p.laminas.length;
      if (q.isEmpty) return false;
      // Desde lo que hay a la vista hasta dar la vuelta.
      for (var v = 0; v <= n; v++) {
        final i = (_i + v) % n, ps = _p.laminas[i].piezas;
        for (var k = v == 0 ? pieza : 0; k < ps.length; k++) {
          if (!ps[k].conTexto || ps[k].texto.isEmpty) continue;
          final e = Edicion(ps[k].texto, const Sitio(0, 0)).busca(q);
          if (e == null) continue;
          if (v > 0) _ve(i);
          pieza = k + 1;
          setState(() {
            _sel = {k};
            _e = e;
          });
          return true;
        }
        pieza = 0;
      }
      return false;
    }, cambia: (q, por) {
      var n = 0;
      final l = [
        for (final l in _p.laminas)
          l.con(piezas: [
            for (final p in l.piezas)
              if (p.conTexto && p.texto.isNotEmpty)
                () {
                  final r =
                      Edicion(p.texto, const Sitio(0, 0)).reemplaza(q, por);
                  n += r.cuantas;
                  return r.cuantas == 0 ? p : p.con(texto: r.edicion.parrafos);
                }()
              else
                p
          ])
      ];
      if (n > 0) _da(_p.con(laminas: l));
      return n;
    }));
  }

  void _anima(Entrada e, {bool conAnterior = false}) {
    final n = _l.piezas.indexed
        .where((x) => !_sel.contains(x.$1))
        .fold(0, (m, x) => math.max(m, x.$2.turno));
    final t = conAnterior ? math.max(1, n) : n + 1;
    _piezas((p) => p.con(
        entrada: e,
        turno: e == Entrada.ninguna
            ? 0
            : p.entrada == Entrada.ninguna || conAnterior
                ? t
                : null,
        porParrafos: e == Entrada.ninguna ? false : null));
  }

  /// La cambia de puesto con la que sale antes o después.
  void _turno(int n) {
    final t = _una!.turno;
    final otros = {
      for (final p in _l.piezas)
        if (p.entrada != Entrada.ninguna) p.turno
    }.toList()
      ..sort();
    final k = otros.indexOf(t) + n;
    if (k < 0 || k >= otros.length) return;
    final o = otros[k];
    _lamina(_l.con(piezas: [
      for (final p in _l.piezas)
        p.turno == t
            ? p.con(turno: o)
            : p.turno == o
                ? p.con(turno: t)
                : p
    ]));
  }

  void _presenta() => unawaited(Navigator.push(
      context,
      MaterialPageRoute<void>(
          fullscreenDialog: true, builder: (_) => Pase(_p, desde: _i))));

  // ─────────────────────────────── Menús ───────────────────────────────

  List<(String, List<Orden>)> get _menus {
    SingleActivator ctrl(LogicalKeyboardKey k, {bool may = false}) =>
        SingleActivator(k, control: true, shift: may);
    final hay = _sel.isNotEmpty, p = _una;
    VoidCallback? si(bool b, VoidCallback f) => b ? f : null;
    return [
      (
        'Editar',
        [
          Orden('Deshacer', widget.deshacer,
              atajo: ctrl(LogicalKeyboardKey.keyZ)),
          Orden('Rehacer', widget.rehacer,
              atajo: ctrl(LogicalKeyboardKey.keyY)),
          const Orden.raya(),
          Orden('Cortar', si(hay, _corta),
              atajo: ctrl(LogicalKeyboardKey.keyX)),
          Orden('Copiar', si(hay, _copia),
              atajo: ctrl(LogicalKeyboardKey.keyC)),
          Orden('Pegar', _pega, atajo: ctrl(LogicalKeyboardKey.keyV)),
          Orden('Duplicar', si(hay, _duplica),
              atajo: ctrl(LogicalKeyboardKey.keyD)),
          Orden('Borrar', si(hay, _borra)),
          const Orden.raya(),
          Orden('Elegir todo', _todo, atajo: ctrl(LogicalKeyboardKey.keyA)),
          Orden('Buscar y reemplazar…', _busca,
              atajo: ctrl(LogicalKeyboardKey.keyF)),
        ]
      ),
      (
        'Insertar',
        [
          Orden('Texto', _caja),
          Orden('Imagen…', _imagen),
          Orden('Forma', null, dentro: [
            for (final f in FormaPieza.values)
              if (f != FormaPieza.libre && f != FormaPieza.linea)
                Orden(f.nombre, () => _forma(f)),
          ]),
          Orden('Línea', () => _forma(FormaPieza.linea)),
          Orden('Flecha', () {
            final w = _p.ancho * .22;
            _pone([
              Pieza(_centro.dx - w / 2, _centro.dy, w, 0,
                  forma: FormaPieza.linea,
                  borde: _t.acentos.first,
                  grueso: 3,
                  puntaFin: true)
            ]);
          }),
          Orden(
              'Dibujo a mano',
              () => setState(() {
                    _deja();
                    _sel = {};
                    _dibujando = true;
                  })),
          Orden('Tabla…', _tabla),
          Orden('Gráfico…', _grafico),
          Orden('Enlace…', _enlace),
          Orden('Signo…', () async {
            final s = await elegirSigno(context);
            if (s == null) return;
            _e != null
                ? _con((e) => e.escribe(s))
                : _pone([
                    Pieza(_centro.dx - 60, _centro.dy - 40, 120, 80, texto: [
                      Parrafo.rico(TipoParrafo.texto,
                          Rico.de(s, const Letra(cuerpo: 60)),
                          alinea: Alinea.centro)
                    ])
                  ]);
          }),
          const Orden.raya(),
          Orden('Número de lámina', () => _da(_p.con(numeros: !_p.numeros)),
              activa: _p.numeros),
          Orden('Pie de las láminas…', _pieDe),
        ]
      ),
      (
        'Lámina',
        [
          Orden('Nueva', null, dentro: [
            for (final d in Diseno.values) Orden(d.nombre, () => _nueva(d)),
          ]),
          Orden('Duplicar la lámina', _duplicaLamina),
          Orden('Borrar la lámina', _borraLamina),
          Orden('Pasarla antes', si(_i > 0, () => _pasa(_i, _i - 1))),
          Orden('Pasarla después',
              si(_i + 1 < _p.laminas.length, () => _pasa(_i, _i + 1))),
          const Orden.raya(),
          Orden('Diseño', null, dentro: [
            for (final d in Diseno.values)
              Orden(d.nombre, () {
                _deja();
                setState(() => _sel = {});
                _lamina(_p.conDiseno(_l, d));
              }, activa: _l.diseno == d),
          ]),
          Orden('Fondo', null, dentro: [
            Orden('El del tema', () => _lamina(_l.con(fondo: null)),
                activa: _l.fondo == null),
            Orden('Color…', _colorFondo),
            Orden('Degradado…', _degradado),
            Orden('Imagen…', _fotoFondo),
            Orden(
                'Este mismo en todas',
                () => _da(_p.con(laminas: [
                      for (final l in _p.laminas) l.con(fondo: _l.fondo)
                    ]))),
          ]),
          Orden('Tema…', _temas),
          Orden('Medidas', null, dentro: [
            for (final (n, w, h) in const [
              ('Ancha, 16:9', 960.0, 540.0), ('Clásica, 4:3', 720.0, 540.0), //
              ('De pie, 9:16', 540.0, 960.0), ('Cuadrada', 720.0, 720.0),
              ('Hoja A4', 841.9, 595.3)
            ])
              Orden(n, () => _da(_p.conMedidas(w, h)),
                  activa: (_p.ancho / _p.alto - w / h).abs() < .01),
          ]),
          const Orden.raya(),
          Orden('No enseñarla al presentar',
              () => _lamina(_l.con(oculta: !_l.oculta)),
              activa: _l.oculta),
        ]
      ),
      (
        'Objeto',
        [
          Orden('Orden', null, dentro: [
            Orden('Traer al frente', si(hay, () => _orden(true, true))),
            Orden(
                'Un puesto hacia delante', si(hay, () => _orden(true, false))),
            Orden('Un puesto hacia atrás', si(hay, () => _orden(false, false))),
            Orden('Llevar al fondo', si(hay, () => _orden(false, true))),
          ]),
          Orden(_sel.length > 1 ? 'Alinear entre sí' : 'Alinear en la lámina',
              null,
              dentro: [
                for (final (n, h, v) in const [
                  ('A la izquierda', 1, 0), ('Al centro', 2, 0), //
                  ('A la derecha', 3, 0), ('Arriba', 0, 1), ('En medio', 0, 2),
                  ('Abajo', 0, 3)
                ])
                  Orden(n, si(hay, () => _alinea(h, v))),
                const Orden.raya(),
                Orden('Repartir a lo ancho',
                    si(_sel.length > 2, () => _reparte(true))),
                Orden('Repartir a lo alto',
                    si(_sel.length > 2, () => _reparte(false))),
              ]),
          Orden('Agrupar', si(_sel.length > 1, _agrupa)),
          Orden(
              'Desagrupar',
              si(_sel.any((k) => _l.piezas[k].grupo != 0),
                  () => _piezas((p) => p.con(grupo: 0)))),
          const Orden.raya(),
          Orden('Girar a la izquierda',
              si(hay, () => _piezas((p) => p.con(giro: (p.giro - 90) % 360)))),
          Orden('Girar a la derecha',
              si(hay, () => _piezas((p) => p.con(giro: (p.giro + 90) % 360)))),
          Orden('Voltear a lo ancho',
              si(hay, () => _piezas((p) => p.con(espejoH: !p.espejoH)))),
          Orden('Voltear a lo alto',
              si(hay, () => _piezas((p) => p.con(espejoV: !p.espejoV)))),
          Orden('Medidas y sitio…', si(p != null, _medidas)),
          const Orden.raya(),
          Orden('Cambiar la forma', null, dentro: [
            for (final f in FormaPieza.values)
              if (f != FormaPieza.libre && f != FormaPieza.linea)
                Orden(
                    f.nombre,
                    si(p != null && p.conTexto && p.tabla == null,
                        () => _piezas((p) => p.con(forma: f))),
                    activa: p?.forma == f && p!.conTexto),
          ]),
          Orden(
              'Relleno degradado…',
              si(hay, () async {
                final a = await elegirColor(context, 'Degradado: arriba',
                    p?.relleno?.color ?? _t.acentos[0],
                    ninguno: null);
                if (a == null || !mounted) return;
                final b = await elegirColor(context, 'Degradado: abajo',
                    p?.relleno?.hasta ?? _t.acentos[1],
                    ninguno: null);
                if (b != null) {
                  _piezas((p) => p.con(relleno: Fondo(a.$1!, hasta: b.$1)));
                }
              })),
          Orden('Transparencia…', si(p != null, _transparencia)),
          Orden(
              'Sombra',
              si(hay, () {
                final s = !_l.piezas[_sel.first].sombra;
                _piezas((p) => p.con(sombra: s));
              }),
              activa: hay && _l.piezas[_sel.first].sombra),
          if (p?.imagen != null) ...[
            Orden('Recortar…', _recorta),
            Orden('Describir la imagen…', _abre),
          ],
          if (p?.grafico != null) Orden('Cambiar el gráfico…', _abre),
          Orden('Texto de la forma', null, dentro: [
            for (final a in Ancla.values)
              Orden(a.nombre, si(hay, () => _piezas((p) => p.con(ancla: a))),
                  activa: p?.ancla == a),
          ]),
        ]
      ),
      if (_e?.cursor.enCelda ?? false)
        ('Tabla', ordenesTabla(context, _e!, _con)),
      (
        'Presentar',
        [
          Orden('Presentar desde esta', _presenta),
          const Orden.raya(),
          Orden('Paso a esta lámina', null, dentro: [
            for (final t in Transicion.values)
              Orden(t.nombre, () => _lamina(_l.con(transicion: t)),
                  activa: _l.transicion == t),
            const Orden.raya(),
            Orden(
                'El mismo en todas',
                () => _da(_p.con(laminas: [
                      for (final l in _p.laminas)
                        l.con(transicion: _l.transicion)
                    ]))),
          ]),
          Orden('Pasar sola…', _sola, activa: _l.segundos != null),
          const Orden.raya(),
          Orden('Cómo aparece lo elegido', null, dentro: [
            for (final e in Entrada.values)
              Orden(e.nombre, si(hay, () => _anima(e)),
                  activa: p?.entrada == e),
          ]),
          Orden(
              'A la vez que lo anterior',
              si(
                  hay &&
                      _sel.every(
                          (k) => _l.piezas[k].entrada != Entrada.ninguna),
                  () => _anima(_l.piezas[_sel.first].entrada,
                      conAnterior: true))),
          Orden('Antes', si((p?.turno ?? 0) > 0, () => _turno(-1))),
          Orden('Después', si((p?.turno ?? 0) > 0, () => _turno(1))),
          Orden(
              'Una idea cada vez',
              si(
                  p != null &&
                      p.entrada != Entrada.ninguna &&
                      p.texto.length > 1,
                  () => _piezas((p) => p.con(porParrafos: !p.porParrafos))),
              activa: p?.porParrafos ?? false),
        ]
      ),
      (
        'Ver',
        [
          Orden('Notas', () => setState(() => _verNotas = !_verNotas),
              activa: _verNotas),
          const Orden.raya(),
          Orden('La lámina entera', () => _acerca(1), activa: _zoom == 1),
          for (final z in const [1.5, 2.0, 4.0])
            Orden('${escribirNumero(z)} veces', () => _acerca(z),
                activa: _zoom == z),
        ]
      ),
    ];
  }

  void _todo() => _e != null
      ? _texto(_e!.todo)
      : _elige({for (var k = 0; k < _l.piezas.length; k++) k});

  void _agrupa() {
    final g = _l.piezas.fold(0, (m, p) => math.max(m, p.grupo)) + 1;
    // Juntas también en el orden: entre medias no queda ninguna otra.
    final s = _sel.toList()..sort();
    final juntas = [for (final k in s) _l.piezas[k].con(grupo: g)];
    final en = s.last - s.length + 1;
    final otras = [
      for (final (k, p) in _l.piezas.indexed)
        if (!_sel.contains(k)) p
    ];
    _lamina(_l.con(piezas: otras..insertAll(en, juntas)));
    setState(() => _sel = {for (var k = 0; k < s.length; k++) en + k});
  }

  Widget _barra() {
    final hay = _sel.isNotEmpty;
    if (_dibujando) {
      return Barra([
        const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Text('Dibuja sobre la lámina.')),
        FilledButton(
            onPressed: () => setState(() => _dibujando = false),
            child: const Text('Terminar')),
      ]);
    }
    if (!hay) {
      return Barra([
        Desplegable<Diseno>(
            'Nueva lámina',
            const Row(mainAxisSize: MainAxisSize.min, children: [
              IconoLili(Icons.add, size: 18),
              SizedBox(width: 4),
              Text('Lámina', textScaler: TextScaler.noScaling)
            ]),
            [for (final d in Diseno.values) (d, d.nombre)],
            _nueva),
        const RayaBarra(),
        Boton('Texto', _caja, icono: Icons.text_fields),
        Boton('Imagen', _imagen, icono: Icons.image_outlined),
        Desplegable<FormaPieza>(
            'Forma',
            const IconoLili(Icons.category_outlined, size: 19),
            [
              for (final f in FormaPieza.values)
                if (f != FormaPieza.libre) (f, f.nombre)
            ],
            _forma,
            pinta: (f, n) => Row(children: [
                  SizedBox(
                      width: 26,
                      height: 20,
                      child: CustomPaint(
                          painter: Dibujo((l, s) {
                        final c = AppColors.text.toARGB32() & 0xFFFFFF;
                        l.poligono(f.puntos(1, 2, 22, 15),
                            borde: c,
                            grueso: 1.4,
                            cerrado: f != FormaPieza.linea);
                      }, clave: (f, AppColors.text)))),
                  const SizedBox(width: 8),
                  Text(n)
                ])),
        Boton('Tabla', _tabla, icono: Icons.table_chart_outlined),
        Boton('Gráfico', _grafico, icono: Icons.insert_chart_outlined),
        const RayaBarra(),
        TextButton(onPressed: _temas, child: const Text('Tema')),
        SelectorColor('Fondo de la lámina', _l.fondo?.color,
            (c) => _lamina(_l.con(fondo: c == null ? null : Fondo(c))),
            icono: Icons.format_color_fill, ninguno: 'El del tema'),
        const RayaBarra(),
        Boton('Duplicar la lámina', _duplicaLamina,
            icono: Icons.library_add_rounded),
        Boton('Borrar la lámina', _borraLamina,
            icono: Icons.delete_outline_rounded),
      ]);
    }
    final p = _l.piezas[_sel.first];
    final texto = _sel.any((k) => _l.piezas[k].conTexto);
    final f = _t.formasDe(p)[TipoParrafo.texto]!;
    final e = _e ??
        (p.texto.isEmpty ? null : Edicion(p.texto, const Sitio(0, 0)).todo);
    final suya = e?.letra ?? const Letra(), l = suya.sobre(f.letra);
    final parrafo = e == null ? null : e.parrafos[e.a.p];
    final al = e?.celda?.alinea ?? parrafo?.alinea ?? f.alinea;
    return Barra([
      if (texto) ...[
        SelectorFamilia(l.familia,
            (v) => _con((e) => e.conLetra((l) => l.con(familia: v)))),
        SelectorCuerpo(l.cuerpo ?? 18,
            (v) => _con((e) => e.conLetra((l) => l.con(cuerpo: v)))),
        ...botonesLetra(
            letra: l,
            alCambiar: (n) => _con((e) => e.conLetra((x) => x.con(
                negrita: n.esNegrita == f.letra.esNegrita ? null : n.esNegrita,
                cursiva: n.cursiva,
                subrayado: n.subrayado,
                tachado: n.tachado)))),
        SelectorColor('Color de la letra', suya.color,
            (v) => _con((e) => e.conLetra((l) => l.con(color: v))),
            letra: 'A'),
        const RayaBarra(),
        for (final (a, i) in const [
          (Alinea.izquierda, Icons.format_align_left), //
          (Alinea.centro, Icons.format_align_center),
          (Alinea.derecha, Icons.format_align_right)
        ])
          Boton(a.nombre, () => _con((e) => e.conAlinea(a)),
              icono: i, activo: al == a),
        if (p.tabla == null) ...[
          for (final (t, i) in const [
            (TipoParrafo.punto, Icons.format_list_bulleted), //
            (TipoParrafo.numero, Icons.format_list_numbered)
          ])
            Boton(
                t.nombre,
                () => _con((e) =>
                    e.conTipo(parrafo?.tipo == t ? TipoParrafo.texto : t)),
                icono: i,
                activo: parrafo?.tipo == t),
          Boton('Menos sangría',
              () => _con((e) => e.conParrafo((x) => x.con(nivel: x.nivel - 1))),
              icono: Icons.format_indent_decrease),
          Boton('Más sangría',
              () => _con((e) => e.conParrafo((x) => x.con(nivel: x.nivel + 1))),
              icono: Icons.format_indent_increase),
        ],
        Desplegable<double>(
            'Entre líneas',
            const IconoLili(Icons.format_line_spacing, size: 19),
            const [(.9, 'Junto'), (1.05, 'Normal'), (1.3, '1,3'), (1.6, '1,6')],
            (v) => _con((e) => e.conParrafo((x) => x.con(interlinea: v)))),
        const RayaBarra(),
      ],
      if (p.tabla == null && p.imagen == null && !p.esLinea)
        SelectorColor(
            'Relleno',
            p.relleno?.color,
            (c) => _piezas((p) => p.esLinea || p.tabla != null
                ? p
                : p.con(relleno: c == null ? null : Fondo(c))),
            icono: Icons.format_color_fill,
            ninguno: 'Sin relleno'),
      if (p.tabla == null) ...[
        SelectorColor(p.esLinea ? 'Color de la línea' : 'Borde', p.borde,
            (c) => _piezas((p) => p.con(borde: c)),
            icono: Icons.border_outer,
            ninguno: p.esLinea ? 'La del tema' : 'Sin borde'),
        if (p.borde != null)
          Desplegable<double>(
              'Grosor',
              const IconoLili(Icons.horizontal_rule, size: 19),
              [
                for (final g in const [.75, 1.5, 3.0, 4.5, 6.0, 10.0])
                  (g, escribirNumero(g))
              ],
              (g) => _piezas((p) => p.con(grueso: g)),
              actual: p.grueso),
        if (p.borde != null)
          Boton('A rayas', () => _piezas((x) => x.con(rayas: !p.rayas)),
              letra: '- -', activo: p.rayas),
      ],
      if (p.esLinea)
        Desplegable<(bool, bool)>(
            'Puntas',
            const Text('↔', textScaler: TextScaler.noScaling),
            const [
              ((false, false), 'Sin puntas'), ((false, true), 'Al final'), //
              ((true, false), 'Al principio'), ((true, true), 'En las dos')
            ],
            (v) => _piezas((p) => p.con(puntaInicio: v.$1, puntaFin: v.$2)),
            actual: (p.puntaInicio, p.puntaFin)),
      if (p.imagen != null && _sel.length == 1)
        TextButton(onPressed: _recorta, child: const Text('Recortar')),
      if (p.grafico != null && _sel.length == 1)
        TextButton(onPressed: _abre, child: const Text('Cambiar el gráfico')),
      const RayaBarra(),
      Desplegable<Entrada>(
          'Cómo aparece',
          const IconoLili(Icons.animation, size: 19),
          [for (final e in Entrada.values) (e, e.nombre)],
          _anima,
          actual: p.entrada),
      Boton('Traer al frente', () => _orden(true, true),
          icono: Icons.flip_to_front),
      Boton('Llevar al fondo', () => _orden(false, true),
          icono: Icons.flip_to_back),
      Boton('Duplicar', _duplica, icono: Icons.copy_rounded),
      Boton('Borrar', _borra, icono: Icons.delete_outline_rounded),
    ]);
  }

  // ─────────────────────────────── Teclado ───────────────────────────────

  bool _comunes(LogicalKeyboardKey k, bool ctrl, bool may) {
    if (!ctrl) return false;
    if (k == LogicalKeyboardKey.keyZ) {
      (may ? widget.rehacer : widget.deshacer)?.call();
    } else if (k == LogicalKeyboardKey.keyY) {
      widget.rehacer?.call();
    } else if (k == LogicalKeyboardKey.keyF) {
      _busca();
    } else {
      return false;
    }
    return true;
  }

  KeyEventResult _tecla(FocusNode n, KeyEvent ev) {
    if (ev is KeyUpEvent || !_foco.hasPrimaryFocus) {
      return KeyEventResult.ignored;
    }
    final h = HardwareKeyboard.instance, k = ev.logicalKey;
    final ctrl = h.isControlPressed || h.isMetaPressed, may = h.isShiftPressed;
    if (_comunes(k, ctrl, may)) return KeyEventResult.handled;
    final d = may ? 10.0 : 1.0, hay = _sel.isNotEmpty;
    void mueve(double x, double y) =>
        _piezas((p) => p.con(x: p.x + x, y: p.y + y), tecleo: true);
    VoidCallback? f;
    if (ctrl) {
      f = switch (k) {
        LogicalKeyboardKey.keyC => _copia,
        LogicalKeyboardKey.keyX => hay ? _corta : null,
        LogicalKeyboardKey.keyV => () => unawaited(_pega()),
        LogicalKeyboardKey.keyD => hay ? _duplica : _duplicaLamina,
        LogicalKeyboardKey.keyA => _todo,
        LogicalKeyboardKey.keyG => _sel.length > 1 ? _agrupa : null,
        _ => null
      };
    } else {
      f = switch (k) {
        LogicalKeyboardKey.arrowLeft =>
          hay ? () => mueve(-d, 0) : () => _ve(_i - 1),
        LogicalKeyboardKey.arrowRight =>
          hay ? () => mueve(d, 0) : () => _ve(_i + 1),
        LogicalKeyboardKey.arrowUp =>
          hay ? () => mueve(0, -d) : () => _ve(_i - 1),
        LogicalKeyboardKey.arrowDown =>
          hay ? () => mueve(0, d) : () => _ve(_i + 1),
        LogicalKeyboardKey.pageUp => () => _ve(_i - 1),
        LogicalKeyboardKey.pageDown => () => _ve(_i + 1),
        LogicalKeyboardKey.delete ||
        LogicalKeyboardKey.backspace =>
          hay ? _borra : null,
        LogicalKeyboardKey.escape when hay => () => _elige({}),
        LogicalKeyboardKey.enter ||
        LogicalKeyboardKey.f2 when _una?.conTexto ?? false =>
          () => _escribe(_sel.first),
        LogicalKeyboardKey.f5 => _presenta,
        LogicalKeyboardKey.tab when _l.piezas.isNotEmpty => () {
            final n = _l.piezas.length;
            final a = _sel.isEmpty ? (may ? 0 : -1) : _sel.last;
            _elige({(a + (may ? -1 : 1)) % n});
          },
        _ => null
      };
    }
    if (f == null) return KeyEventResult.ignored;
    f();
    return KeyEventResult.handled;
  }

  bool _teclaTexto(KeyEvent ev, {required bool ctrl, required bool may}) {
    if (_comunes(ev.logicalKey, ctrl, may)) return true;
    if (ev.logicalKey == LogicalKeyboardKey.escape) {
      final k = _sel;
      _deja();
      if (k.every((k) => k < _l.piezas.length)) _elige(k);
      _foco.requestFocus();
      return true;
    }
    return false;
  }

  // ─────────────────────────────── Pantalla ───────────────────────────────

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final ancha = c.maxWidth >= 720 && c.maxHeight >= 260;
        // Si falta alto, se va antes lo que menos hace falta: la lámina se queda.
        final justo = c.maxHeight < 270, sinNotas = c.maxHeight < 330;
        final notas = Container(
            height: ancha ? 76 : 62,
            margin: const EdgeInsets.only(top: 8),
            child: TextField(
                key: const ValueKey('notas'),
                controller: _notas,
                focusNode: _focoNotas,
                enabled: _edita,
                expands: true,
                maxLines: null,
                textAlignVertical: TextAlignVertical.top,
                style: const TextStyle(fontSize: 14),
                decoration: const InputDecoration(
                    isDense: true, hintText: 'Notas para quien presenta'),
                onChanged: (t) => _lamina(_l.con(notas: t), tecleo: true)));
        final lienzo = Column(children: [
          Expanded(child: LayoutBuilder(builder: (_, h) => _hoja(h.biggest))),
          if (_verNotas && (!sinNotas || _focoNotas.hasFocus)) notas,
        ]);
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_edita) ...[
                if (!justo) Menus(_menus),
                _barra(),
                const SizedBox(height: 4)
              ],
              Expanded(
                  child: ancha
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                              SizedBox(width: 168, child: _miniaturas(true)),
                              const SizedBox(width: 10),
                              Expanded(child: lienzo)
                            ])
                      : lienzo),
              if (!ancha && !justo)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SizedBox(height: 66, child: _miniaturas(false))),
            ]);
      });

  Widget _miniaturas(bool alto) => ReorderableListView.builder(
      scrollController: _tira,
      scrollDirection: alto ? Axis.vertical : Axis.horizontal,
      buildDefaultDragHandles: false,
      itemCount: _p.laminas.length,
      onReorder: (a, b) => _pasa(a, b > a ? b - 1 : b),
      itemBuilder: (_, k) {
        final x = _p.laminas[k];
        final w = alto ? 142.0 : 58 * _p.ancho / _p.alto;
        final caja = Semantics(
            button: true,
            selected: k == _i,
            label: 'Lámina ${k + 1}: ${x.titulo}${x.oculta ? ', oculta' : ''}',
            child: InkWell(
                onTap: () {
                  _ve(k);
                  _foco.requestFocus();
                },
                child: Padding(
                    padding: alto
                        ? const EdgeInsets.only(bottom: 8)
                        : const EdgeInsets.only(right: 8),
                    child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (alto)
                            SizedBox(
                                width: 22,
                                child: Text('${k + 1}',
                                    textScaler: TextScaler.noScaling,
                                    style: TextStyle(
                                        fontSize: 12, color: AppColors.muted))),
                          Opacity(
                              opacity: x.oculta ? .4 : 1,
                              child: Container(
                                  width: w,
                                  height: w * _p.alto / _p.ancho,
                                  foregroundDecoration: BoxDecoration(
                                      border: Border.all(
                                          width: k == _i ? 2.5 : 1,
                                          color: k == _i
                                              ? AppColors.teal
                                              : AppColors.lineStrong)),
                                  child: ExcludeSemantics(
                                      child: LaminaVista(_p, k)))),
                        ]))));
        return _edita
            ? (_tactil
                ? ReorderableDelayedDragStartListener(
                    key: ValueKey(k), index: k, child: caja)
                : ReorderableDragStartListener(
                    key: ValueKey(k), index: k, child: caja))
            : KeyedSubtree(key: ValueKey(k), child: caja);
      });

  static bool get _tactil =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  Widget _hoja(Size hueco) {
    _hueco = hueco;
    final e = _e, p = _una;
    Rect? cursor;
    Acomodo? a;
    if (e != null && p != null) {
      a = Acomodo(_medidor, p, _t);
      final (x, y, h) = a.cursor(e.cursor);
      final (gx, gy) = p.conGiro(x, y);
      final o = _fuera(gx, gy);
      cursor = Rect.fromLTWH(o.dx, o.dy, 2, math.max(8, h * _k));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Stack(key: _lienzo, children: [
        Positioned.fill(
            child: Focus(
          focusNode: _foco,
          onKeyEvent: _tecla,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _alBajar,
            onPointerSignal: (s) {
              if (s is! PointerScrollEvent) return;
              if (HardwareKeyboard.instance.isControlPressed) {
                _acerca(_zoom * (s.scrollDelta.dy > 0 ? .85 : 1.18),
                    s.localPosition);
              } else if (_zoom > 1) {
                setState(() => _corre -= s.scrollDelta);
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _alTocar(d.localPosition),
              onSecondaryTapUp: (d) => unawaited(_menuEn(d.localPosition)),
              onLongPressStart: (d) => unawaited(_menuEn(d.localPosition)),
              onScaleStart: _alEmpezar,
              onScaleUpdate: _alMover,
              onScaleEnd: _alSoltar,
              child: CustomPaint(
                  painter: Dibujo(_dibuja, voz: _voz, ademas: _parpadeo),
                  child: const SizedBox.expand()),
            ),
          ),
        )),
        if (cursor != null && a != null)
          Positioned(
              left: cursor.left.clamp(0, math.max(0, hueco.width - 2)),
              top: cursor.top.clamp(0, math.max(0, hueco.height - 20)),
              width: 2,
              height: math.min(40, cursor.height),
              child: CampoEscritura(
                  edicion: e!,
                  maqueta: a.m,
                  foco: _focoTexto,
                  nombre: 'Texto de la lámina',
                  alCambiar: _texto,
                  tecla: _teclaTexto)),
      ]),
    );
  }

  void _dibuja(LienzoPantalla l, Size s) {
    l.rect(0, 0, s.width, s.height,
        relleno: AppColors.surfaceGrey.toARGB32() & 0xFFFFFF);
    final o = _origen, k = _k;
    l.c.save();
    l.c.translate(o.dx, o.dy);
    l.c.scale(k);
    l.c.save();
    l.c.clipRect(Rect.fromLTWH(0, 0, _p.ancho, _p.alto));
    _p.dibuja(l, _i);
    if (_edita) {
      // Los huecos por llenar, solo aquí: al presentar no se ven.
      for (final (i, p) in _l.piezas.indexed) {
        if (p.papel == Papel.libre || p.escrita) continue;
        l.poligono(p.contorno,
            borde: _t.suave, grueso: 1 / k, aRayas: true, opaco: .7);
        if (_e != null && _sel.contains(i)) continue;
        Acomodo(
                l,
                p.con(texto: [
                  p.texto.firstOrNull?.con(
                          rico:
                              Rico.de(p.papel.pista, Letra(color: _t.suave))) ??
                      Parrafo(TipoParrafo.texto, p.papel.pista)
                ]),
                _t)
            .dibuja(l);
      }
    }
    l.c.restore();
    if (_edita) _encima(l, k);
    l.c.restore();
    if (_g == _Gesto.marco) {
      final r = Rect.fromPoints(_baja, _hasta);
      l.rect(r.left, r.top, r.width, r.height, relleno: _marca, opaco: .12);
      l.rect(r.left, r.top, r.width, r.height, borde: _marca);
    }
    if (_trazo.length > 1) {
      l.poligono([for (final p in _trazo) (p.dx, p.dy)],
          borde: _t.acentos.first, grueso: 3 * k, cerrado: false);
    }
    final u = _una;
    if (u != null && _e == null && _edita && _g != _Gesto.mueve) {
      void asa(Offset p) => l.circulo(p.dx, p.dy, _tactil ? 7 : 5,
          relleno: 0xFFFFFF, borde: _marca, grueso: 1.6);
      _asas(u).values.forEach(asa);
      if (!u.esLinea) {
        final g = _asaGiro(u);
        final (x, y) = u.conGiro(u.x + u.w / 2, u.y);
        final a = _fuera(x, y);
        l.linea(a.dx, a.dy, g.dx, g.dy, color: _marca);
        asa(g);
      }
    }
  }

  void _encima(LienzoPantalla l, double k) {
    for (final i in _sel) {
      final p = _l.piezas[i];
      if (p.esLinea) continue;
      final q = [
        p.conGiro(p.x, p.y), p.conGiro(p.x + p.w, p.y), //
        p.conGiro(p.x + p.w, p.y + p.h), p.conGiro(p.x, p.y + p.h)
      ];
      l.poligono(q, borde: _marca, grueso: 1.4 / k, aRayas: _e != null);
    }
    for (final (v, d) in _guias) {
      v
          ? l.linea(d, 0, d, _p.alto, color: 0xE91E63, grueso: 1 / k)
          : l.linea(0, d, _p.ancho, d, color: 0xE91E63, grueso: 1 / k);
    }
    final e = _e, p = _una;
    if (e == null || p == null) return;
    final a = Acomodo(l, p, _t);
    l.girado(p.x + p.w / 2, p.y + p.h / 2, p.giro, () {
      for (final (_, x, y, w, h) in a.m.elegido(e)) {
        l.rect(a.x + x * a.k, a.y + y * a.k, w * a.k, h * a.k,
            relleno: _marca, opaco: .3);
      }
      if (_parpadeo.visible && _focoTexto.hasFocus && e.vacia) {
        final (x, y, h) = a.cursor(e.cursor);
        final f = p.relleno?.medio ?? _t.fondo.medio;
        l.rect(x - .8 / k, y, 1.8 / k, h, relleno: tintaSobre(f));
      }
    });
  }

  List<(Rect, String)> _voz(Size s) => [
        for (final p in _l.piezas)
          (
            _fuera(p.x, p.y) & Size(p.w * _k, p.h * _k),
            '${p.nombre}: ${p.imagen?.descripcion ?? p.grafico?.titulo ?? p.llano}'
          )
      ];
}
