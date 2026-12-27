// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/code/panel_vista.dart
//
// La aplicación del proyecto funcionando: página, ventana o consola.

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_colors.dart';
import '../../services/code/ejecucion.dart';
import '../../services/code/estudio.dart';
import '../../services/code/lanzador.dart';
import 'marco_vista.dart';

class PanelVista extends StatefulWidget {
  final Estudio estudio;

  /// Lleva un texto a la caja del agente.
  final void Function(String tarea) alPedir;
  const PanelVista({super.key, required this.estudio, required this.alPedir});

  @override
  State<PanelVista> createState() => _PanelVistaState();
}

class _PanelVistaState extends State<PanelVista> {
  final _entrada = TextEditingController();
  final _salida = ScrollController();
  StreamSubscription<void>? _oye;
  Ejecucion? _oida;
  String? _elegido;
  bool _abriendoNavegador = false;
  Uri? _abierta;

  Estudio get e => widget.estudio;

  @override
  void dispose() {
    _oye?.cancel();
    _entrada.dispose();
    _salida.dispose();
    super.dispose();
  }

  void _seguir() {
    final x = e.ejecucion;
    if (identical(x, _oida)) return;
    _oye?.cancel();
    _oida = x;
    _abierta = null;
    _oye = x?.cambios.listen((_) {
      if (!mounted) return;
      setState(() {});
      // Una aplicación web se abre sola la primera vez que contesta.
      if (x.url != null && _abierta == null) _navegador(x.url!);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_salida.hasClients) _salida.jumpTo(_salida.position.maxScrollExtent);
      });
    });
    if (x?.url != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && identical(x, _oida) && _abierta == null) _navegador(x!.url!);
      });
    }
  }

  Future<void> _navegador(Uri u) async {
    if (_abriendoNavegador) return;
    _abierta = u;
    _abriendoNavegador = true;
    try {
      await Lanzador.abrirNavegador(u);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('No se pudo abrir el navegador. Copia la dirección y ábrela tú.')));
      }
    } finally {
      _abriendoNavegador = false;
    }
  }

  void _enviar() {
    e.ejecucion?.anotar('${_entrada.text}\n');
    e.ejecucion?.escribir('${_entrada.text}\n');
    _entrada.clear();
  }

  @override
  Widget build(BuildContext context) {
    _seguir();
    final opciones = e.arranques;
    final x = e.ejecucion;
    final actual = opciones.where((a) => a.titulo == (_elegido ?? e.arranque?.titulo)).firstOrNull ??
        opciones.firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        child: Row(children: [
          Expanded(
            child: opciones.isEmpty
                ? const Text('Vista previa', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))
                : DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      isDense: true,
                      value: actual!.titulo,
                      style: TextStyle(fontSize: 13, color: AppColors.text),
                      onChanged: (v) => setState(() => _elegido = v),
                      items: [
                        for (final t in {for (final a in opciones) a.titulo})
                          DropdownMenuItem(value: t, child: Text(t, overflow: TextOverflow.ellipsis))
                      ],
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          if (x != null && x.viva)
            TextButton.icon(
                onPressed: () async {
                  await x.detener();
                  e.avisar(false);
                },
                icon: const Icon(Icons.stop, size: 18),
                label: const Text('Parar')),
          FilledButton.icon(
              onPressed: actual == null ? null : () => e.ver(actual),
              icon: Icon(x?.viva == true ? Icons.refresh : Icons.play_arrow, size: 18),
              label: Text(x?.viva == true ? 'Reiniciar' : 'Ver')),
        ]),
      ),
      const Divider(height: 1),
      Expanded(child: x == null ? _vacio(opciones) : _cuerpo(x)),
    ]);
  }

  Widget _vacio(List<Arranque> opciones) => ListView(padding: const EdgeInsets.all(16), children: [
    Row(children: [
      Icon(Icons.web_outlined, color: AppColors.teal),
      const SizedBox(width: 10),
      const Expanded(child: Text('Vista previa', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700))),
    ]),
    const SizedBox(height: 12),
    Text(
            opciones.isNotEmpty
                ? 'Pulsa «Ver» para poner en marcha la aplicación. Mientras esté abierta, '
                    'lo que edites tú o el agente llega a ella sin guardar nada en el proyecto.'
                : Lanzador.disponible
                    ? 'No encuentro por dónde arranca este proyecto. Abre en el editor el archivo '
                        'principal y vuelve aquí.'
                    : 'En este dispositivo se pueden ver páginas web, JavaScript, SVG y Markdown. '
                        'Los programas en otros lenguajes se editan aquí y se ejecutan en Linux.',
            style: TextStyle(color: AppColors.textMuted, height: 1.45)),
        for (final f in e.faltaParaVer)
          Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(f, style: TextStyle(fontSize: 13, color: AppColors.warning))),
      ]);

  Widget _cuerpo(Ejecucion x) {
    final fallo = x.errores || (!x.viva && !x.detenida && (x.codigo ?? 0) != 0);
    final pagina = x is PaginaEnMarco && x.viva;
    final ventana = x.pantalla != null && x.viva;
    return LayoutBuilder(builder: (context, box) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (pagina)
          Expanded(
            flex: 3,
            child: MarcoVista(
                key: ObjectKey(x),
                html: x.html,
                alMensaje: x.registrar,
                alIr: x.ir),
          )
        else if (ventana)
          Expanded(flex: 3, child: _Ventana(x)),
        if (x.url case final u?) _direccion(u),
        if (pagina || ventana) const Divider(height: 1),
        if (box.maxHeight > 220 || !(pagina || ventana)) Expanded(child: _consola(x, fallo)),
      ]);
    });
  }

  Widget _direccion(Uri u) => Container(
        color: AppColors.surface,
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        child: Row(children: [
          Expanded(
              child: Text('Abierta en ${u.host}:${u.port}, solo en este equipo',
                  overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
          IconButton(
              tooltip: 'Copiar la dirección',
              onPressed: () => Clipboard.setData(ClipboardData(text: '$u')),
              icon: const Icon(Icons.copy, size: 18)),
          TextButton(onPressed: () => _navegador(u), child: const Text('Abrir en el navegador')),
        ]),
      );

  Widget _consola(Ejecucion x, bool fallo) => Container(
    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: SingleChildScrollView(
              controller: _salida,
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                  [
                    if (x.salida.isNotEmpty) x.salida.trimRight(),
                    if (!x.viva)
                      x.detenida ? '— Parada —' : '— Terminó con código ${x.codigo} —'
                    else if (x.salida.isEmpty)
                      '— En marcha —',
                  ].join('\n'),
          style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 12,
                      height: 1.5,
            color: AppColors.text)),
            ),
          ),
          if (fallo)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: FilledButton.icon(
                    onPressed: e.bloqueado ? null : () => widget.alPedir(e.tareaDelError),
                    icon: const Icon(Icons.build_outlined, size: 16),
                    label: const Text('Pedir al agente que lo corrija')),
              ),
            ),
          if (x.viva && x is! PaginaEnMarco && e.arranque?.pagina != true)
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _entrada,
                  autocorrect: false,
                  style: TextStyle(
                      fontFamily: 'JetBrainsMono', fontSize: 13, color: AppColors.text),
                  cursorColor: AppColors.teal,
                  decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.all(12),
                      hintText: 'Escribir al programa',
                      hintStyle: TextStyle(color: AppColors.textMuted)),
                  onSubmitted: (_) => _enviar(),
                ),
              ),
              IconButton(
                  tooltip: 'Enviar',
                  onPressed: _enviar,
                  icon: Icon(Icons.send_rounded, size: 19, color: AppColors.teal)),
            ]),
        ]),
      );
}

/// Pantalla virtual de una aplicación de ventanas, con ratón y teclado.
class _Ventana extends StatefulWidget {
  final Ejecucion x;
  const _Ventana(this.x);

  @override
  State<_Ventana> createState() => _VentanaState();
}

class _VentanaState extends State<_Ventana> {
  ui.Image? _img;
  Pantalla? _pintada;
  final _foco = FocusNode();

  void _decodificar() {
    final p = widget.x.pantalla;
    if (p == null || identical(p, _pintada)) return;
    _pintada = p;
    ui.decodeImageFromPixels(p.bgra, p.ancho, p.alto, ui.PixelFormat.bgra8888, (i) {
      if (!mounted) return i.dispose();
      setState(() {
        _img?.dispose();
        _img = i;
      });
    });
  }

  @override
  void dispose() {
    _img?.dispose();
    _foco.dispose();
    super.dispose();
  }

  /// Teclas sin carácter → símbolos de X11.
  static final _simbolos = {
    LogicalKeyboardKey.enter: 0xff0d, LogicalKeyboardKey.numpadEnter: 0xff0d,
    LogicalKeyboardKey.backspace: 0xff08, LogicalKeyboardKey.tab: 0xff09,
    LogicalKeyboardKey.escape: 0xff1b, LogicalKeyboardKey.delete: 0xffff,
    LogicalKeyboardKey.arrowLeft: 0xff51, LogicalKeyboardKey.arrowUp: 0xff52,
    LogicalKeyboardKey.arrowRight: 0xff53, LogicalKeyboardKey.arrowDown: 0xff54,
    LogicalKeyboardKey.home: 0xff50, LogicalKeyboardKey.end: 0xff57,
    LogicalKeyboardKey.pageUp: 0xff55, LogicalKeyboardKey.pageDown: 0xff56,
    LogicalKeyboardKey.space: 0x20,
    LogicalKeyboardKey.shiftLeft: 0xffe1, LogicalKeyboardKey.shiftRight: 0xffe2,
    LogicalKeyboardKey.controlLeft: 0xffe3, LogicalKeyboardKey.controlRight: 0xffe4,
    LogicalKeyboardKey.altLeft: 0xffe9,
    for (var i = 0; i < 12; i++)
      LogicalKeyboardKey(LogicalKeyboardKey.f1.keyId + i): 0xffbe + i,
  };

  KeyEventResult _tecla(FocusNode _, KeyEvent k) {
    final s = _simbolos[k.logicalKey];
    final id = k.logicalKey.keyId;
    if (s != null) {
      if (k is! KeyRepeatEvent) widget.x.tecla(s, k is KeyDownEvent);
    } else if (id >= 0x61 && id <= 0x7a &&
        (k is KeyUpEvent || k.character == String.fromCharCode(id))) {
      // Las letras van como tecla física: los juegos necesitan saber cuándo se
      // sueltan.
      if (k is! KeyRepeatEvent) widget.x.tecla(id, k is KeyDownEvent);
    } else if (k is! KeyUpEvent && (k.character ?? '').isNotEmpty) {
      widget.x.texto(k.character!);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    _decodificar();
    final i = _img;
    if (i == null) return const SizedBox();
    return Container(
      color: AppColors.black,
      alignment: Alignment.center,
      child: AspectRatio(
        aspectRatio: i.width / i.height,
        child: LayoutBuilder(builder: (context, box) {
          (int, int) en(Offset o) => (
                (o.dx / box.maxWidth * i.width).round().clamp(0, i.width - 1),
                (o.dy / box.maxHeight * i.height).round().clamp(0, i.height - 1)
              );
          var boton = 1;
          return Focus(
            focusNode: _foco,
            autofocus: true,
            onKeyEvent: _tecla,
            child: Listener(
              onPointerDown: (d) {
                _foco.requestFocus();
                boton = d.buttons & kSecondaryButton != 0 ? 3 : 1;
                final (x, y) = en(d.localPosition);
                widget.x.raton(x, y, boton: boton, abajo: true);
              },
              onPointerUp: (d) {
                final (x, y) = en(d.localPosition);
                widget.x.raton(x, y, boton: boton);
              },
              onPointerMove: (d) {
                final (x, y) = en(d.localPosition);
                widget.x.raton(x, y);
              },
              onPointerHover: (d) {
                final (x, y) = en(d.localPosition);
                widget.x.raton(x, y);
              },
              onPointerSignal: (d) {
                if (d is! PointerScrollEvent) return;
                final (x, y) = en(d.localPosition);
                final b = d.scrollDelta.dy > 0 ? 5 : 4;
                widget.x.raton(x, y, boton: b, abajo: true);
                widget.x.raton(x, y, boton: b);
              },
              child: RawImage(image: i, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
            ),
          );
        }),
      ),
    );
  }
}
