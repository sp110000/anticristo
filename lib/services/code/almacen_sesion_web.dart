// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/almacen_sesion_web.dart
import 'dart:js_interop';

@JS('anticristoWorkspace.leer')
external JSPromise<JSString?> _leer(JSString clave);
@JS('anticristoWorkspace.escribir')
external JSPromise<JSBoolean> _escribir(JSString clave, JSString? texto);

class AlmacenSesion {
  const AlmacenSesion();

  Future<String?> leer(String clave) async {
    try {
      return (await _leer(clave.toJS).toDart)?.toDart;
    } catch (_) {
      return null;
    }
  }

  Future<bool> escribir(String clave, String? texto) async {
    try {
      return (await _escribir(clave.toJS, texto?.toJS).toDart).toDart;
    } catch (_) {
      return false;
    }
  }
}
