// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/platform/carpeta_documentos.dart
//
// Dónde guarda la app los datos de la persona. En Linux, la carpeta de documentos
// la dice el programa `xdg-user-dir`, que falta en WSL y en escritorios mínimos: ahí
// `path_provider` falla y no se guardaba nada. Todo el que escribe pasa por aquí.

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<Directory> carpetaDocumentos() async {
  if (!Platform.isLinux) return getApplicationDocumentsDirectory();
  final propia = await _propia();
  // Si se empezó aquí, aquí se sigue: instalar después `xdg-user-dirs` no puede
  // hacer que desaparezcan las conversaciones.
  if (propia != null && await propia.exists()) return propia;
  try {
    return await getApplicationDocumentsDirectory();
  } on MissingPlatformDirectoryException {
    if (propia == null) rethrow;
    return propia.create(recursive: true);
  }
}

Future<Directory?> _propia() async {
  try {
    return Directory(p.join((await getApplicationSupportDirectory()).path, 'Documentos'));
  } catch (_) {
    return null;
  }
}
