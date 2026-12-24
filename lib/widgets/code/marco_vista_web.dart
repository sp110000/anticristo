import 'dart:js_interop';

import 'package:flutter/widgets.dart';

import '../../services/code/vista_web.dart';

@JS('anticristoWorkspace.montarVista')
external JSPromise<JSAny?> _montar(JSObject marco, JSString html, JSString politica, JSFunction avisar);
@JS('anticristoWorkspace.cerrarVista')
external void _cerrar(JSObject marco);

extension type _Elemento(JSObject _) implements JSObject {
  external void setAttribute(String nombre, String valor);
}

class MarcoVista extends StatefulWidget {
  static bool get disponible => true;
  final String html;
  final void Function(String nivel, String texto) alMensaje;
  final void Function(String ruta) alIr;
  const MarcoVista({super.key, required this.html, required this.alMensaje, required this.alIr});

  @override
  State<MarcoVista> createState() => _MarcoVistaState();
}

class _MarcoVistaState extends State<MarcoVista> {
  _Elemento? _marco;

  Future<void> _pintar() async {
    final m = _marco;
    if (m == null) return;
    try {
      await _montar(m, widget.html.toJS, VistaWeb.politica.toJS,
          ((JSString nivel, JSString texto, JSString ir) {
        if (!mounted) return;
        ir.toDart.isEmpty
            ? widget.alMensaje(nivel.toDart, texto.toDart)
            : widget.alIr(ir.toDart);
      }).toJS).toDart;
    } catch (e) {
      if (mounted) widget.alMensaje('error', '$e'.replaceFirst('Error: ', ''));
    }
  }

  @override
  void didUpdateWidget(MarcoVista old) {
    super.didUpdateWidget(old);
    if (old.html != widget.html) _pintar();
  }

  @override
  void dispose() {
    if (_marco case final m?) _cerrar(m);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
      tagName: 'iframe',
      onElementCreated: (e) {
        final m = _marco = _Elemento(e as JSObject);
        m.setAttribute('title', 'Vista previa');
        m.setAttribute('style', 'border:0;width:100%;height:100%;background:#fff');
        m.setAttribute('referrerpolicy', 'no-referrer');
        _pintar();
      });
}
