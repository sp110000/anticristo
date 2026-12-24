import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class MarcoVista extends StatefulWidget {
  static bool get disponible => Platform.isAndroid;
  final String html;
  final void Function(String nivel, String texto) alMensaje;
  final void Function(String ruta) alIr;
  const MarcoVista({super.key, required this.html, required this.alMensaje, required this.alIr});

  @override
  State<MarcoVista> createState() => _MarcoVistaState();
}

class _MarcoVistaState extends State<MarcoVista> {
  MethodChannel? _canal;

  void _creada(int id) {
    final c = _canal = MethodChannel('anticristo/vista/$id');
    c.setMethodCallHandler((l) async {
      if (!mounted) return;
      final a = (l.arguments as Map).cast<String, String>();
      l.method == 'ir'
          ? widget.alIr(a['ruta']!)
          : widget.alMensaje(a['nivel']!, a['texto']!);
    });
    c.invokeMethod<void>('cargar', widget.html);
  }

  @override
  void didUpdateWidget(MarcoVista old) {
    super.didUpdateWidget(old);
    if (old.html != widget.html) _canal?.invokeMethod<void>('cargar', widget.html);
  }

  @override
  Widget build(BuildContext context) => AndroidView(
      viewType: 'anticristo/vista',
      onPlatformViewCreated: _creada,
      // La página recibe todos los gestos: dentro puede haber un juego.
      gestureRecognizers: const {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)});
}
