// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/database/connection/connection_native.dart
//
// Variante NATIVA del backend de drift (escritorio/móvil): sqlite3 vía FFI en un
// fichero de disco. Única pieza de la DB que arrastra `dart:io` + `sqlite3` FFI;
// la selecciona `connection.dart`. Lógica movida verbatim desde `database.dart`.

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import '../../platform/carpeta_documentos.dart';

/// Abre la base de datos sobre un fichero en el directorio de documentos.
QueryExecutor openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await carpetaDocumentos();
    // Nombre `_v2` para forzar una DB nueva (ver historia de migración FTS).
    final file = File(p.join(dbFolder.path, 'vierordt_v2.db'));
    return NativeDatabase(file);
  });
}
