// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/catalog/catalog_persistence_web.dart
//
// Variante web: `localStorage`. Solo guarda metadatos pequeños (id elegido y
// manifiesto); los modelos viven en OPFS, gestionados por wllama.
import 'dart:js_interop';

@JS('localStorage')
external _Storage? get _localStorage;

extension type _Storage(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
}

Future<String?> readCatalogFile(String name) async {
  try {
    return _localStorage?.getItem('lili.$name') ??
        _localStorage?.getItem('vierordt.$name'); // hasta la 1.26.0
  } catch (_) {
    return null;
  }
}

Future<void> writeCatalogFile(String name, String data) async {
  try {
    _localStorage?.setItem('lili.$name', data);
  } catch (_) {
    // Almacenamiento bloqueado (modo privado): se ignora, no es crítico.
  }
}
