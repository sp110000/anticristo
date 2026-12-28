import 'dart:convert';
import 'dart:typed_data';

import 'filtro_fuentes.dart';

import 'browser_stub.dart' if (dart.library.js_interop) 'browser_api.dart' as api;
import 'js_local.dart';
import 'memory_repo.dart';
import 'zip_proyecto.dart';

/// Proyecto abierto en el navegador: copia en memoria y descarga del resultado.
class BrowserProject extends MemoryRepo {
  BrowserProject(super.base, {super.nombre, super.avisos, super.recursos, super.revisables});

  /// El navegador siempre trae su motor de JavaScript.
  @override
  bool get canTest => files.names.any(JsLocal.esPrueba.hasMatch);

  static Future<BrowserProject?> pick(bool folder) async {
    // Mismo filtro y mismos límites que al abrir un ZIP.
    final data = await api.pick(folder);
    if (data.isEmpty) return null;
    final leido = ZipProyecto.reunir({
      for (final e in data.entries) e.key: (tamano: e.value.length, leer: () => e.value)
    });
    return BrowserProject(leido.archivos, avisos: leido.avisos, recursos: leido.recursos,
        revisables: leido.revisables);
  }
  static Future<BrowserProject?> abrir(String modo,
      Future<List<String>?> Function(Map<String,int>) seleccionar) async {
    final entrada = await api.elegirProyecto(modo);
    if (entrada == null) return null;
    return desdeIndice(entrada.nombre, entrada.rutas, entrada.leer, seleccionar);
  }

  static Future<BrowserProject?> desdeIndice(String nombre, List<(String,int)> rutas,
      Future<Uint8List> Function(int) leer,
      Future<List<String>?> Function(Map<String,int>) seleccionar) async {
    final filtro = FiltroFuentes();
    final indices = <String,int>{};
    final datos = <String,Uint8List>{};
    final fuentes = <String,int>{};
    final extra = <String,int>{};
    var auxiliares = 0, omitidos = 0;
    for (final (i, (n, tam)) in rutas.indexed) {
      if (tam < 0 || n.split('/').any((p) => p == '..' || p.isEmpty ||
          p == '.git' || FiltroFuentes.carpetasGeneradas.contains(p))) {
        continue;
      }
      if (indices.containsKey(n)) throw FormatException('Ruta duplicada: $n');
      indices[n] = i;
      if ((n == '.gitignore' || n.endsWith('/.gitignore')) && tam <= maxBytesArchivo) {
        auxiliares += tam;
        if (auxiliares > maxBytesBloqueo) throw const FormatException('Demasiadas reglas de exclusión.');
        final bytes = await leer(i);
        datos[n] = bytes;
        filtro.ignorar(n == '.gitignore' ? '' : n.substring(0,n.length-11),
            utf8.decode(bytes, allowMalformed:true));
      }
    }
    var total = 0, recursos = 0;
    for (final n in indices.keys) {
      final tam = rutas[indices[n]!].$2;
      if (datos.containsKey(n)) continue;
      if (FiltroFuentes.esSecreto(n)) {
        omitidos++;
      } else if (tam <= maxBytesArchivo && filtro.fichero(n)) {
        fuentes[n] = tam;
        total += tam;
      } else if (FiltroFuentes.paraRevisar(n) && tam + auxiliares <= maxBytesBloqueo) {
        extra[n] = tam;
        auxiliares += tam;
      } else if (FiltroFuentes.esRecurso(n) && filtro.auxiliar(n) &&
          FiltroFuentes.rutaValida(n) && tam <= maxBytesRecurso && tam + recursos <= maxBytesRecursos) {
        extra[n] = tam;
        recursos += tam;
      } else {
        omitidos++;
      }
    }
    final parcial = fuentes.length > maxArchivosProyecto || total > maxBytesProyecto;
    final elegidos = parcial ? await seleccionar(fuentes) : fuentes.keys.toList();
    if (elegidos == null) return null;
    if (elegidos.length > maxArchivosProyecto ||
        elegidos.fold<int>(0,(s,n)=>s+fuentes[n]!) > maxBytesProyecto) {
      throw const FormatException('Reduce la selección.');
    }
    final pendientes = [...elegidos, ...extra.keys];
    // Grupos pequeños para evitar miles de lectores simultáneos.
    for (var i=0; i<pendientes.length; i+=8) {
      await Future.wait(pendientes.skip(i).take(8).map((n) async {
        final idx = indices[n]!;
        final bytes = await leer(idx);
        if (bytes.length != rutas[idx].$2) throw FormatException('Cambió el tamaño de $n');
        datos[n] = bytes;
      }));
    }
    final leido = ZipProyecto.reunir({
      for (final e in datos.entries) e.key: (tamano:e.value.length, leer:()=>e.value)
    });
    if (omitidos > 0) leido.avisos.add('$omitidos archivos excluidos por formato, reglas o tamaño.');
    if (parcial) {
      leido.avisos.add('Selección de ${elegidos.length} de ${fuentes.length} fuentes. '
        'El ZIP contiene solo la copia abierta. Usa Parche Git sobre el original.');
    }
    return BrowserProject(leido.archivos, nombre: parcial ? '$nombre (selección)' : nombre,
        avisos: leido.avisos, recursos: leido.recursos, revisables: leido.revisables);
  }

  factory BrowserProject.example() => BrowserProject({
    'src/suma.js': 'module.exports = (a, b) => a - b;\n',
    'test/suma.test.js': """const assert = require('node:assert/strict');
const suma = require('../src/suma');
assert.strictEqual(suma(2, 3), 5);
assert.strictEqual(suma(-1, 1), 0);
""",
  }, nombre: 'Ejemplo');

  void export(bool patch) => api.download(jsonEncode({
    for (final n in files.names)
      if (!patch || original(n) != files.contents(n)) n: [original(n),files.contents(n)]
  }),patch);
}
