// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/ficheros_proyecto_io.dart
//
// Acceso a ficheros de un proyecto importado (escritorio). La ruta relativa
// ya viene validada por `MarcaArchivo.ruta` (sin `..` ni absolutas) y aquí se
// comprueba otra vez que el resultado queda DENTRO de la raíz.

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

bool get ficherosProyectoDisponibles =>
    Platform.isLinux || Platform.isWindows || Platform.isMacOS;

String _resolver(String raiz, String ruta) {
  final r = p.normalize(p.join(raiz, ruta));
  if (!p.isWithin(p.normalize(raiz), r)) {
    throw ArgumentError('La ruta sale de la carpeta del proyecto: $ruta');
  }
  return r;
}

Future<bool> existeFicheroProyecto(String raiz, String ruta) =>
    File(_resolver(raiz, ruta)).exists();

Future<String?> leerFicheroProyecto(String raiz, String ruta) async {
  final f = File(_resolver(raiz, ruta));
  return await f.exists() ? f.readAsString() : null;
}

/// Escribe [contenido] en [ruta]. Si el fichero existía, guarda antes una
/// copia `<fichero>.vierordt.bak` junto a él (para deshacer a mano).
Future<void> escribirFicheroProyecto(
    String raiz, String ruta, String contenido) async {
  final f = File(_resolver(raiz, ruta));
  if (await f.exists()) {
    await f.copy('${f.path}.vierordt.bak');
  } else {
    await f.parent.create(recursive: true);
  }
  await f.writeAsString(contenido, flush: true);
}

/// Crea `Documentos/Intelligence/<nombre>` para un proyecto nuevo, sin pisar
/// ninguno que exista. `null` si aquí no se puede.
Future<String?> carpetaNueva(String nombre) async {
  if (!ficherosProyectoDisponibles) return null;
  try {
    final base = p.join((await getApplicationDocumentsDirectory()).path, 'Intelligence');
    final limpio = nombre.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), ' ').trim()
        .replaceAll(RegExp(r'^\.+|[. ]+$'), '');
    final n = limpio.isEmpty ? 'proyecto' : limpio;
    for (var i = 1; i < 1000; i++) {
      final d = Directory(p.join(base, i == 1 ? n : '$n $i'));
      if (await d.exists()) continue;
      await d.create(recursive: true);
      return d.path;
    }
  } catch (_) {
    // Sin carpeta de documentos se trabaja en memoria, como en el móvil.
  }
  return null;
}
