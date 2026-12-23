// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/tarea_code.dart
//
// Motor de una tarea de Anticristo Code, el mismo para la interfaz y la CLI:
// localiza los archivos, prepara el contexto, lanza los agentes sobre la copia
// aislada y comprueba el resultado con código, no con la palabra del modelo.

import 'dart:math' as math;

import 'code_agent.dart';
import 'context_policy.dart';
import 'project_team.dart';
import 'repository.dart';

/// `@ruta`, `@carpeta/` o `@ruta:10-20` dentro de la petición.
class Referencia {
  final String ruta;
  final int? desde, hasta;
  const Referencia(this.ruta, [this.desde, this.hasta]);

  static final _re = RegExp(r'(?<![\w.])@([\w\-./ñÑáéíóúÁÉÍÓÚ]+)(?::(\d+)(?:-(\d+))?)?');

  static List<Referencia> buscar(String texto, Iterable<String> rutas) {
    final out = <Referencia>[];
    for (final m in _re.allMatches(texto)) {
      final n = m[1]!.replaceAll(RegExp(r'[./]+$'), '');
      final a = int.tryParse(m[2] ?? ''), b = int.tryParse(m[3] ?? '');
      final casan = rutas.contains(n)
          ? [n]
          : rutas.where((r) => r.startsWith('$n/')).toList();
      if (casan.isEmpty) {
        casan.addAll(rutas.where((r) => r.endsWith('/$n')));
        if (casan.length > 1) casan.clear(); // ambigua: mejor no adivinar
      }
      out.addAll(casan.map((r) => Referencia(r, a, b ?? a)));
    }
    return out;
  }

  /// `@algo` que no corresponde a ningún archivo del proyecto.
  static List<String> desconocidas(String texto, Iterable<String> rutas) => [
        for (final m in _re.allMatches(texto))
          if (buscar(m[0]!, rutas).isEmpty) m[0]!
      ];
}

class ResultadoTarea {
  /// Hay cambios y todas las pruebas pasan en la última ejecución.
  final bool verificado;
  final String respuesta;
  final String plan;

  /// Qué demuestra el resultado y qué no, en frases para la persona.
  final List<String> evidencia;
  const ResultadoTarea(this.verificado, this.respuesta,
      {this.plan = '', this.evidencia = const []});
}

class TareaCode {
  final LocalRepo repo;
  final ContextPolicy policy;
  final Future<String> Function(String system, String input) generate;
  final void Function(String) log;
  final bool Function() stopped;
  final ProjectIndex indice;
  final Encoder? encode;
  final bool revisar;

  TareaCode(this.repo, this.policy, this.generate, this.log, this.stopped,
      {ProjectIndex? indice, this.encode, this.revisar = false})
      : indice = indice ?? ProjectIndex();

  List<Referencia> _refs = const [];
  List<String> _rutas = const [];
  String _objetivo = '';
  String? _pruebasComprobadas;
  bool _detectan = false;

  CodeWorkspace get _files => repo.files;

  /// Contenido actual de los archivos relevantes, dentro del presupuesto.
  /// Los que no han cambiado van primero: así el motor reutiliza esa parte del
  /// prompt entre pasos y en CPU solo evalúa lo nuevo.
  String contexto() {
    final rutas = <String>{
      ..._refs.map((r) => r.ruta),
      ..._rutas,
      ..._files.created,
      ..._files.modified,
    }.where(_files.names.contains).toList();
    final orden = [
      ...rutas.where((r) => !_files.modified.contains(r)),
      ...rutas.where(_files.modified.contains),
    ];
    // Lo modificado y lo que pidió la persona no puede quedarse fuera.
    final obligadas = {..._refs.map((r) => r.ruta), ..._files.modified};
    var libre = policy.inputChars * 45 ~/ 100;
    final trozos = <String, String>{};
    final prioridad = [
      ...orden.where(obligadas.contains),
      ...orden.where((r) => !obligadas.contains(r)),
    ];
    for (final ruta in prioridad) {
      if (libre < 300) break;
      final texto = _trozo(ruta, math.max(300, libre * 2 ~/ 3));
      final marca = _files.created.contains(ruta)
          ? 'nuevo'
          : !repo.editable(ruta)
              ? 'protegido, no editable'
              : _files.modified.contains(ruta)
                  ? 'modificado'
                  : 'original';
      final bloque = '=== $ruta ($marca)\n$texto';
      if (bloque.length > libre) continue;
      trozos[ruta] = bloque;
      libre -= bloque.length;
    }
    return [for (final r in orden) if (trozos[r] case final t?) t].join('\n');
  }

  String _trozo(String ruta, int max) {
    final texto = _files.contents(ruta);
    if (texto.length <= max) return texto;
    final lineas = texto.split('\n');
    final ref = _refs.where((r) => r.ruta == ruta && r.desde != null).firstOrNull;
    int centro;
    if (ref != null) {
      centro = (ref.desde! + ref.hasta!) ~/ 2;
    } else {
      // La línea que más se parece a la petición.
      final palabras = ProjectIndex.terms(_objetivo);
      var mejor = 0;
      centro = 1;
      for (var i = 0; i < lineas.length; i++) {
        final n = ProjectIndex.terms(lineas[i]).intersection(palabras).length;
        if (n > mejor) {
          mejor = n;
          centro = i + 1;
        }
      }
    }
    var a = math.min(centro, lineas.length) - 1, b = a;
    var largo = lineas[a].length;
    while (a > 0 || b < lineas.length - 1) {
      final antes = largo;
      if (a > 0 && largo + lineas[a - 1].length + 1 < max - 80) {
        largo += lineas[--a].length + 1;
      }
      if (b < lineas.length - 1 && largo + lineas[b + 1].length + 1 < max - 80) {
        largo += lineas[++b].length + 1;
      }
      if (largo == antes) break;
    }
    return '[líneas ${a + 1}-${b + 1} de ${lineas.length}; usa read para ver más]\n'
        '${lineas.sublist(a, b + 1).join('\n')}';
  }

  bool get _pidePruebas =>
      RegExp(r'\b(prueba|test)', caseSensitive: false).hasMatch(_objetivo) &&
      RegExp(r'escrib|añad|agreg|crea|nuev|write|add|with test|con prueba',
              caseSensitive: false)
          .hasMatch(_objetivo);

  Iterable<String> get _pruebasNuevas =>
      _files.modified.where(Proteccion.esPrueba);

  String _ejemploPrueba() {
    final previa = _files.names
        .where((n) => Proteccion.esPrueba(n) && !_files.created.contains(n))
        .firstOrNull;
    if (previa == null) {
      return _files.names.any((n) => n.endsWith('.py'))
          ? 'tests/test_nueva.py'
          : 'test/nueva.test.js';
    }
    final corte = previa.lastIndexOf('/') + 1;
    final base = previa.substring(corte);
    return previa.substring(0, corte) +
        (base.startsWith('test_') ? 'test_nueva_$base'.replaceFirst('_test_', '_') : 'nueva_$base');
  }

  /// Condiciones que la tarea aún no cumple. Las decide el código.
  Future<String?> pendiente() async {
    if (_files.modified.isEmpty) {
      return 'no has modificado ningún archivo. Aplica el cambio con replace o write.';
    }
    if (!repo.puedeProbar) return null;
    if (_pidePruebas && _pruebasNuevas.isEmpty) {
      return 'faltan las pruebas nuevas que pide la tarea. Créalas con write, '
          'por ejemplo en ${_ejemploPrueba()}.';
    }
    if (_pruebasNuevas.isNotEmpty && !await _pruebasDetectan()) {
      return 'las pruebas nuevas también pasan con el código original, así que '
          'no comprueban el cambio. Añade un caso que falle sin él.';
    }
    return null;
  }

  /// ¿Fallan las pruebas nuevas contra el código original? Si no, no prueban
  /// nada. Se ejecuta aparte: la copia de trabajo no se toca.
  Future<bool> _pruebasDetectan() async {
    if (_files.modified.every(Proteccion.esPrueba)) return true;
    final firma = [for (final n in _pruebasNuevas) '$n\n${_files.contents(n)}'].join('\n');
    if (firma == _pruebasComprobadas) return _detectan;
    final antes = <String, String>{
      for (final n in _files.names)
        if (Proteccion.esPrueba(n))
          n: _files.contents(n)
        else if (!_files.created.contains(n))
          n: repo.original(n)
    };
    final r = await repo.probarCon(antes);
    _pruebasComprobadas = firma;
    _detectan = !r.passed;
    log(_detectan
        ? 'Las pruebas nuevas fallan con el código original: sí detectan el cambio.'
        : 'Las pruebas nuevas pasan también con el código original.');
    return _detectan;
  }

  /// Solo rutas editables, y nunca una reescritura que quite comprobaciones.
  Future<bool> _revision(String ruta, String antes, String despues) async {
    if (stopped()) return false;
    if (_files.names.contains(ruta) && !repo.editable(ruta)) {
      log('Protegido, no se modifica · $ruta');
      return false;
    }
    if (Proteccion.esPrueba(ruta) &&
        Proteccion.comprobaciones(despues) < Proteccion.comprobaciones(antes)) {
      log('Rechazado: quitaría comprobaciones de $ruta');
      return false;
    }
    return true;
  }

  Future<ResultadoTarea> ejecutar(String objetivo, ModoCode modo,
      {String memoria = ''}) async {
    _objetivo = objetivo;
    _refs = Referencia.buscar(objetivo, _files.names);
    log('Buscando los archivos relacionados…');
    try {
      _rutas = await indice.rank(_files, objetivo, encode: encode, stopped: stopped);
    } catch (_) {
      if (encode == null) rethrow;
      log('Búsqueda por símbolos, sin vectores.');
      _rutas = await indice.rank(_files, objetivo, stopped: stopped);
    }
    if (stopped()) return const ResultadoTarea(false, 'Cancelado');
    final rutas = {..._refs.map((r) => r.ruta), ..._rutas}.toList();
    log('Contexto · ${rutas.take(8).join(', ')}');

    if (modo != ModoCode.programar) {
      final agente = CodeAgent(_files, policy,
          modo: modo, contexto: contexto, inspect: repo.git?.inspect);
      final r = await agente.run(
          modo == ModoCode.planificar
              ? '$objetivo\nNo edites. Devuelve en final un plan breve y numerado: '
                  'archivos que cambiarías, qué cambio y qué pruebas añadirías.'
              : objetivo,
          generate: generate,
          review: (_, a, b) async => false,
          log: log,
          cancelled: stopped);
      return ResultadoTarea(false, r, plan: modo == ModoCode.planificar ? r : '');
    }

    final equipo = ProjectTeam(_files, policy, generate, log, stopped,
        inspect: repo.git?.inspect,
        contexto: contexto,
        pendiente: pendiente,
        revisar: revisar);
    var ok = await equipo.run(objetivo, rutas, memoria, _revision,
        repo.puedeProbar ? repo.test : null);
    if (stopped()) return ResultadoTarea(false, 'Cancelado', plan: equipo.plan);
    final evidencia = <String>[];
    if (_files.modified.isEmpty) {
      return ResultadoTarea(false, equipo.respuesta,
          plan: equipo.plan, evidencia: const ['No se ha modificado ningún archivo.']);
    }
    if (!repo.puedeProbar) {
      evidencia.add('Este dispositivo no puede ejecutar las pruebas de este '
          'proyecto: el cambio está sin comprobar.');
    } else if (ok) {
      evidencia.add('Todas las pruebas pasan (${repo.suite}).');
      final falta = await pendiente();
      if (falta != null) evidencia.add('Atención: $falta');
      if (_pruebasNuevas.isNotEmpty && _detectan) {
        evidencia.add('Las pruebas nuevas fallan con el código original.');
      }
    } else {
      evidencia.add('Las pruebas no pasan: el cambio no está verificado.');
    }
    return ResultadoTarea(ok, equipo.respuesta,
        plan: equipo.plan, evidencia: evidencia);
  }
}
