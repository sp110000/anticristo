// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/preparacion_io.dart
import 'dart:io';

import 'preparacion_tipos.dart';
import 'aislamiento.dart';
import 'aislamiento_mac.dart';
import 'aislamiento_windows.dart';
import 'sdk_workspace.dart';

/// Herramientas instaladas de verdad y espacio en disco.
Future<List<PuntoPreparacion>> comprobarEquipo(String? raiz) async {
  final out = <PuntoPreparacion>[];
  if (Platform.isLinux) {
    final aislado = Aislamiento.disponible;
    out.add(PuntoPreparacion(
        'Aislamiento',
        aislado ? EstadoPunto.listo : EstadoPunto.aviso,
        aislado
            ? 'Bubblewrap instalado: las pruebas corren sin red y sin ver tus archivos.'
            : Aislamiento.instalado
                ? 'Bubblewrap está instalado, pero tu sistema no le deja aislar programas. '
                    'Solo se podrán ejecutar pruebas de JavaScript.'
            : 'Falta Bubblewrap (paquete «bubblewrap»). Solo se podrán ejecutar pruebas de JavaScript.'));
    final hay = [
      for (final (n, r) in const [
        ('Python', '/usr/bin/python3'),
        ('Node', '/usr/bin/node'),
        ('Git', '/usr/bin/git'),
      ])
        if (File(r).existsSync()) n
    ];
    out.add(PuntoPreparacion('Herramientas', EstadoPunto.listo,
        hay.isEmpty ? 'Ninguna herramienta del sistema detectada.' : 'Instaladas: ${hay.join(', ')}.'));
    try {
      final df = await Process.run('/usr/bin/df', ['-Pm', Platform.environment['HOME'] ?? '/']);
      final libre = int.tryParse('${df.stdout}'.trim().split('\n').last.split(RegExp(r'\s+'))[3]);
      if (libre != null) {
        out.add(PuntoPreparacion(
            'Espacio en disco',
            libre < 500 ? EstadoPunto.aviso : EstadoPunto.listo,
            '${(libre / 1024).toStringAsFixed(1)} GB libres.'));
      }
    } catch (_) {/* sin dato: no se inventa */}
  } else if (Platform.isAndroid || Platform.isIOS) {
    out.add(const PuntoPreparacion('Herramientas', EstadoPunto.aviso,
        'En el móvil se ejecutan pruebas de JavaScript. En otros lenguajes puedes '
        'editar, pedir cambios y exportar; faltará compilar y probar en un equipo.'));
  } else if (AislamientoWindows.disponible || AislamientoMac.disponible) {
    final hay = [
      if ((AislamientoWindows.python ?? AislamientoMac.python) != null) 'Python',
      if ((AislamientoWindows.node ?? AislamientoMac.node) != null) 'Node',
    ];
    out.add(const PuntoPreparacion('Aislamiento', EstadoPunto.listo,
        'El del sistema: las pruebas de JavaScript, TypeScript, Python y Go corren sin red y sin '
        'ver tus archivos. El resto de lenguajes se puede editar y exportar, sin comprobar.'));
    out.add(PuntoPreparacion('Herramientas', EstadoPunto.listo,
        hay.isEmpty ? 'Ninguna herramienta del sistema detectada.' : 'Instaladas: ${hay.join(', ')}.'));
  } else {
    out.add(const PuntoPreparacion('Herramientas', EstadoPunto.aviso,
        'En este sistema solo se ejecutan pruebas de JavaScript. El resto de '
        'lenguajes se puede editar y exportar, sin comprobar.'));
  }
  if (raiz != null && File('$raiz/pubspec.yaml').existsSync()) {
    try {
      final sdk = Platform.isLinux ? await SdkWorkspace.detect(raiz) : null;
      out.add(sdk == null
          ? const PuntoPreparacion('SDK de Dart o Flutter', EstadoPunto.aviso,
              'No disponible para pruebas: puedes editar Dart y exportar; falta compilar.')
          : File('$raiz/.dart_tool/package_config.json').existsSync() || sdk.standalone
              ? PuntoPreparacion('SDK de ${sdk.flutter ? 'Flutter' : 'Dart'}',
                  EstadoPunto.listo, 'Encontrado, con las dependencias resueltas.')
              : const PuntoPreparacion('Dependencias de Dart', EstadoPunto.falta,
                  'Ejecuta «pub get» en el proyecto antes de desconectarte.'));
    } on StateError catch (e) {
      out.add(PuntoPreparacion('SDK de Dart o Flutter', EstadoPunto.aviso,
          '${e.message}. Sin él puedes editar Dart y exportar, pero falta compilar.'));
    }
  }
  return out;
}
