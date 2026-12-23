import 'dart:convert';

import 'browser_stub.dart' if (dart.library.js_interop) 'browser_api.dart' as api;
import 'js_local.dart';
import 'memory_repo.dart';

/// Proyecto abierto en el navegador: copia en memoria y descarga del resultado.
class BrowserProject extends MemoryRepo {
  BrowserProject(super.base, {super.nombre, super.avisos});

  /// El navegador siempre trae su motor de JavaScript.
  @override
  bool get canTest => files.names.any(JsLocal.esPrueba.hasMatch);

  static Future<BrowserProject?> pick(bool folder) async {
    final data = await api.pick(folder);
    return data.isEmpty ? null : BrowserProject(data);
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
