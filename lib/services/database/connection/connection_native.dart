// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/database/connection/connection_native.dart
//
// Variante NATIVA del backend de drift (escritorio/móvil): sqlite3 vía FFI en un
// fichero de disco. Única pieza de la DB que arrastra `dart:io` + `sqlite3` FFI;
// la selecciona `connection.dart`. Lógica movida verbatim desde `database.dart`.

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import '../../platform/carpeta_documentos.dart';
import '../../platform/nombres_anteriores.dart';

/// Abre la base de datos sobre un fichero en el directorio de documentos.
QueryExecutor openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await carpetaDocumentos();
    return NativeDatabase(await baseDeDatos(dbFolder, 'lili.db', 'vierordt_v2.db'));
  });
}
