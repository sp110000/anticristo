// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/auditoria.dart
//
// Fachada de la auditoría estática: une el detector de código (SAST), la
// revisión de dependencias (SCA) y la de configuración (hardening) en una sola
// llamada, y devuelve un informe agregado. Es lo que usarán la app y el CLI. No
// hace red; el paquete de CVE es opcional (si no hay, no se revisan dependencias).

import 'auditor.dart';
import 'cve.dart';
import 'dependencias.dart';
import 'hallazgo.dart';
import 'hardening.dart';

/// Informe agregado de una auditoría.
class InformeSeguridad {
  final List<Hallazgo> hallazgos;
  const InformeSeguridad(this.hallazgos);

  Map<EstadoHallazgo, int> get porEstado {
    final m = {for (final e in EstadoHallazgo.values) e: 0};
    for (final h in hallazgos) {
      m[h.estado] = m[h.estado]! + 1;
    }
    return m;
  }

  Map<Severidad, int> get porSeveridad {
    final m = {for (final s in Severidad.values) s: 0};
    for (final h in hallazgos) {
      m[h.severidad] = m[h.severidad]! + 1;
    }
    return m;
  }

  List<Hallazgo> get confirmados =>
      hallazgos.where((h) => h.estado == EstadoHallazgo.confirmada).toList();

  bool get hayCritico => hallazgos.any((h) =>
      h.severidad == Severidad.critica && h.estado != EstadoHallazgo.duda);
}

class AuditoriaSeguridad {
  final Auditor auditor;
  final RevisorConfig config;
  final RevisorDependencias? dependencias;

  AuditoriaSeguridad({Auditor? auditor, RevisorConfig? config, CvePack? cve})
      : auditor = auditor ?? Auditor(),
        config = config ?? RevisorConfig(),
        dependencias = cve == null ? null : RevisorDependencias(cve);

  /// Revisa todos los archivos y agrega los hallazgos de las tres fuentes.
  InformeSeguridad revisar(Map<String, String> archivos) {
    final fuente = _fuente(archivos);
    final todos = <Hallazgo>[
      ...auditor.auditar(archivos),
      ...config.revisar(archivos),
      ...?dependencias?.revisar(archivos, codigoFuente: fuente),
    ];
    todos.sort((a, b) {
      final e = a.estado.index.compareTo(b.estado.index);
      if (e != 0) return e;
      return b.severidad.index.compareTo(a.severidad.index);
    });
    return InformeSeguridad(todos);
  }

  /// Concatena el código fuente (no manifiestos ni config) para medir alcance.
  String _fuente(Map<String, String> archivos) {
    final sb = StringBuffer();
    archivos.forEach((ruta, cont) {
      final f = ruta.split('/').last;
      if (f == 'package.json' ||
          f == 'requirements.txt' ||
          f == 'pubspec.lock') {
        return;
      }
      if (auditor.auditable(ruta)) sb.writeln(cont);
    });
    return sb.toString();
  }
}
