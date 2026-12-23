// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/preparacion_web.dart
import 'dart:convert';

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import '../storage/web_glue.dart';
import 'preparacion_tipos.dart';

@JS('fetch')
external JSPromise<JSAny> _fetch(JSString ruta);

/// Partes de la app que solo se piden al usarlas. Al leerlas aquí, el service
/// worker las guarda; sin red, responde con lo guardado o falla.
const _bajoDemanda = [
  'code_worker.js',
  'wllama_glue.js',
  'wllama/esm/index.js',
  'wllama/esm/wasm/wllama.wasm',
  'wllama/compat/wllama.wasm', // Safari y Firefox
];

Future<bool> _guardarTodo() async {
  try {
    for (final r in _bajoDemanda) {
      final res = await _fetch(r.toJS).toDart as JSObject;
      if (!(res.getProperty<JSBoolean>('ok'.toJS).toDart)) return false;
      await res.callMethod<JSPromise<JSAny?>>('arrayBuffer'.toJS).toDart;
    }
    return true;
  } catch (_) {
    return false;
  }
}

Future<List<PuntoPreparacion>> comprobarEquipo(String? raiz) async {
  try {
    final d = jsonDecode((await requireGlue().diagnostico().toDart).toDart) as Map;
    final libre = d['cuota'] is num && d['usado'] is num
        ? ((d['cuota'] as num) - (d['usado'] as num)) / (1024 * 1024 * 1024)
        : null;
    final completa = d['serviceWorker'] != null && await _guardarTodo();
    return [
      PuntoPreparacion(
          'App sin conexión',
          completa ? EstadoPunto.listo : EstadoPunto.falta,
          completa
              ? 'La app, el motor y el ejecutor de pruebas están guardados en este navegador.'
              : 'Recarga la página con internet y vuelve a abrir esta pantalla para que quede guardada.'),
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
