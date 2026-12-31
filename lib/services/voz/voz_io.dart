// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/voz/voz_io.dart
//
// Nativo: lectura en voz alta con el motor de voz del sistema (flutter_tts).
// Android: SOLO voces que no requieren red (`network_required` = 0); si no
// hay ninguna, no se lee. Windows: voces de Windows (WinRT), locales.
// Linux y macOS: sin lectura (flutter_tts no tiene implementación en Linux y
// macOS no tiene motor de LILI).

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:logging/logging.dart';

import 'texto_plano.dart';

final _log = Logger('Voz');

/// Texto que se está leyendo ahora (o `null`): el botón de la burbuja que lo
/// lee se convierte en «Detener».
final ValueNotifier<String?> textoLeyendo = ValueNotifier<String?>(null);

bool get vozDisponible => Platform.isAndroid || Platform.isWindows;

FlutterTts? _tts;
bool _preparado = false;

Future<FlutterTts?> _motor() async {
  if (_preparado) return _tts;
  _preparado = true;
  final tts = FlutterTts();
  void fin() => textoLeyendo.value = null;
  tts.setCompletionHandler(fin);
  tts.setCancelHandler(fin);
  tts.setErrorHandler((m) {
    _log.warning('error de voz: $m');
    fin();
  });
  try {
    final crudas = (await tts.getVoices as List?) ?? const [];
    final voces = [
      for (final v in crudas)
        if (v is Map) {for (final e in v.entries) '${e.key}': '${e.value}'},
    ];
    final voz = elegirVozLocal(voces);
    if (voz == null) {
      _log.warning('sin voces locales: no se leerá en voz alta');
      return null;
    }
    await tts.setVoice({'name': voz['name']!, 'locale': voz['locale']!});
    _tts = tts;
  } catch (e) {
    _log.warning('no se pudo preparar la voz: $e');
  }
  return _tts;
}

Future<void> leerEnVozAlta(String texto) async {
  if (!vozDisponible) return;
  final tts = await _motor();
  if (tts == null) return;
  try {
    await tts.stop();
    textoLeyendo.value = texto;
    await tts.speak(textoPlano(texto));
  } catch (e) {
    _log.warning('no se pudo leer: $e');
    textoLeyendo.value = null;
  }
}

Future<void> detenerVoz() async {
  textoLeyendo.value = null;
  try {
    await _tts?.stop();
  } catch (_) {}
}
