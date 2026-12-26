// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/dependencias.dart
//
// Revisión de dependencias (SCA): lee los manifiestos del proyecto, coteja cada
// paquete contra el paquete de CVE offline y, además, mira si el paquete
// vulnerable se usa de verdad en el código (alcance). Lo segundo es el diferencial
// de pago de Snyk; hacerlo offline es la ventaja de Anticristo.

import 'dart:convert';

import 'cve.dart';
import 'hallazgo.dart';

/// Una dependencia declarada. [exacta] es false cuando venía de un rango
/// (p. ej. "^1.2.3"): no sabemos la versión instalada de verdad.
class Dependencia {
  final String nombre;
  final String version;
  final bool exacta;
  const Dependencia(this.nombre, this.version, {this.exacta = true});
}

class RevisorDependencias {
  final CvePack cve;
  RevisorDependencias(this.cve);

  /// Lee las dependencias de un manifiesto conocido. Devuelve el ecosistema y
  /// la lista; ecosistema vacío si no lo reconoce.
  static (String, List<Dependencia>) leer(String ruta, String contenido) {
    final f = ruta.split('/').last;
    if (f == 'package.json') return ('npm', _npm(contenido));
    if (f == 'requirements.txt') return ('pip', _pip(contenido));
    if (f == 'pubspec.lock') return ('pub', _pubLock(contenido));
    return ('', const []);
  }

  static List<Dependencia> _npm(String s) {
    final out = <Dependencia>[];
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      for (final clave in ['dependencies', 'devDependencies']) {
        final m = j[clave];
        if (m is Map) {
          m.forEach((k, v) {
            final cruda = v.toString();
            final limpia = cruda.replaceAll(RegExp(r'^[\^~>=<\s]+'), '');
            out.add(Dependencia(k.toString(), limpia,
                exacta: RegExp(r'^\d').hasMatch(cruda)));
          });
        }
      }
    } catch (_) {/* manifiesto ilegible: sin dependencias */}
    return out;
  }

  static List<Dependencia> _pip(String s) {
    final out = <Dependencia>[];
    for (final linea in s.split('\n')) {
      final l = linea.trim();
      if (l.isEmpty || l.startsWith('#')) continue;
      final m = RegExp(r'^([A-Za-z0-9_.\-]+)\s*==\s*([0-9][\w.\-]*)').firstMatch(l);
      if (m != null) {
        out.add(Dependencia(m.group(1)!, m.group(2)!));
      }
    }
    return out;
  }

  static List<Dependencia> _pubLock(String s) {
    final out = <Dependencia>[];
    final lineas = s.split('\n');
    String? nombre;
    for (final l in lineas) {
      final mn = RegExp(r'^  (\S+):\s*$').firstMatch(l);
      if (mn != null) {
        nombre = mn.group(1);
        continue;
      }
      final mv = RegExp(r'''^\s+version:\s*["']?([0-9][\w.\-]*)''').firstMatch(l);
      if (mv != null && nombre != null) {
        out.add(Dependencia(nombre, mv.group(1)!));
        nombre = null;
      }
    }
    return out;
  }

  /// Revisa un conjunto de archivos. [codigoFuente] es el texto de las fuentes
  /// para medir alcance (¿se importa el paquete?).
  List<Hallazgo> revisar(Map<String, String> archivos,
      {String codigoFuente = ''}) {
    final out = <Hallazgo>[];
    archivos.forEach((ruta, cont) {
      final (eco, deps) = leer(ruta, cont);
      if (eco.isEmpty) return;
      for (final d in deps) {
        for (final v in cve.paraPaquete(eco, d.nombre)) {
          if (!v.afecta(d.version)) continue;
          final usado = _seUsa(eco, d.nombre, codigoFuente);
          // Honestidad: versión de un rango o paquete que no parece usarse → duda.
          final estado = (d.exacta && usado)
              ? EstadoHallazgo.confirmada
              : EstadoHallazgo.duda;
          out.add(Hallazgo(
            regla: v.id,
            cwe: v.cwe,
            severidad: usado ? v.severidad : _baja(v.severidad),
            estado: estado,
            archivo: ruta,
            linea: 1,
            fragmento: '${d.nombre} ${d.version}',
            descripcion: '${v.descripcion} '
                '${usado ? "" : "(no se ve que el proyecto lo use: alcance dudoso) "}'
                '[${v.id}]',
            arreglo: v.corregida != null
                ? 'Sube ${d.nombre} a ${v.corregida} o superior y corre tus '
                    'pruebas para comprobar que el salto no rompe nada.'
                : 'No hay versión corregida; evalúa quitar o sustituir ${d.nombre}.',
          ));
        }
      }
    });
    return out;
  }

  static bool _seUsa(String eco, String paquete, String fuente) {
    if (fuente.isEmpty) return true; // sin fuentes, no podemos descartar
    final base = paquete.split('/').last;
    if (eco == 'npm') {
      return fuente.contains("'$paquete'") ||
          fuente.contains('"$paquete"') ||
          fuente.contains("'$base'");
    }
    if (eco == 'pip') {
      return RegExp('(import|from)\\s+${RegExp.escape(base.replaceAll('-', '_'))}')
          .hasMatch(fuente);
    }
    return RegExp("package:${RegExp.escape(base)}/").hasMatch(fuente) ||
        fuente.contains(base);
  }

  static Severidad _baja(Severidad s) =>
      s.index == 0 ? s : Severidad.values[s.index - 1];
}
