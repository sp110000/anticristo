// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/auditor.dart
//
// Auditoría estática (SAST) sobre el código que da el usuario. Recorre cada
// archivo línea a línea aplicando las reglas deterministas y el detector de
// secretos. NO hace red: trabaja sobre el contenido que recibe.
//
// Importante y honesto: una coincidencia estática se marca «sinProbar», no
// «confirmada». Demostrarla (generar un PoC y dispararla) es trabajo de la verja
// de verificación, que se apoya en el motor de Anticristo Code. Así evitamos el
// ruido de falsos positivos que ahoga a los analizadores al uso.

import 'package:path/path.dart' as p;

import 'hallazgo.dart';
import 'reglas.dart';
import 'regla_seguridad.dart';
import 'secretos.dart';

class Auditor {
  final List<ReglaSeguridad> reglas;
  Auditor({List<ReglaSeguridad>? reglas}) : reglas = reglas ?? Reglas.todas;

  /// Archivos que no tiene sentido auditar como fuente.
  static final _ignorar = RegExp(
      r'(^|/)(\.git|node_modules|build|dist|\.dart_tool|vendor|third_party)/|'
      r'\.(min\.js|lock|map|png|jpe?g|gif|webp|pdf|zip|so|dll|dylib)$');

  bool auditable(String ruta) => !_ignorar.hasMatch(ruta);

  /// Audita un solo archivo ya leído en memoria.
  List<Hallazgo> auditarArchivo(String ruta, String contenido) {
    if (!auditable(ruta)) return const [];
    final ext = p.extension(ruta).replaceFirst('.', '').toLowerCase();
    final aplicables = reglas.where((r) => r.aplicaA(ext)).toList();
    final out = <Hallazgo>[];
    final lineas = contenido.split('\n');
    for (var i = 0; i < lineas.length; i++) {
      final linea = lineas[i];
      if (linea.length > 1000) continue; // línea minificada, no es fuente legible
      for (final r in aplicables) {
        final frag = r.casa(linea);
        if (frag == null) continue;
        out.add(Hallazgo(
          regla: r.id,
          cwe: r.cwe,
          severidad: r.severidad,
          estado: EstadoHallazgo.sinProbar,
          archivo: ruta,
          linea: i + 1,
          fragmento: frag.trim(),
          descripcion: r.descripcion,
          arreglo: r.arreglo,
        ));
      }
      out.addAll(Secretos.enLinea(ruta, i + 1, linea));
    }
    return out;
  }

  /// Audita un conjunto de archivos (ruta → contenido). Ordena por gravedad y
  /// deja los confirmados primero.
  List<Hallazgo> auditar(Map<String, String> archivos) {
    final out = <Hallazgo>[];
    archivos.forEach((ruta, cont) => out.addAll(auditarArchivo(ruta, cont)));
    out.sort((a, b) {
      final e = a.estado.index.compareTo(b.estado.index);
      if (e != 0) return e;
      return b.severidad.index.compareTo(a.severidad.index);
    });
    return out;
  }

  /// Resumen por estado, para la UI y las cifras del banco.
  static Map<EstadoHallazgo, int> resumen(List<Hallazgo> h) {
    final m = {for (final e in EstadoHallazgo.values) e: 0};
    for (final x in h) {
      m[x.estado] = m[x.estado]! + 1;
    }
    return m;
  }
}
