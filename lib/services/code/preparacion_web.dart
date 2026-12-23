// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/preparacion_web.dart
import 'dart:convert';

import 'dart:js_interop';

import '../storage/web_glue.dart';
import 'preparacion_tipos.dart';

Future<List<PuntoPreparacion>> comprobarEquipo(String? raiz) async {
  try {
    final d = jsonDecode((await requireGlue().diagnostico().toDart).toDart) as Map;
    final libre = d['cuota'] is num && d['usado'] is num
        ? ((d['cuota'] as num) - (d['usado'] as num)) / (1024 * 1024 * 1024)
        : null;
    return [
      PuntoPreparacion(
          'App sin conexión',
          d['serviceWorker'] == null ? EstadoPunto.falta : EstadoPunto.listo,
          d['serviceWorker'] == null
              ? 'Recarga la página una vez con internet para que quede guardada.'
              : 'La app está guardada en este navegador.'),
      PuntoPreparacion(
          'Almacenamiento',
          d['persistente'] == true ? EstadoPunto.listo : EstadoPunto.aviso,
          '${d['persistente'] == true ? 'Protegido.' : 'El navegador podría borrarlo si falta espacio; instala la app para protegerlo.'}'
          '${libre == null ? '' : ' ${libre.toStringAsFixed(1)} GB disponibles.'}'),
      PuntoPreparacion(
          'Velocidad',
          d['aislado'] == true ? EstadoPunto.listo : EstadoPunto.aviso,
          d['aislado'] == true
              ? 'El modelo usa varios núcleos.'
              : 'Sin aislamiento de origen el modelo usa un solo núcleo.'),
      const PuntoPreparacion('Herramientas', EstadoPunto.aviso,
          'En el navegador se ejecutan pruebas de JavaScript. En otros lenguajes '
          'puedes editar y exportar; faltará compilar y probar.'),
    ];
  } catch (e) {
    return [PuntoPreparacion('Navegador', EstadoPunto.aviso, 'No se pudo comprobar: $e')];
  }
}
