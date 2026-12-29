// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/mcp.dart
//
// Herramientas externas por MCP. Solo programas locales que añade la persona,
// dentro del mismo aislamiento que las pruebas y con permiso en cada llamada.
// Nunca se leen del proyecto: un repositorio ajeno podría traer las suyas.

import 'repository.dart';
export 'mcp_stub.dart' if (dart.library.io) 'mcp_io.dart';

class ServidorMcp {
  final String nombre;

  /// Orden escrita por la persona, p. ej. `node servidor.js`.
  final String orden;

  /// Carpeta del servidor; se monta en solo lectura.
  final String carpeta;
  final bool activo;
  const ServidorMcp(this.nombre, this.orden, this.carpeta, {this.activo = true});

  Map<String, dynamic> toJson() =>
      {'nombre': nombre, 'orden': orden, 'carpeta': carpeta, 'activo': activo};
  static ServidorMcp? fromJson(dynamic j) => j is Map &&
          j['nombre'] is String && j['orden'] is String && j['carpeta'] is String
      ? ServidorMcp(j['nombre'], j['orden'], j['carpeta'], activo: j['activo'] != false)
      : null;

  /// Palabras de la orden. Las comillas agrupan; no hay shell ni variables.
  static List<String> palabras(String orden) => [
        for (final m in RegExp(r'''"([^"]*)"|'([^']*)'|(\S+)''').allMatches(orden))
          m[1] ?? m[2] ?? m[3]!
      ];
}

class HerramientaMcp {
  final String servidor, nombre, descripcion;
  final Map<String, dynamic> parametros;
  const HerramientaMcp(this.servidor, this.nombre, this.descripcion, this.parametros);
  String get id => '$servidor/$nombre';

  /// Comprobación local de las restricciones básicas de JSON Schema.
  /// Las extensiones del protocolo siguen a cargo del servidor.
  String? validar(Map<String, dynamic> argumentos) {
    final obligatorios = parametros['required'];
    if (obligatorios is List) {
      for (final k in obligatorios.whereType<String>()) {
        if (!argumentos.containsKey(k)) return 'Falta el argumento $k';
      }
    }
    final props = parametros['properties'];
    if (props is! Map) return null;
    for (final e in argumentos.entries) {
      final regla = props[e.key];
      if (regla is! Map) {
        if (parametros['additionalProperties'] == false && !parametros.containsKey('patternProperties')) {
          return 'Argumento desconocido ${e.key}';
        }
        continue;
      }
      final v = e.value;
      final valido = switch (regla['type']) {
        'string' => v is String,
        'boolean' => v is bool,
        'integer' => v is num && v.isFinite && v == v.truncate(),
        'number' => v is num && v.isFinite,
        'object' => v is Map,
        'array' => v is List,
        'null' => v == null,
        _ => true,
      };
      if (!valido) return 'Tipo incorrecto en ${e.key}';
      final opciones = regla['enum'];
      if (opciones is List && v is String && !opciones.contains(v)) {
        return 'Opción no disponible en ${e.key}';
      }
    }
    return null;
  }

  /// Una línea para el modelo.
  String get ficha {
    final props = parametros['properties'];
    final obligatorios = parametros['required'];
    final args = props is! Map
        ? ''
        : [
            for (final e in props.entries.take(8))
              '"${e.key}": ${e.value is Map ? e.value['type'] ?? 'valor' : 'valor'}'
                  '${obligatorios is List && obligatorios.contains(e.key) ? '' : ' (opcional)'}'
          ].join(', ');
    final d = descripcion.replaceAll(RegExp(r'\s+'), ' ').trim();
    return '- $id {$args}: ${d.length > 140 ? d.substring(0, 140) : d}';
  }
}

/// Permiso de la persona para una llamada concreta.
typedef PermisoMcp = Future<bool> Function(HerramientaMcp h, Map<String, dynamic> argumentos);

abstract class SesionMcp {
  List<HerramientaMcp> get herramientas;
  Future<String> llamar(HerramientaMcp h, Map<String, dynamic> argumentos);
  Future<void> cerrar();
}

typedef AbrirMcp = Future<SesionMcp> Function(LocalRepo repo, ServidorMcp s);
