// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/catalog/catalog_persistence_io.dart
//
// Variante nativa: ficheros JSON en el directorio de documentos de la app.
import 'dart:io';

import 'package:path/path.dart' as p;
import '../platform/carpeta_documentos.dart';

Future<File> _file(String name) async {
  final base = await carpetaDocumentos();
  return File(p.join(base.path, name));
}

Future<String?> readCatalogFile(String name) async {
  try {
    final f = await _file(name);
    return await f.exists() ? await f.readAsString() : null;
  } catch (_) {
    return null;
  }
}

Future<void> writeCatalogFile(String name, String data) async {
  final f = await _file(name);
  await f.writeAsString(data, flush: true);
}
