// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/almacen_sesion_web.dart
import 'dart:js_interop';

@JS('liliWorkspace.leer')
external JSPromise<JSString?> _leer(JSString clave);
@JS('liliWorkspace.escribir')
external JSPromise<JSBoolean> _escribir(JSString clave, JSString? texto);

@JS('liliWorkspace.claves')
external JSPromise<JSArray<JSString>> _claves();

class SitioSesion {
  const SitioSesion();

  Future<List<String>> claves() async =>
      [for (final k in (await _claves().toDart).toDart) k.toDart];
  Future<String?> leer(String clave) async => (await _leer(clave.toJS).toDart)?.toDart;
  Future<void> escribir(String clave, String? texto) async =>
      await _escribir(clave.toJS, texto?.toJS).toDart;
}
