// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/cve.dart
//
// Vulnerabilidades conocidas de paquetes de npm, PyPI y Pub. El paquete va
// dentro de la app (assets/seguridad/, lo genera tool/paquete_cve.py), así que no
// hace falta red. Lleva fecha, y se enseña: lo publicado después no está.

import 'dart:convert';

import 'package:archive/archive.dart';

import 'hallazgo.dart';

/// Un fallo conocido de un paquete y las versiones a las que afecta.
class Vulnerabilidad {
  final String id; // CVE-2021-23337 o, si no tiene, GHSA-…
  final Severidad severidad;
  final String? cwe;

  /// En el idioma de la base de datos (inglés).
  final String resumen;

  /// `[desde, corregida (excluida), última afectada (incluida)]`.
  final List<(String, String?, String?)> rangos;

  const Vulnerabilidad(this.id, this.severidad, this.cwe, this.resumen, this.rangos);

  /// El rango que contiene [v], o `null` si no le afecta.
  (String, String?, String?)? rango(String v) {
    for (final r in rangos) {
      if (Version.comparar(v, r.$1) < 0) continue;
      if (r.$2 != null && Version.comparar(v, r.$2!) >= 0) continue;
      if (r.$3 != null && Version.comparar(v, r.$3!) > 0) continue;
      return r;
    }
    return null;
  }

  bool afecta(String v) => rango(v) != null;
}

class CvePack {
  final DateTime fecha;
  final Map<String, dynamic> _ecos;
  CvePack._(this.fecha, this._ecos);

  static const recurso = 'assets/seguridad/vulnerabilidades.json.gz';

  factory CvePack.deBytes(List<int> gz) =>
      CvePack.deJson(utf8.decode(const GZipDecoder().decodeBytes(gz)));

  factory CvePack.deJson(String texto) {
    final j = jsonDecode(texto) as Map<String, dynamic>;
    return CvePack._(DateTime.parse(j['fecha'] as String),
        j['ecosistemas'] as Map<String, dynamic>);
  }

  int antiguedadDias(DateTime ahora) => ahora.difference(fecha).inDays;

  /// Nombre como lo escribe el registro: PyPI no distingue `_`, `-` y `.`.
  static String normal(String eco, String n) => eco == 'pip'
      ? n.toLowerCase().replaceAll(RegExp(r'[-_.]+'), '-')
      : n.toLowerCase();

  List<Vulnerabilidad> paraPaquete(String eco, String nombre) => [
        for (final v in ((_ecos[eco] as Map?)?[normal(eco, nombre)] as List? ?? const []))
          Vulnerabilidad(
              v[0] as String,
              Severidad.values[v[1] as int],
              v[2] == '' ? null : v[2] as String,
              v[3] as String,
              [for (final r in v[4] as List) ('${r[0]}', r[1] as String?, r[2] as String?)])
      ];
}

/// Comparación de versiones de semver y de Python (`1.0rc1`, `2.0.post1`).
class Version {
  static final _forma = RegExp(r'^[v=]?(?:\d+!)?(\d+(?:\.\d+)*)(.*)$');

  static (List<int>, String) _leer(String v) {
    final m = _forma.firstMatch(v.trim().split('+').first);
    if (m == null) return (const [0], '');
    return ([for (final p in m[1]!.split('.')) int.tryParse(p) ?? 0], m[2]!.toLowerCase());
  }

  /// <0 si a<b, 0 si iguales, >0 si a>b.
  static int comparar(String a, String b) {
    final (na, ca) = _leer(a);
    final (nb, cb) = _leer(b);
    for (var i = 0; i < na.length || i < nb.length; i++) {
      final x = i < na.length ? na[i] : 0, y = i < nb.length ? nb[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    // `-beta` y `rc1` van antes que la versión final; `.post1`, después.
    int orden(String c) => c.isEmpty ? 1 : c.contains('post') ? 2 : 0;
    if (orden(ca) != orden(cb)) return orden(ca).compareTo(orden(cb));
    final pa = RegExp(r'\d+|[a-z]+').allMatches(ca).map((m) => m[0]!).toList();
    final pb = RegExp(r'\d+|[a-z]+').allMatches(cb).map((m) => m[0]!).toList();
    for (var i = 0; i < pa.length && i < pb.length; i++) {
      final x = int.tryParse(pa[i]), y = int.tryParse(pb[i]);
      final c = x != null && y != null ? x.compareTo(y) : pa[i].compareTo(pb[i]);
      if (c != 0) return c;
    }
    return pa.length.compareTo(pb.length);
  }
}
