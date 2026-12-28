// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/zip_proyecto.dart
//
// Abrir y exportar proyectos en ZIP sin tocar el disco. Es la vía que funciona
// igual en teléfono, tableta, navegador y escritorio.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'filtro_fuentes.dart';

/// Ficheros aceptados y, aparte, lo que se dejó fuera y por qué.
/// Los recursos son imágenes, fuentes y sonidos: el modelo no los ve, pero la
/// vista previa los necesita y no deben perderse al exportar.
typedef ProyectoLeido = ({
  Map<String, String> archivos,
  Map<String, Uint8List> recursos,
  Map<String, String> revisables,
  List<String> avisos
});

class ZipProyecto {
  static const maxComprimido = 64 * 1024 * 1024;

  static ProyectoLeido leer(Uint8List bytes) {
    if (bytes.length > maxComprimido) {
      throw const FormatException('El ZIP supera los 64 MB.');
    }
    final Archive zip;
    try {
      zip = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const FormatException('El archivo no es un ZIP válido.');
    }
    final entradas = {
      for (final f in zip.files)
        if (f.isFile && !f.isSymbolicLink) f.name.replaceAll('\\', '/'): f
    };
    // Los ZIP de GitHub y los del explorador meten todo en una carpeta raíz.
    final raices = {for (final n in entradas.keys) n.split('/').first};
    final comun = raices.length == 1 && entradas.keys.every((n) => n.contains('/'))
        ? '${raices.single}/'
        : '';
    return reunir({
      for (final e in entradas.entries)
        e.key.substring(comun.length): (
          tamano: e.value.size,
          leer: () => e.value.readBytes() ?? Uint8List(0),
        ),
    });
  }

  /// Aplica el filtro y los límites a un conjunto de ficheros cualquiera.
  static ProyectoLeido reunir(
      Map<String, ({int tamano, Uint8List Function() leer})> entradas) {
    final filtro = FiltroFuentes();
    final avisos = <String>[];
    final orden = entradas.keys.toList()..sort();
    for (final n in orden) {
      if (n != '.gitignore' && !n.endsWith('/.gitignore')) continue;
      if (entradas[n]!.tamano > maxBytesArchivo) continue;
      filtro.ignorar(
          n == '.gitignore' ? '' : n.substring(0, n.length - 11),
          utf8.decode(entradas[n]!.leer(), allowMalformed: true));
    }
    final archivos = <String, String>{};
    final recursos = <String, Uint8List>{};
    var total = 0, secretos = 0, grandes = 0, binarios = 0, bytesRecursos = 0;
    final revisables = <String, String>{};
    for (final n in orden) {
      if (FiltroFuentes.paraRevisar(n) && entradas[n]!.tamano <= maxBytesBloqueo &&
          (!filtro.fichero(n) || entradas[n]!.tamano > maxBytesArchivo)) {
        final datos = entradas[n]!.leer();
        final texto = datos.length > maxBytesBloqueo ? null : decodificar(datos);
        if (texto != null) revisables[n] = texto;
        continue;
      }
      if (FiltroFuentes.esSecreto(n)) {
        secretos++;
        continue;
      }
      if (!filtro.fichero(n)) {
        if (FiltroFuentes.esRecurso(n) &&
            filtro.auxiliar(n) &&
            FiltroFuentes.rutaValida(n) &&
            entradas[n]!.tamano <= maxBytesRecurso) {
          final datos = entradas[n]!.leer();
          bytesRecursos += datos.length;
          if (datos.length > maxBytesRecurso || bytesRecursos > maxBytesRecursos) {
            grandes++;
          } else {
            recursos[n] = datos;
          }
        }
        continue;
      }
      // El tamaño declarado evita descomprimir una bomba; el real se
      // comprueba después porque la cabecera puede mentir.
      if (entradas[n]!.tamano > maxBytesArchivo) {
        grandes++;
        continue;
      }
      final datos = entradas[n]!.leer();
      if (datos.length > maxBytesArchivo) {
        grandes++;
        continue;
      }
      final texto = decodificar(datos);
      if (texto == null) {
        binarios++;
        continue;
      }
      if (FiltroFuentes.contieneSecreto(texto)) {
        secretos++;
        revisables[n] = FiltroFuentes.sinSecretos(texto);
        continue;
      }
      total += datos.length;
      if (total > maxBytesProyecto || archivos.length >= maxArchivosProyecto) {
        throw const FormatException(
            'El proyecto supera $maxArchivosProyecto archivos o 64 MB de fuentes. '
            'Comprime solo la subcarpeta en la que vas a trabajar.');
      }
      archivos[n] = texto;
    }
    if (archivos.isEmpty) {
      throw const FormatException('No hay fuentes de texto compatibles.');
    }
    if (secretos > 0) {
      avisos.add('$secretos archivo(s) con posibles credenciales no se han abierto.');
    }
    if (grandes > 0) avisos.add('$grandes archivo(s) demasiado grandes omitidos.');
    if (binarios > 0) avisos.add('$binarios archivo(s) que no son UTF-8 omitidos.');
    return (archivos: archivos, recursos: recursos, revisables: revisables, avisos: avisos);
  }

  /// Texto UTF-8 sin bytes nulos, o `null` si no lo es. La marca BOM (habitual
  /// en C#) se conserva como primer carácter para volver a escribirla igual.
  static String? decodificar(List<int> datos) {
    try {
      final bom = datos.length > 2 && datos[0] == 0xEF && datos[1] == 0xBB && datos[2] == 0xBF;
      final t = '${bom ? '\uFEFF' : ''}${const Utf8Decoder().convert(datos)}';
      return t.contains('\x00') || utf8.encode(t).length != datos.length
          ? null
          : t;
    } on FormatException {
      return null;
    }
  }

  static Uint8List escribir(Map<String, String> archivos,
      [Map<String, Uint8List> recursos = const {}]) {
    final zip = Archive();
    for (final n in archivos.keys.toList()..sort()) {
      if (!FiltroFuentes.rutaValida(n)) throw FormatException('Ruta inválida: $n');
      zip.addFile(ArchiveFile.bytes(n, utf8.encode(archivos[n]!)));
    }
    recursos.forEach((n, b) {
      if (!archivos.containsKey(n)) zip.addFile(ArchiveFile.bytes(n, b));
    });
    return ZipEncoder().encodeBytes(zip);
  }
}
