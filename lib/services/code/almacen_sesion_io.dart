// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/almacen_sesion_io.dart
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../platform/nombres_anteriores.dart';

class SitioSesion {
  const SitioSesion();

  Future<Directory> _carpeta() async {
    final base = await getApplicationSupportDirectory();
    return carpetaPropia(base, 'lili_code', 'anticristo_code');
  }

  Future<File> _archivo(String clave) async =>
      File(p.join((await _carpeta()).path, '$clave.json'));

  Future<List<String>> claves() async => [
        await for (final f in (await _carpeta()).list())
          if (f is File && f.path.endsWith('.json')) p.basenameWithoutExtension(f.path)
      ];

  Future<String?> leer(String clave) async {
    final f = await _archivo(clave);
    return await f.exists() ? await f.readAsString() : null;
  }

  /// Escritura atómica: un corte a mitad no puede dejar la sesión ilegible.
  Future<void> escribir(String clave, String? texto) async {
    final f = await _archivo(clave);
    if (texto == null) {
      if (await f.exists()) await f.delete();
      return;
    }
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(texto, flush: true);
    await tmp.rename(f.path);
  }
}
