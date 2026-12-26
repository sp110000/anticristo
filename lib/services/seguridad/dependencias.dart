// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/dependencias.dart
//
// Revisión de dependencias: lee los manifiestos y los .lock del proyecto, coteja
// cada paquete con las vulnerabilidades conocidas (cve.dart) y mira si el código
// lo importa. Manda el .lock: es el que dice qué versión está instalada.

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

  static const _manifiestos = {
    'package.json': 'npm', 'package-lock.json': 'npm', 'yarn.lock': 'npm', //
    'poetry.lock': 'pip', 'uv.lock': 'pip', 'pubspec.lock': 'pub',
  };
  static final _requisitos = RegExp(r'^requirements[\w.-]*\.txt$');

  static String ecosistema(String ruta) {
    final f = ruta.split('/').last;
    return _manifiestos[f] ?? (_requisitos.hasMatch(f) ? 'pip' : '');
  }

  /// Lee las dependencias de un manifiesto conocido. Devuelve el ecosistema y
  /// la lista; ecosistema vacío si no lo reconoce.
  static (String, List<Dependencia>) leer(String ruta, String contenido) {
    final eco = ecosistema(ruta);
    return (
      eco,
      switch (ruta.split('/').last) {
        'package.json' => _npm(contenido),
        'package-lock.json' => _npmLock(contenido),
        'yarn.lock' => _yarnLock(contenido),
        'poetry.lock' || 'uv.lock' => _tomlLock(contenido),
        'pubspec.lock' => _pubLock(contenido),
        _ => eco.isEmpty ? const [] : _pip(contenido),
      }
    );
  }

  static List<Dependencia> _npm(String s) {
    final out = <Dependencia>[];
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      for (final clave in ['dependencies', 'devDependencies']) {
        final m = j[clave];
        if (m is Map) {
          m.forEach((k, v) {
            // «^1.2.3 || 2»: cuenta lo mínimo que admite. Una URL no es versión.
            final n = RegExp(r'^[\^~>=v\s]*(\d[\w.\-]*)').firstMatch('$v');
            if (n != null) {
              out.add(Dependencia('$k', n[1]!, exacta: RegExp(r'^\d[\w.\-]*$').hasMatch('$v')));
            }
          });
        }
      }
    } catch (_) {/* manifiesto ilegible: sin dependencias */}
    return out;
  }

  static List<Dependencia> _npmLock(String s) {
    final out = <Dependencia>[];
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      if (j['packages'] case final Map p) {
        p.forEach((k, v) {
          final i = '$k'.lastIndexOf('node_modules/');
          if (i < 0 || v is! Map || v['version'] is! String) return;
          out.add(Dependencia('${v['name'] ?? '$k'.substring(i + 13)}', v['version'] as String));
        });
      } else {
        void bajar(Object? d) {
          if (d is! Map) return;
          d.forEach((k, v) {
            if (v is! Map) return;
            if (v['version'] case final String x) out.add(Dependencia('$k', x));
            bajar(v['dependencies']);
          });
        }

        bajar(j['dependencies']);
      }
    } catch (_) {/* ilegible */}
    return out;
  }

  static List<Dependencia> _yarnLock(String s) => [
        for (final m in RegExp(r'^"?(@?[^@\s"]+)@[^\n]*:\n(?:  [^\n]*\n)*?  version:? "?([^"\n]+)"?',
                multiLine: true)
            .allMatches(s.replaceAll('\r\n', '\n')))
          Dependencia(m[1]!, m[2]!)
      ];

  static List<Dependencia> _tomlLock(String s) => [
        for (final m in RegExp(r'^\[\[package\]\]\s*\nname = "([^"]+)"\s*\nversion = "([^"]+)"',
                multiLine: true)
            .allMatches(s.replaceAll('\r\n', '\n')))
          Dependencia(m[1]!, m[2]!)
      ];

  static List<Dependencia> _pip(String s) => [
        for (final m in RegExp(r'^\s*([A-Za-z0-9][\w.\-]*)(?:\[[^\]]*\])?\s*(==|~=|>=)\s*(\d[\w.\-]*)',
                multiLine: true)
            .allMatches(s))
          Dependencia(m[1]!, m[3]!, exacta: m[2] == '==')
      ];

  static List<Dependencia> _pubLock(String s) {
    final out = <Dependencia>[];
    String? nombre;
    for (final l in s.split('\n')) {
      final mn = RegExp(r'^  (\S+):\s*$').firstMatch(l);
      if (mn != null) {
        nombre = mn.group(1);
        continue;
      }
      final mv = RegExp(r"""^\s+version:\s*["']?([0-9][\w.\-]*)""").firstMatch(l);
      if (mv != null && nombre != null) {
        out.add(Dependencia(nombre, mv.group(1)!));
        nombre = null;
      }
    }
    return out;
  }

  /// Revisa un conjunto de archivos. [codigoFuente] es el texto de las fuentes
  /// para medir alcance (¿se importa el paquete?).
  List<Hallazgo> revisar(Map<String, String> archivos, {String codigoFuente = ''}) {
    final out = <Hallazgo>[];
    // Con un .lock en la carpeta, el manifiesto de rangos no dice nada nuevo.
    String carpeta(String r) => r.contains('/') ? r.substring(0, r.lastIndexOf('/')) : '';
    final conLock = {
      for (final r in archivos.keys)
        if (r.endsWith('.lock') || r.endsWith('package-lock.json'))
          '${carpeta(r)}|${ecosistema(r)}'
    };
    archivos.forEach((ruta, cont) {
      final eco = ecosistema(ruta);
      if (eco.isEmpty) return;
      final esLock = ruta.endsWith('.lock') || ruta.endsWith('package-lock.json');
      if (!esLock && conLock.contains('${carpeta(ruta)}|$eco')) return;
      final lineas = cont.split('\n');
      final vistas = <String>{};
      for (final d in leer(ruta, cont).$2) {
        if (!vistas.add('${d.nombre} ${d.version}')) continue;
        final fallos = [
          for (final v in cve.paraPaquete(eco, d.nombre))
            if (v.rango(d.version) case final r?) (v, r)
        ]..sort((a, b) => b.$1.severidad.index.compareTo(a.$1.severidad.index));
        if (fallos.isEmpty) continue;
        final usado = _seUsa(eco, d.nombre, codigoFuente);
        final peor = fallos.first.$1;
        final ids = fallos.map((f) => f.$1.id).toList();
        String? corregida = '';
        for (final (_, r) in fallos) {
          if (r.$2 == null) corregida = null;
          if (corregida != null && (corregida.isEmpty || Version.comparar(r.$2!, corregida) > 0)) {
            corregida = r.$2;
          }
        }
        out.add(Hallazgo(
          regla: 'dependencia-${d.nombre}',
          cwe: peor.cwe,
          severidad: usado ? peor.severidad : _baja(peor.severidad),
          // Versión de un rango, o paquete que no se ve usar: no es seguro.
          estado: d.exacta && usado ? EstadoHallazgo.confirmada : EstadoHallazgo.duda,
          archivo: ruta,
          linea: _linea(lineas, d.nombre),
          fragmento: '${d.nombre} ${d.version}',
          descripcion: '${d.nombre} ${d.version} tiene '
              '${ids.length == 1 ? 'un fallo conocido' : '${ids.length} fallos conocidos'}: '
              '${ids.take(4).join(', ')}${ids.length > 4 ? '…' : ''}.'
              '${d.exacta ? '' : ' Es la versión mínima que admites: puede que tengas otra.'}'
              '${usado ? '' : ' Tu código no lo importa: puede venir con otro paquete.'} '
              'El más grave, según su aviso original: «${peor.resumen}».',
          arreglo: corregida != null
              ? 'Actualiza ${d.nombre} a la $corregida o posterior y pasa tus pruebas.'
              : 'Alguno no tiene versión corregida: valora sustituir ${d.nombre}.',
        ));
      }
    });
    return out;
  }

  static int _linea(List<String> lineas, String nombre) {
    final re = RegExp('(^|[\\s"\'/])${RegExp.escape(nombre)}(["\'@:=\\s>~\\[]|\$)');
    final i = lineas.indexWhere(re.hasMatch);
    return i < 0 ? 1 : i + 1;
  }

  static bool _seUsa(String eco, String paquete, String fuente) {
    if (fuente.isEmpty) return true; // sin fuentes, no podemos descartar
    if (eco == 'npm') {
      return RegExp('["\'`]${RegExp.escape(paquete)}(["\'`]|/)').hasMatch(fuente);
    }
    if (eco == 'pip') {
      // El paquete no siempre se importa por su nombre (PyYAML → yaml).
      const otros = {
        'pyyaml': 'yaml', 'pillow': 'PIL', 'beautifulsoup4': 'bs4', 'python-jose': 'jose', //
        'opencv-python': 'cv2', 'scikit-learn': 'sklearn', 'pyjwt': 'jwt', 'pycryptodome': 'Crypto',
        'python-multipart': 'multipart', 'protobuf': 'google', 'gitpython': 'git',
      };
      final n = CvePack.normal(eco, paquete);
      return RegExp('^\\s*(?:import|from)\\s+${RegExp.escape(otros[n] ?? n.replaceAll('-', '_'))}\\b',
              caseSensitive: false, multiLine: true)
          .hasMatch(fuente);
    }
    return fuente.contains('package:$paquete/');
  }

  static Severidad _baja(Severidad s) => s.index == 0 ? s : Severidad.values[s.index - 1];
}
