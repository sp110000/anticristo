// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Lo que pasó, en un archivo de este equipo que solo crece. Cada línea lleva la huella de la
/// anterior: si alguien cambia o quita una, se nota. No sale de aquí.
class CajaNegra {
  CajaNegra(String ruta) : _f = File(ruta) {
    if (_f.existsSync() && _f.lengthSync() > 0) {
      throw FileSystemException('Ya hay una caja negra con ese nombre', ruta);
    }
    _f.parent.createSync(recursive: true);
    _s = _f.openSync(mode: FileMode.writeOnlyAppend);
  }

  final File _f;
  late final RandomAccessFile _s;
  String _antes = '';
  bool _cerrada = false;

  String get ruta => _f.path;

  void anota(String que, [Map<String, Object?> datos = const {}]) {
    if (_cerrada) return;
    final l = jsonEncode({
      'hora': DateTime.now().toUtc().toIso8601String(),
      'que': que,
      ...datos.map((k, v) => MapEntry(k, v is double && !v.isFinite ? '$v' : v)),
    });
    _antes = _huella(_antes, l);
    _s.writeStringSync('$_antes $l\n');
    _s.flushSync(); // si se corta la luz, lo último es lo que más importa
  }

  void cierra() {
    if (_cerrada) return;
    _cerrada = true;
    _s.closeSync();
  }

  static String _huella(String antes, String l) =>
      sha256.convert(utf8.encode('$antes\n$l')).toString().substring(0, 32);

  /// null si está entera; si no, la primera línea que no cuadra. Una última línea a medias (se
  /// cortó la corriente) no cuenta como manipulada, y se dice con [aMedias].
  static ({int? mala, bool aMedias, int lineas}) comprueba(String texto) {
    final lineas = texto.split('\n');
    final aMedias = lineas.last.isNotEmpty;
    lineas.removeLast();
    var antes = '';
    for (final (i, l) in lineas.indexed) {
      final corte = l.indexOf(' ');
      if (corte != 32 || _huella(antes, l.substring(33)) != l.substring(0, 32)) {
        return (mala: i + 1, aMedias: aMedias, lineas: lineas.length);
      }
      antes = l.substring(0, 32);
    }
    return (mala: null, aMedias: aMedias, lineas: lineas.length);
  }
}
