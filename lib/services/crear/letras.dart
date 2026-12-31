// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/letras.dart
//
// Los tipos de letra de lo que se crea. Van con la app y se cargan al abrir un
// editor. En el archivo se escribe el nombre que tienen casi todos los equipos; las
// nuestras miden lo mismo, así que las líneas se cortan igual.

import 'package:flutter/services.dart';

import 'estilo.dart';

class Familia {
  /// Como va en el archivo, como se enseña y como se llaman sus ficheros.
  final String archivo, nombre, fichero;
  final RegExp parecidas;
  Familia(this.archivo, this.nombre, this.fichero, String parecidas)
      : parecidas = RegExp(parecidas, caseSensitive: false);
}

final familias = [
  Familia('Calibri', 'Carlito', 'Carlito', 'calibri|carlito|aptos|segoe'),
  Familia('Arial', 'Liberation Sans', 'LiberationSans',
      'arial|helvetica|liberation sans|verdana|tahoma|sans'),
  Familia('Times New Roman', 'Liberation Serif', 'LiberationSerif',
      'times|serif|cambria|georgia|garamond|book|roman|minion|palatino'),
  Familia('Courier New', 'JetBrains Mono', '', 'courier|mono|consol|code'),
];

Familia familiaDe(String? nombre) => nombre == null
    ? familias.first
    : familias.where((f) => f.archivo == nombre).firstOrNull ??
        familias.where((f) => f.parecidas.hasMatch(nombre)).firstOrNull ??
        familias.first;

abstract final class Letras {
  static Future<void>? _carga;
  static final _bytes = <String, Uint8List>{};
  static const _caras = ['Regular', 'Bold', 'Italic', 'BoldItalic'];

  static String _ruta(Familia f, String cara) => f.fichero.isEmpty
      ? 'assets/fonts/JetBrainsMono_400Regular.ttf'
      : 'assets/letras/${f.fichero}-$cara.ttf';

  /// Las carga una vez. Sin ellas el editor funciona con la letra del sistema.
  static Future<void> asegura() => _carga ??= () async {
        for (final f in familias.where((f) => f.fichero.isNotEmpty)) {
          final l = FontLoader(f.fichero);
          for (final c in _caras) {
            l.addFont(rootBundle.load(_ruta(f, c)));
          }
          await l.load();
        }
      }();

  /// El nombre con el que la conoce Flutter.
  static String enPantalla(String? familia) {
    final f = familiaDe(familia);
    return f.fichero.isEmpty ? 'JetBrainsMono' : f.fichero;
  }

  static String claveDe(Letra l) {
    final f = familiaDe(l.familia);
    return _ruta(
        f, _caras[(l.esNegrita ? 1 : 0) + (l.cursiva ? 2 : 0)]);
  }

  /// Para meterlas en un PDF, que no puede esperar mientras dibuja.
  static Future<void> preparaBytes() async {
    for (final f in familias) {
      for (final c in _caras) {
        final r = _ruta(f, c);
        if (_bytes.containsKey(r)) continue;
        final b = await rootBundle.load(r);
        _bytes[r] = b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes);
      }
    }
  }

  static Uint8List bytes(Letra l) => _bytes[claveDe(l)]!;
}
