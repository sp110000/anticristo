// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/cve.dart
//
// Paquete de CVE offline: lista de vulnerabilidades conocidas por dependencia.
// Se descarga bajo demanda (como los modelos), lleva fecha y se avisa de su
// antigüedad; nunca se finge que los datos estén frescos. No hay red en vivo.

import 'dart:convert';

import 'hallazgo.dart';

/// Una vulnerabilidad conocida de un paquete, en un rango de versiones.
class Vulnerabilidad {
  final String id; // p. ej. CVE-2021-23337 o GHSA-xxxx
  final String paquete;
  final String ecosistema; // npm | pip | pub
  final String introducida; // primera versión afectada (incluida)
  final String? corregida; // primera versión segura (excluida); null = sin arreglo
  final Severidad severidad;
  final String? cwe;
  final String descripcion;

  const Vulnerabilidad({
    required this.id,
    required this.paquete,
    required this.ecosistema,
    required this.introducida,
    required this.severidad,
    required this.descripcion,
    this.corregida,
    this.cwe,
  });

  /// ¿Afecta la versión [v]? Rango [introducida, corregida).
  bool afecta(String v) {
    if (Version.comparar(v, introducida) < 0) return false;
    if (corregida != null && Version.comparar(v, corregida!) >= 0) return false;
    return true;
  }

  factory Vulnerabilidad.deJson(Map<String, dynamic> j) => Vulnerabilidad(
        id: j['id'] as String,
        paquete: j['paquete'] as String,
        ecosistema: j['ecosistema'] as String,
        introducida: j['introducida'] as String? ?? '0.0.0',
        corregida: j['corregida'] as String?,
        severidad: Severidad.values.firstWhere(
            (s) => s.name == (j['severidad'] as String? ?? 'media'),
            orElse: () => Severidad.media),
        cwe: j['cwe'] as String?,
        descripcion: j['descripcion'] as String? ?? '',
      );
}

/// El paquete completo de CVE, con fecha de corte.
class CvePack {
  final String version;
  final DateTime fecha;
  final List<Vulnerabilidad> entradas;

  const CvePack(
      {required this.version, required this.fecha, required this.entradas});

  /// Días desde la fecha de corte hasta [ahora]. Para avisar de la antigüedad.
  int antiguedadDias(DateTime ahora) => ahora.difference(fecha).inDays;

  Iterable<Vulnerabilidad> paraPaquete(String eco, String nombre) => entradas
      .where((e) => e.ecosistema == eco && e.paquete == nombre.toLowerCase());

  factory CvePack.deJson(String texto) {
    final j = jsonDecode(texto) as Map<String, dynamic>;
    return CvePack(
      version: j['version'] as String? ?? '0',
      fecha: DateTime.parse(j['fecha'] as String),
      entradas: [
        for (final e in (j['entradas'] as List? ?? []))
          Vulnerabilidad.deJson(e as Map<String, dynamic>)
      ],
    );
  }
}

/// Comparación de versiones estilo semver (mayor.menor.parche). Ignora las
/// etiquetas de prelanzamiento; suficiente para rangos de CVE.
class Version {
  static List<int> _partes(String v) {
    final limpio = v.split(RegExp(r'[-+]')).first;
    return [
      for (final p in limpio.split('.'))
        int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0
    ];
  }

  /// <0 si a<b, 0 si iguales, >0 si a>b.
  static int comparar(String a, String b) {
    final pa = _partes(a), pb = _partes(b);
    for (var i = 0; i < pa.length || i < pb.length; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    return 0;
  }
}
