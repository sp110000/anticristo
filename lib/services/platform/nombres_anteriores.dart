// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/platform/nombres_anteriores.dart
//
// Hasta la 1.26.0 las carpetas de datos llevaban los nombres anteriores de la app.
// Aquí se les cambia el nombre la primera vez que hacen falta, sin copiar ni
// borrar nada. Sin Flutter: también lo usa la terminal.

import 'dart:io';

import 'package:path/path.dart' as p;

/// En Linux la carpeta de datos lleva el identificador de la app. Hay que
/// moverla antes de que ningún complemento la abra. Lo que hubiera en la nueva manda.
void traerDatosAnteriores([Map<String, String>? entorno]) {
  if (!Platform.isLinux) return;
  final env = entorno ?? Platform.environment;
  final casa = env['HOME'];
  final xdg = env['XDG_DATA_HOME'];
  final base = xdg != null && xdg.isNotEmpty ? xdg : casa == null ? null : p.join(casa, '.local', 'share');
  if (base == null) return;
  final vieja = Directory(p.join(base, 'com.vierordt.app'));
  final nueva = Directory(p.join(base, 'net.historiasclinicas.lili'));
  if (!vieja.existsSync() || nueva.existsSync()) return;
  try {
    vieja.renameSync(nueva.path);
  } on FileSystemException {
    // Sin permiso para moverla: se empieza de cero y la anterior queda intacta.
  }
}

/// La carpeta [nombre] de [base]. Si solo existe la de versiones anteriores,
/// [antes], se le cambia el nombre: lleva modelos de varios GB y no se copia.
/// Si el sistema no deja (otra ventana la tiene abierta), se usa donde está.
Future<Directory> carpetaPropia(Directory base, String nombre, String antes) async {
  final nueva = Directory(p.join(base.path, nombre));
  if (await nueva.exists()) return nueva;
  final vieja = Directory(p.join(base.path, antes));
  if (await vieja.exists()) {
    try {
      return await vieja.rename(nueva.path);
    } on FileSystemException {
      // Puede haberla movido otra llamada a la vez.
      if (await nueva.exists()) return nueva;
      if (await vieja.exists()) return vieja;
    }
  }
  return nueva.create(recursive: true);
}

/// Lo mismo con la base de datos. Sus ficheros auxiliares van antes: si se corta
/// a la mitad, la siguiente vez se termina y no se pierde lo último escrito.
Future<File> baseDeDatos(Directory base, String nombre, String antes) async {
  final nueva = File(p.join(base.path, nombre));
  if (await nueva.exists()) return nueva;
  final vieja = File(p.join(base.path, antes));
  if (!await vieja.exists()) return nueva;
  final hechos = <(String, String)>[];
  try {
    for (final sufijo in const ['-journal', '-shm', '-wal', '']) {
      final f = File('${vieja.path}$sufijo');
      if (!await f.exists()) continue;
      await f.rename('${nueva.path}$sufijo');
      hechos.add((f.path, '${nueva.path}$sufijo'));
    }
    return nueva;
  } on FileSystemException {
    for (final (de, a) in hechos) {
      await File(a).rename(de);
    }
    return vieja;
  }
}
