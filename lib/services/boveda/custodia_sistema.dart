// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/boveda/custodia_sistema.dart
//
// La clave de las conversaciones, guardada por el sistema:
//
// - Android: el almacén de claves del teléfono la cifra (lo pasa la app en `sello`).
// - Windows: la cifra DPAPI con la sesión del usuario.
// - Linux, macOS e iOS: está en el llavero.
//
// Un registro junto a los datos dice dónde está. Así, un llavero que no la tiene se
// distingue de una instalación nueva, y no se crea otra que deje ilegible lo escrito.
// Sin Flutter: también lo usa la terminal.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'boveda.dart';
import 'llavero_apple.dart';
import 'llavero_linux.dart';
import 'sello_windows.dart';

/// Cifra (`true`) o descifra una clave con algo que no sale del sistema.
typedef Sello = Future<Uint8List> Function(bool cerrar, Uint8List datos);

/// Un sitio del sistema donde se deja la clave entera.
abstract interface class Llavero {
  String? lee();
  void guarda(String valor);
}

class CustodiaSistema {
  final Directory carpeta;

  /// Nombre de la clave en el llavero. La app y la terminal tienen cada una la suya.
  final String nombre;
  final Sello? sello;
  final Llavero? llavero;

  CustodiaSistema(this.carpeta, this.nombre, {Sello? sello, Llavero? llavero})
      : sello = sello ?? (llavero == null && Platform.isWindows ? selloWindows : null),
        llavero = llavero ??
            (sello != null
                ? null
                : Platform.isLinux
                    ? LlaveroLinux(nombre)
                    : Platform.isMacOS || Platform.isIOS
                        ? LlaveroApple(nombre)
                        : null);

  File get _registro => File(p.join(carpeta.path, 'clave.json'));

  /// El cerrojo del archivo separa procesos; esto, dentro de uno.
  static Future<void> _turno = Future.value();

  Future<(Uint8List, Guarda)> clave({bool nueva = false}) {
    final r = _turno.then((_) => _clave(nueva));
    _turno = r.then((_) {}, onError: (_) {});
    return r;
  }

  Future<(Uint8List, Guarda)> _clave(bool nueva) async {
    await carpeta.create(recursive: true);
    // Dos ventanas que empiezan a la vez tienen que acabar con la misma.
    final cerrojo = await File(p.join(carpeta.path, 'clave.lock')).open(mode: FileMode.append);
    try {
      await cerrojo.lock(FileLock.blockingExclusive);
      return !nueva && await _registro.exists() ? await _deSiempre() : await _crea(nueva);
    } finally {
      await cerrojo.close();
    }
  }

  Future<(Uint8List, Guarda)> _deSiempre() async {
    final String donde;
    final String? guardada;
    try {
      final j = jsonDecode(await _registro.readAsString()) as Map;
      donde = j['donde'] as String;
      guardada = j['clave'] as String?;
    } catch (_) {
      throw const ClaveInaccesible('El archivo de la clave está dañado.');
    }
    try {
      switch (donde) {
        case 'archivo':
          return (base64.decode(guardada!), Guarda.archivo);
        case 'sello':
          return (await sello!(false, base64.decode(guardada!)), Guarda.sistema);
        case 'llavero':
          final k = await _enLlavero(null);
          if (k != null) return (base64.decode(k), Guarda.sistema);
      }
    } catch (_) {
      throw const ClaveInaccesible('El sistema no ha dado la clave.');
    }
    throw const ClaveInaccesible('El llavero del sistema no tiene la clave.');
  }

  Future<(Uint8List, Guarda)> _crea(bool nueva) async {
    final k = claveNueva();
    try {
      if (sello case final s?) {
        final cerrada = await s(true, k);
        // Una clave que luego no se abre sería perder lo que se escriba con ella.
        if (base64.encode(await s(false, cerrada)) == base64.encode(k)) {
          await _anota({'donde': 'sello', 'clave': base64.encode(cerrada)});
          return (k, Guarda.sistema);
        }
      } else if (llavero != null) {
        // Puede estar de antes: en iOS sobrevive a desinstalar.
        final antes = nueva ? null : await _enLlavero(null);
        final v = antes ?? base64.encode(k);
        if (antes == null) await _enLlavero(v);
        if (await _enLlavero(null) == v) {
          await _anota({'donde': 'llavero'});
          return (base64.decode(v), Guarda.sistema);
        }
      }
    } on FileSystemException {
      rethrow;
    } catch (_) {
      // El sistema no tiene dónde guardarla: un Linux sin llavero, por ejemplo.
    }
    await _anota({'donde': 'archivo', 'clave': base64.encode(k)});
    return (k, Guarda.archivo);
  }

  /// Aparte y con tope: el llavero puede pedir la contraseña y quedarse esperando.
  Future<String?> _enLlavero(String? valor) {
    final l = llavero!;
    return Isolate.run(() {
      if (valor == null) return l.lee();
      l.guarda(valor);
      return null;
    }).timeout(const Duration(seconds: 90));
  }

  Future<void> _anota(Map<String, String> datos) async {
    final tmp = File('${_registro.path}.tmp');
    if (await tmp.exists()) await tmp.delete();
    await tmp.create();
    if (Platform.isLinux || Platform.isMacOS) {
      final r = await Process.run('chmod', ['600', tmp.path]);
      if (r.exitCode != 0) throw FileSystemException('Sin permisos', tmp.path);
    }
    await tmp.writeAsString(jsonEncode(datos), flush: true);
    await tmp.rename(_registro.path);
  }
}
