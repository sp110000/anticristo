// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/boveda/custodia_app_web.dart
//
// En el navegador, la clave va cifrada con otra que el propio navegador guarda y no
// deja sacar (web/boveda.js). Quien pueda abrir este perfil del navegador puede leer
// las conversaciones: una página no tiene dónde esconder nada de su dueño.
import 'dart:js_interop';
import 'dart:typed_data';

import 'boveda.dart';

@JS('liliBoveda.clave')
external JSPromise<JSUint8Array> _clave(JSBoolean nueva);

Future<(Uint8List, Guarda)> custodiaDeLaApp({bool nueva = false}) async {
  try {
    return ((await _clave(nueva.toJS).toDart).toDart, Guarda.sistema);
  } catch (_) {
    throw const ClaveInaccesible('El navegador no deja guardar la clave. Suele pasar en ventanas privadas.');
  }
}
