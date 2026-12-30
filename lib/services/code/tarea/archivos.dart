// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/tarea/archivos.dart
//
// Lo que el encargo manda borrar o mover se hace y se comprueba sin modelo: uno
// pequeño borra el archivo y en la acción siguiente lo vuelve a escribir.
part of '../tarea_code.dart';

mixin _Archivos on _Edicion {
  bool _ordenHecha(String exigencia) => _ordenes[exigencia]?.hecha(_files.names) ?? false;

  /// Cumple las órdenes claras. Lo que no se puede (alguien lo importa, está
  /// protegido) queda para el modelo.
  Future<void> _cumplirOrdenes(List<String> exigencias) async {
    _ordenes.clear();
    for (final t in exigencias) {
      final o = OrdenArchivo.leer(t, _files.names);
      if (o == null) continue;
      _ordenes[t] = o;
      final r = await _files.execute(o.accion, (ruta, _, __) => _revisionArchivo(ruta, borrar: o.a == null));
      if (r.startsWith('Cambio aplicado')) log('Archivo · ${r.substring(17)}');
    }
  }

  /// Si con las órdenes está todo, el resultado; `null` si queda trabajo.
  Future<ResultadoTarea?> _soloOrdenes(List<String> exigencias, {required bool pasaban}) async {
    if (_ordenes.isEmpty || !exigencias.every(_ordenHecha)) return null;
    final r = repo.puedeProbar && repo.canTest ? await _probar() : null;
    if (stopped()) return const ResultadoTarea(false, 'Cancelado');
    // Antes pasaban y ahora no: hay algo que arreglar, y eso sí es del modelo.
    if (r != null && !r.passed && pasaban) return null;
    final c = await _comprobar();
    if (c != null && !c.passed) return null;
    final bien = r?.passed ?? false;
    final citan = [
      for (final o in _ordenes.values)
        for (final n in _files.names)
          if (_files.contents(n).contains(o.de.split('/').last) && n != o.a) '$n nombra ${o.de.split('/').last}'
    ];
    return ResultadoTarea(bien, 'Hecho: ${_ordenes.values.map((o) => o.texto).join('; ')}.',
        duda: !bien && r == null,
        evidencia: [
          'Hecho sin modelo: ${_ordenes.values.map((o) => o.texto).join('; ')}.',
          r == null ? 'No hay pruebas que ejecutar aquí.'
              : bien ? 'Todas las pruebas pasan (${repo.suite}).' : 'Las pruebas ya fallaban antes y siguen fallando.',
          if (citan.isNotEmpty) 'Revisa estas menciones: ${citan.take(6).join('; ')}.',
        ]);
  }
}
