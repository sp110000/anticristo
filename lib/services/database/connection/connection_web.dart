// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/database/connection/connection_web.dart
//
// Variante WEB del backend de drift: sqlite3 compilado a **WebAssembly** con
// persistencia en el navegador (OPFS/IndexedDB según soporte). No arrastra
// `dart:io` ni el FFI de sqlite3. La selecciona `connection.dart`.
//
// ⚠️ Requiere DOS assets en `web/` (binarios, no versionados aquí):
//   1) `web/drift_worker.js`  — worker PRECOMPILADO de drift. Descargar de la
//      release de drift que coincida con `pubspec.lock` (hoy **drift 2.31.0**),
//      pestaña Assets:
//        https://github.com/simolus3/drift/releases/tag/drift-2.31.0
//      (Alternativa: autocompilar con `dart compile js -O4` un `.dart` que llame
//       a `WasmDatabase.workerMainForOpen()`; produce `*.dart.js` → ajustar el
//       nombre de `driftWorkerUri` abajo.)
//   2) `web/sqlite3.wasm`  — NO está en las releases de drift; viene del paquete
//      `sqlite3` (`simolus3/sqlite3.dart`). Descargar el asset `sqlite3.wasm` de
//      la release que corresponda a la versión de `sqlite3` en `pubspec.lock`
//      (hoy **2.9.4**):
//        https://github.com/simolus3/sqlite3.dart/releases
//
// El dev-server de Flutter sirve `.wasm` con `Content-Type: application/wasm`
// automáticamente; producción debe configurarlo. Si falta `sqlite3.wasm`, el
// servidor devuelve el `index.html` de fallback y el navegador falla con
// "Incorrect response MIME type. Expected 'application/wasm'".

import 'dart:js_interop';

import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';

import '../../diagnostico/diagnostico_navegador.dart';

@JS('localStorage')
external _Almacen? get _almacen;

extension type _Almacen(JSObject _) implements JSObject {
  external String? getItem(String clave);
  external void setItem(String clave, String valor);
}

const _nombre = 'lili', _antes = 'vierordt_v2', _marca = 'lili.base';

/// Hasta la 1.26.0 la base tenía otro nombre. Se copia al nuevo y la anterior se
/// borra al abrir la web la vez siguiente, cuando la copia ya ha servido: si se
/// quedara, un chat borrado seguiría en ella.
Future<Uint8List?> _traerAnterior() async {
  String? paso;
  try {
    paso = _almacen?.getItem(_marca);
  } catch (_) {/* almacenamiento bloqueado */}
  if (paso == 'limpia') return null;
  Uint8List? datos;
  try {
    final p = await WasmDatabase.probe(
        sqlite3Uri: Uri.parse('sqlite3.wasm'),
        driftWorkerUri: Uri.parse('drift_worker.js'),
        databaseName: _antes);
    for (final b in p.existingDatabases.where((b) => b.$2 == _antes)) {
      paso == null ? datos ??= await p.exportDatabase(b) : await p.deleteDatabase(b);
    }
    _almacen?.setItem(_marca, paso == null && datos != null ? 'copiada' : 'limpia');
  } catch (e) {
    // Sin copia no se marca nada: se vuelve a intentar.
    anotarEnNavegador('base de datos anterior', '$e');
  }
  return datos;
}

/// Abre la base de datos con el backend WASM de drift.
QueryExecutor openConnection() {
  return LazyDatabase(() async {
    final anterior = await _traerAnterior();
    final result = await WasmDatabase.open(
      databaseName: _nombre,
      initializeDatabase: () => anterior,
      sqlite3Uri: Uri.parse('sqlite3.wasm'),
      driftWorkerUri: Uri.parse('drift_worker.js'),
    );
    // Qué almacenamiento eligió drift (OPFS, IndexedDB, memoria…) y qué le
    // faltó: visible en «Diagnóstico del navegador».
    anotarEnNavegador(
      'base de datos (informativo)',
      'implementación: ${result.chosenImplementation.name}; '
          'faltan: ${result.missingFeatures.map((f) => f.name).join(', ')}',
    );
    return result.resolvedExecutor;
  });
}
