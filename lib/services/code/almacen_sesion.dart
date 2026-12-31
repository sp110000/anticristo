// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/almacen_sesion.dart
//
// Sesión de Code en el propio dispositivo: archivo en la carpeta de la app en
// nativo, IndexedDB en el navegador (localStorage no admite proyectos enteros).
//
// Va cifrada (services/boveda): lleva lo hablado y el código del proyecto.
import '../boveda/boveda.dart';
import 'almacen_sesion_io.dart'
    if (dart.library.js_interop) 'almacen_sesion_web.dart';

class AlmacenSesion {
  const AlmacenSesion();
  static const _sitio = SitioSesion();

  /// De uno en uno: cifrar lo antiguo no puede pisar algo recién guardado.
  static Future<void> _turno = Future.value();
  static Future<T> _enOrden<T>(Future<T> Function() haz) {
    final r = _turno.then((_) => haz());
    _turno = r.then((_) {}, onError: (_) {});
    return r;
  }

  Future<String?> leer(String clave) => _enOrden(() async {
        try {
          final t = await _sitio.leer(clave);
          await Boveda.instance.abre();
          return t == null ? null : Boveda.instance.abreTexto(t);
        } catch (_) {
          return null;
        }
      });

  /// `null` lo borra. `false` si no se ha podido guardar.
  Future<bool> escribir(String clave, String? texto) => _enOrden(() async {
        try {
          final b = Boveda.instance;
          await b.abre();
          if (texto != null && b.bloqueada && b.protege(await _sitio.leer(clave))) return false;
          await _sitio.escribir(clave, texto == null ? null : b.cierra(texto));
          return true;
        } catch (_) {
          return false;
        }
      });

  /// Cifra las sesiones que se guardaron en claro.
  static Future<void> cifraLoQueHaya() async {
    final b = Boveda.instance;
    await b.abre();
    if (!b.cifra) return;
    try {
      for (final k in await _sitio.claves()) {
        await _enOrden(() async {
          final t = await _sitio.leer(k);
          if (t != null && !Boveda.cifrado(t)) await _sitio.escribir(k, b.cierra(t));
        });
      }
    } catch (_) {
      // Se leen igual; se vuelve a intentar la próxima vez.
    }
  }
}
