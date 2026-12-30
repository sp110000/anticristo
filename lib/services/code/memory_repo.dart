// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/memory_repo.dart
//
// Proyecto que vive solo en la copia local: abierto desde un ZIP, creado desde
// cero o importado en el navegador. Funciona igual en teléfono y en web. Nada
// se escribe en el origen: el resultado se exporta como ZIP o como parche.

import 'dart:typed_data';

import 'cambios.dart';
import 'code_agent.dart';
import 'filtro_fuentes.dart';
import 'js_local.dart';
import 'parche.dart';
import 'repository.dart';
import 'memoria_proyecto.dart';
import 'zip_proyecto.dart';

class MemoryRepo implements LocalRepo {
  final Map<String, String> _base;
  @override
  Future<TestResult?> compilar() async => null;

  @override
  final String nombre;
  @override
  final List<String> avisos;

  /// Imágenes, fuentes y sonidos: no se editan.
  final Map<String, Uint8List> recursos;

  /// Archivos `.lock` y flujos de CI: solo los lee la revisión de seguridad.
  final Map<String, String> revisables;

  MemoryRepo(this._base,
      {this.nombre = 'Proyecto', this.avisos = const [], this.recursos = const {},
      this.revisables = const {}}) {
    for (final e in _base.entries) {
      files.add(e.key, e.value);
    }
    files.origen = original;
  }

  factory MemoryRepo.zip(Uint8List bytes, {required String nombre}) {
    final leido = ZipProyecto.leer(bytes);
    return MemoryRepo(leido.archivos,
        nombre: nombre, avisos: leido.avisos, recursos: leido.recursos,
        revisables: leido.revisables);
  }

  /// Proyecto nuevo de JavaScript con una prueba que ya se puede ejecutar.
  factory MemoryRepo.nuevo(String nombre) {
    final r = MemoryRepo({}, nombre: nombre)..files.create('README.md', '# $nombre\n');
    _inicial.forEach(r.files.create);
    return r;
  }

  static const _inicial = {
    'src/index.js':
        "function saludo(nombre) {\n  return 'Hola, ' + nombre;\n}\n\nmodule.exports = { saludo };\n",
    'test/index.test.js':
        "const test = require('node:test');\nconst assert = require('node:assert/strict');\n"
            "const { saludo } = require('../src/index');\n\n"
            "test('saluda por el nombre', () => {\n  assert.equal(saludo('Ana'), 'Hola, Ana');\n});\n",
  };

  /// Vacío, o con el ejemplo inicial sin tocar: se puede cambiar por otra cosa.
  static bool sinEmpezar(CodeWorkspace f) =>
      f.names.isEmpty ||
      f.names.length == _inicial.length + 1 &&
          f.created.contains('README.md') &&
          f.contents('README.md').trim().split('\n').length == 1 &&
          _inicial.entries.every((e) => f.created.contains(e.key) && f.contents(e.key) == e.value);

  /// Contenido original, para guardar la sesión.
  Map<String, String> get base => Map.unmodifiable(_base);

  @override
  final files = CodeWorkspace(limit: maxArchivosProyecto);
  @override
  bool get puedeProbar =>
      JsLocal.disponible &&
      files.names.any((n) => RegExp(r'\.c?js$').hasMatch(n));
  @override
  bool get canTest => JsLocal.disponible && files.names.any(JsLocal.esPrueba.hasMatch);
  @override
  String get suite => canTest ? 'QuickJS' : 'Copias locales';
  @override
  GitSession? get git => null;
  @override
  bool editable(String name) =>
      files.created.contains(name) ||
      (_base.containsKey(name) &&
          (files.autorizados.contains(name) || !Proteccion.vedadoAlAgente(name)));
  @override
  bool editableAMano(String name) =>
      files.names.contains(name) && !Proteccion.esGenerado(name);
  @override
  String original(String name) => _base[name] ?? '';

  @override
  Uint8List? recurso(String name) => recursos[name];
  @override
  Iterable<String> get nombresRecursos => recursos.keys;

  @override
  bool get puedeComprobar => false;
  @override
  Future<TestResult?> comprobar() async => null;

  void edit(String name, String text) {
    if (!editable(name) || text.length > 200000 || text.contains('\x00')) {
      throw const FormatException('Revisa el tamaño y el tipo de archivo');
    }
    files.updateCopy(name, text, original(name));
  }

  @override
  Future<TestResult> test() =>
      probarCon({for (final n in files.names) n: files.contents(n)});
  @override
  Future<TestResult> probarCon(Map<String, String> contenidos) =>
      JsLocal.probar(contenidos);
  @override
  Future<String?> guionPython(String guion, Map<String, String> contenidos) async => null;
  @override
  Future<Map<String, String>> paraRevisar() async => revisables;
  @override
  void cancel() => JsLocal.detener();
  @override
  Future<void> save({bool sinPruebas = false}) async =>
      throw UnsupportedError('Exporta los cambios');
  @override
  Future<List<String>> sincronizar() async => const [];

  /// Dónde guarda la app la memoria de este proyecto, que no tiene carpeta.
  Future<String?> Function()? memoriaLee;
  Future<void> Function(String?)? memoriaEscribe;
  @override
  Future<String?> leerMemoria() async => memoriaLee?.call();
  @override
  Future<void> escribirMemoria(String texto) async => memoriaEscribe?.call(texto);
  @override
  Future<void> forget() async => memoriaEscribe?.call(null);
  @override
  Future<String> recall() async =>
      MemoriaProyecto.leer(await leerMemoria()).tareas.take(5).join('\n');
  @override
  Future<void> remember(String summary) async =>
      escribirMemoria((MemoriaProyecto.leer(await leerMemoria())..hecho(summary)).json());
}

/// Exportación común a cualquier proyecto.
extension Exportar on LocalRepo {
  Uint8List zip() => ZipProyecto.escribir(
      {for (final n in files.names) n: files.contents(n)},
      this is MemoryRepo ? (this as MemoryRepo).recursos : const {});

  /// Parche con los cambios de la copia, aplicable con `git apply`.
  String parche([Iterable<String>? rutas]) => Parche.unificado({
        for (final c in cambios)
          if (rutas == null || rutas.contains(c.ruta)) c.ruta: (c.antes, c.despues),
      });

  /// Todo lo que cambia respecto al proyecto, borrados incluidos.
  List<Cambio> get cambios => files.cambios(original);
}
