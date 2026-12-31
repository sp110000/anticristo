// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/consola/ajustes_consola.dart
//
// Lo que la terminal recuerda de la persona, en su carpeta de configuración. Un
// proyecto no puede poner nada aquí: ni modelos ni programas.

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../mcp.dart';

class AjustesConsola {
  final File archivo;
  String? modelo;
  List<ServidorMcp> servidores;
  AjustesConsola._(this.archivo, this.modelo, this.servidores);

  factory AjustesConsola.leer({String? carpeta}) {
    final e = Platform.environment;
    final f = File(p.join(
        carpeta ?? e['XDG_CONFIG_HOME'] ?? (Platform.isWindows ? e['APPDATA'] ?? '.' : '${e['HOME']}/.config'),
        'lili-code', 'ajustes.json'));
    try {
      final j = jsonDecode(f.readAsStringSync()) as Map;
      return AjustesConsola._(f, j['modelo'] as String?, [
        for (final s in j['herramientas'] as List? ?? [])
          if (ServidorMcp.fromJson(s) case final x?) x
      ]);
    } catch (_) {
      return AjustesConsola._(f, null, []);
    }
  }

  void guardar() {
    archivo.parent.createSync(recursive: true);
    File('${archivo.path}.tmp')
      ..writeAsStringSync(const JsonEncoder.withIndent('  ')
          .convert({'modelo': modelo, 'herramientas': servidores}), flush: true)
      ..renameSync(archivo.path);
  }

  /// Dónde guarda los modelos la app en este equipo, si está instalada.
  static Directory? carpetaDeLaApp() {
    final casa = Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
    if (casa == null) return null;
    var documentos = [p.join(casa, 'Documents'), p.join(casa, 'Documentos')];
    if (Platform.isLinux) {
      try {
        final r = Process.runSync('xdg-user-dir', ['DOCUMENTS']);
        if (r.exitCode == 0) documentos = ['${r.stdout}'.trim(), ...documentos];
      } on ProcessException {
        // Sin escritorio.
      }
    }
    for (final d in documentos) {
      for (final nombre in const ['LILIModelos', 'VierordtModels']) {
        final c = Directory(p.join(d, nombre));
        if (c.existsSync()) return c;
      }
    }
    return null;
  }
}
