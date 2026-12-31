// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/almacen_sesion_io.dart
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../platform/nombres_anteriores.dart';

class AlmacenSesion {
  const AlmacenSesion();

  Future<File> _archivo(String clave) async {
    final base = await getApplicationSupportDirectory();
    final dir = await carpetaPropia(base, 'lili_code', 'anticristo_code');
    return File(p.join(dir.path, '$clave.json'));
  }

  Future<String?> leer(String clave) async {
    try {
      final f = await _archivo(clave);
      return await f.exists() ? await f.readAsString() : null;
    } catch (_) {
      return null;
    }
  }

  /// Escritura atómica: un corte a mitad no puede dejar la sesión ilegible.
  Future<bool> escribir(String clave, String? texto) async {
    try {
      final f = await _archivo(clave);
      if (texto == null) {
        if (await f.exists()) await f.delete();
        return true;
      }
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(texto, flush: true);
      await tmp.rename(f.path);
      return true;
    } catch (_) {
      return false;
    }
  }
}
