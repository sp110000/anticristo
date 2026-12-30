// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/favorites_persistence_io.dart
//
// Variante NATIVA: persiste los favoritos en `favorites.json` en el directorio
// de documentos de la app. La selecciona `favorites_persistence.dart`.

import 'dart:io';

import 'package:path/path.dart' as p;
import 'platform/carpeta_documentos.dart';

Future<File> _file() async {
  final base = await carpetaDocumentos();
  return File(p.join(base.path, 'favorites.json'));
}

/// Lee el JSON crudo de favoritos (o null si no existe).
Future<String?> readFavoritesRaw() async {
  final f = await _file();
  if (await f.exists()) return f.readAsString();
  return null;
}

/// Escribe el JSON crudo de favoritos.
Future<void> writeFavoritesRaw(String data) async {
  final f = await _file();
  await f.writeAsString(data);
}
