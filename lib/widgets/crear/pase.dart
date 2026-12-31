// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/crear/pase.dart
//
// Una lámina a cualquier tamaño, y presentar a pantalla completa.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/crear/edicion.dart' show Sitio;
import '../../services/crear/presentacion.dart';
import '../icono_lili.dart';
import 'lienzo_pantalla.dart';

class LaminaVista extends StatelessWidget {
  final Presentacion presentacion;
  final int cual;
  const LaminaVista(this.presentacion, this.cual, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = presentacion;
    return Center(
        child: AspectRatio(
      aspectRatio: p.ancho / p.alto,
      child: ClipRect(
          child: CustomPaint(
              painter: Dibujo((l, s) {
                l.c.scale(s.width / p.ancho);
                p.dibuja(l, cual);
              },
                  clave: (
                    p.laminas[cual], p.tema, p.pie, p.numeros, cual, //
                    LienzoPantalla.version
                  ),
                  voz: (s) => [
                        for (final x in p.laminas[cual].piezas)
                          if (x.escrita || x.imagen != null)
                            (
                              Rect.fromLTWH(
                                  x.x * s.width / p.ancho,
                                  x.y * s.width / p.ancho,
                                  x.w * s.width / p.ancho,
                                  x.h * s.width / p.ancho),
                              x.imagen?.descripcion ?? x.llano
                            )
                      ]),
              child: const SizedBox.expand())),
    ));
  }
}

/// Toque, flechas o espacio para avanzar.
class Pase extends StatefulWidget {
  final Presentacion presentacion;
  final int desde;
  const Pase(this.presentacion, {super.key, this.desde = 0});

  @override
  State<Pase> createState() => _PaseState();
}

/// Encima de todo, también del menú lateral, que tiene su propio navegador.
Future<void> presentar(BuildContext context, Presentacion p, int desde) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
        fullscreenDialog: true, builder: (_) => Pase(p, desde: desde)));

class _PaseState extends State<Pase> with TickerProviderStateMixin {
  Presentacion get _p => widget.presentacion;
  late int _i = widget.desde;

  /// Toques dados en esta lámina, y la de la que se viene.
  int _paso = 0;
  int? _antes;
  bool _notas = false, _negro = false, _atras = false;
  final _inicio = DateTime.now();
  Timer? _solo, _reloj;
  late final _cambio = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 550), value: 1);
  late final _entra = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 450), value: 1);
  Map<int, int?> _yaEstaban = const {};

  @override
  void initState() {
    super.initState();
    unawaited(
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    _programa();
  }

  @override
  void dispose() {
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    _solo?.cancel();
    _reloj?.cancel();
    _cambio.dispose();
    _entra.dispose();
    super.dispose();
  }

  void _programa() {
    _solo?.cancel();
    final s = _p.laminas[_i].segundos;
    if (s == null || _negro) return;
    _solo = Timer(Duration(milliseconds: (s * 1000).round()), () {
      if (mounted) _ir(1, entera: true);
    });
  }

  int? _otra(int n) {
    for (var k = _i + n; k >= 0 && k < _p.laminas.length; k += n) {
      if (!_p.laminas[k].oculta) return k;
    }
    return null;
  }

  /// [entera]: sin pararse en lo que falta por salir.
  void _ir(int n, {bool entera = false}) {
    if (_negro) return setState(() => _negro = false);
    final l = _p.laminas[_i];
    if (!entera && (n > 0 ? _paso < l.pasos : _paso > 0)) {
      setState(() {
        _yaEstaban = l.visibles(n > 0 ? _paso : _paso - 1);
        _paso += n;
      });
      n > 0 ? unawaited(_entra.forward(from: 0)) : _entra.value = 1;
      return;
    }
    final k = _otra(n);
    if (k == null) return;
    setState(() {
      _antes = _i;
      _atras = n < 0;
      _i = k;
      _paso = n > 0 ? 0 : _p.laminas[k].pasos;
      _yaEstaban = _p.laminas[k].visibles(_paso);
      _entra.value = 1;
    });
    final con = MediaQuery.maybeDisableAnimationsOf(context) != true;
    con && n > 0 && _p.laminas[k].transicion != Transicion.ninguna
        ? unawaited(_cambio.forward(from: 0))
        : _cambio.value = 1;
    _programa();
  }

  void _pinta(LienzoPantalla l, Size s) {
    final k = s.width / _p.ancho;
    void lamina(int i, Map<int, int?> ve) {
      l.c.save();
      l.c.scale(k);
      l.c.clipRect(Rect.fromLTWH(0, 0, _p.ancho, _p.alto));
      _p.dibuja(l, i, ve: ve);
      l.c.restore();
    }

    final x = _p.laminas[_i], t = Curves.easeInOut.transform(_cambio.value);
    final va = x.visibles(_paso);
    void nueva() {
      if (_entra.value >= 1) return lamina(_i, va);
      _conEntradas(l, k, va);
    }

    final a = _antes;
    if (t >= 1 || a == null || _atras) return nueva();
    void corrida(double dx, void Function() f) {
      l.c.save();
      l.c.translate(dx, 0);
      f();
      l.c.restore();
    }

    void vieja() => lamina(a, _p.laminas[a].visibles(_p.laminas[a].pasos));
    switch (x.transicion) {
      case Transicion.empuje:
        corrida(-s.width * t, vieja);
        corrida(s.width * (1 - t), nueva);
      case Transicion.tapar:
        vieja();
        corrida(s.width * (1 - t), nueva);
      case Transicion.barrido:
        vieja();
        l.recortado(s.width * (1 - t), 0, s.width * t, s.height, nueva);
      case Transicion.acercar:
        vieja();
        l.c.save();
        l.c.translate(s.width / 2, s.height / 2);
        l.c.scale(math.max(.01, t));
        l.c.translate(-s.width / 2, -s.height / 2);
        nueva();
        l.c.restore();
      case Transicion.fundido || Transicion.ninguna:
        vieja();
        l.c.saveLayer(Offset.zero & s,
            Paint()..color = Colors.black.withValues(alpha: t));
        nueva();
        l.c.restore();
    }
  }

  void _conEntradas(LienzoPantalla l, double k, Map<int, int?> va) {
    final t = Curves.easeOut.transform(_entra.value), tema = _p.temaDe(_i);
    final piezas = _p.laminas[_i].piezas;
    l.c.save();
    l.c.scale(k);
    l.c.clipRect(Rect.fromLTWH(0, 0, _p.ancho, _p.alto));
    _p.dibujaFondo(l, _i);
    for (final (i, p) in piezas.indexed) {
      if (!va.containsKey(i)) continue;
      final antes = _yaEstaban.containsKey(i), hasta = va[i];
      if (antes) {
        dibujaPieza(l, p, tema, hastaParrafo: _yaEstaban[i]);
        if (_yaEstaban[i] == hasta) continue;
      }
      // Lo que entra; si la pieza ya estaba, solo su párrafo nuevo.
      void f() {
        if (!antes || hasta == null) {
          return dibujaPieza(l, p, tema, hastaParrafo: hasta);
        }
        final a = Acomodo(l, p, tema);
        final (_, y, _) = a.cursor(Sitio(hasta - 1, 0));
        l.recortado(p.x - 40, y, p.w + 80, _p.alto * 2,
            () => a.dibuja(l, hastaParrafo: hasta));
      }

      final c = Rect.fromLTWH(p.x, p.y, p.w, p.h);
      l.c.save();
      switch (p.entrada) {
        case Entrada.funde:
          l.c.saveLayer(
              null, Paint()..color = Colors.black.withValues(alpha: t));
          f();
          l.c.restore();
        case Entrada.sube:
          l.c.translate(0, (_p.alto - p.y) * (1 - t));
          f();
        case Entrada.barre:
          l.c.clipRect(Rect.fromLTRB(c.left - 20, -_p.alto,
              c.left - 20 + (c.width + 40) * t, _p.alto * 2));
          f();
        case Entrada.crece:
          l.c.translate(c.center.dx, c.center.dy);
          l.c.scale(math.max(.01, t));
          l.c.translate(-c.center.dx, -c.center.dy);
          f();
        case Entrada.aparece || Entrada.ninguna:
          f();
      }
      l.c.restore();
    }
    l.c.restore();
  }

  String get _tiempo {
    final d = DateTime.now().difference(_inicio);
    return '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l = _p.laminas[_i];
    final sig = _otra(1);
    final ultimo = sig == null && _paso >= l.pasos;
    return Scaffold(
      backgroundColor: Colors.black,
      body: CallbackShortcuts(
        bindings: {
          for (final k in [
            LogicalKeyboardKey.arrowRight,
            LogicalKeyboardKey.arrowDown,
            LogicalKeyboardKey.space,
            LogicalKeyboardKey.enter,
            LogicalKeyboardKey.pageDown
          ])
            SingleActivator(k): () => _ir(1),
          for (final k in [
            LogicalKeyboardKey.arrowLeft,
            LogicalKeyboardKey.arrowUp,
            LogicalKeyboardKey.backspace,
            LogicalKeyboardKey.pageUp
          ])
            SingleActivator(k): () => _ir(-1),
          for (final k in [LogicalKeyboardKey.keyB, LogicalKeyboardKey.period])
            SingleActivator(k): () => setState(() => _negro = !_negro),
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.maybePop(context),
        },
        child: Focus(
          autofocus: true,
          child: SafeArea(
            child: Column(children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _ir(1),
                  onHorizontalDragEnd: (d) =>
                      _ir((d.primaryVelocity ?? 0) > 0 ? -1 : 1),
                  child: _negro
                      ? const SizedBox.expand()
                      : Center(
                          child: AspectRatio(
                              aspectRatio: _p.ancho / _p.alto,
                              child: Semantics(
                                label: 'Lámina ${_i + 1}: ${l.titulo}',
                                child: ClipRect(
                                    child: CustomPaint(
                                        painter: Dibujo(_pinta,
                                            ademas: Listenable.merge(
                                                [_cambio, _entra])),
                                        child: const SizedBox.expand())),
                              ))),
                ),
              ),
              if (_notas)
                ConstrainedBox(
                    constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * .3),
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                  child: SingleChildScrollView(
                                      child: Text(
                                          l.notas.isEmpty
                                              ? 'Sin notas en esta lámina.'
                                              : l.notas,
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15)))),
                              if (sig != null) ...[
                                const SizedBox(width: 12),
                                SizedBox(
                                    width: 130,
                                    child: Column(children: [
                                      Text('Después · $_tiempo',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 12)),
                                      const SizedBox(height: 4),
                                      Flexible(child: LaminaVista(_p, sig)),
                                    ])),
                              ],
                            ]))),
              Row(children: [
                IconButton(
                    tooltip: 'Cerrar',
                    color: Colors.white,
                    onPressed: () => Navigator.pop(context),
                    icon: const IconoLili(Icons.close)),
                Expanded(
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                            onPressed: () {
                              setState(() => _notas = !_notas);
                              _reloj?.cancel();
                              _reloj = _notas
                                  ? Timer.periodic(const Duration(seconds: 1),
                                      (_) => setState(() {}))
                                  : null;
                            },
                            child: Text(_notas ? 'Ocultar notas' : 'Notas',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white))))),
                IconButton(
                    tooltip: 'Anterior',
                    color: Colors.white,
                    onPressed:
                        _paso == 0 && _otra(-1) == null ? null : () => _ir(-1),
                    icon: const IconoLili(Icons.chevron_left)),
                Text('${_i + 1} / ${_p.laminas.length}',
                    style: const TextStyle(color: Colors.white)),
                IconButton(
                    tooltip: 'Siguiente',
                    color: Colors.white,
                    onPressed: ultimo ? null : () => _ir(1),
                    icon: const IconoLili(Icons.chevron_right)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
