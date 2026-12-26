import 'dart:convert';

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
