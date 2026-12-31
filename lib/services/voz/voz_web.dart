// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/voz/voz_web.dart
//
// Web: `globalThis.lili.leer/detener` (web/wllama_glue.js), que usa
// speechSynthesis SOLO con voces `localService` (las de red mandarían el
// texto a un servidor).

import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';

@JS('lili.vozDisponible')
external bool _vozDisponible();

@JS('lili.leer')
external void _leer(String texto);

@JS('lili.detenerVoz')
external void _detener();

@JS('lili.hablando')
external bool _hablando();

/// Texto que se está leyendo ahora (o `null`): el botón de la burbuja que lo
/// lee se convierte en «Detener».
final ValueNotifier<String?> textoLeyendo = ValueNotifier<String?>(null);
Timer? _vigia;

bool get vozDisponible {
  try {
    return _vozDisponible();
  } catch (_) {
    return false;
  }
}

void leerEnVozAlta(String texto) {
  try {
    _leer(texto);
  } catch (_) {
    return;
  }
  textoLeyendo.value = texto;
  // speechSynthesis no avisa a Dart al terminar: se comprueba cada medio
  // segundo (con margen inicial: `speaking` tarda en ponerse a true).
  _vigia?.cancel();
  var ticks = 0;
  _vigia = Timer.periodic(const Duration(milliseconds: 500), (t) {
    ticks++;
    bool sigue;
    try {
      sigue = _hablando();
    } catch (_) {
      sigue = false;
    }
    if (!sigue && ticks > 2) {
      t.cancel();
      if (textoLeyendo.value == texto) textoLeyendo.value = null;
    }
  });
}

void detenerVoz() {
  _vigia?.cancel();
  textoLeyendo.value = null;
  try {
    _detener();
  } catch (_) {}
}
