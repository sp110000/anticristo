// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/platform/file_ops_web.dart
//
import 'dart:js_interop';
import 'dart:typed_data';

const _prefijo = 'opfs-pdf://';

@JS('liliPdf.guardar')
external JSPromise<JSString> _guardar(JSUint8Array bytes);
@JS('liliPdf.leer')
external JSPromise<JSUint8Array> _leer(String id);
@JS('liliPdf.borrar')
external JSPromise<JSAny?> _borrar(String id);

Future<String> guardarPdf(Uint8List bytes) async =>
    '$_prefijo${(await _guardar(bytes.toJS).toDart).toDart}';

Future<Uint8List?> leerPdf(String path) async {
  if (!path.startsWith(_prefijo)) return null;
  try {
    return (await _leer(path.substring(_prefijo.length)).toDart).toDart;
  } catch (_) {
    return null; // La copia puede haber sido expulsada por el navegador.
  }
}

Future<void> deleteFileIfExists(String path) async {
  if (path.startsWith(_prefijo)) await _borrar(path.substring(_prefijo.length)).toDart;
}
