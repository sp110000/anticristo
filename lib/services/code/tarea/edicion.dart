// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/tarea/edicion.dart
//
// Del texto del modelo a la copia de trabajo: aplicar acciones, rechazar las que
// dañan, ejecutar las pruebas y volver atrás.
part of '../tarea_code.dart';

final _noCarga = RegExp(
    r'SyntaxError|Failed to load|Compilation failed|unexpected EOF|syntax error|'
    r'build failed|IndentationError|could not compile|Parse error',
    caseSensitive: false);

/// `if (`, `not (`: no son llamadas.
final _palabraClave = RegExp(r'^(?:if|elif|else|for|while|switch|catch|return|not|in|is|and|or|assert|lambda|await|yield|'
    r'del|typeof|new|throw|match|when|until|unless|func|function|def|fn|super|sizeof)$');

final _pideQuitar = RegExp(
    r'\b(elimin|borr|quit|renombr|simplific|remove|delete|rename)',
    caseSensitive: false);

final _cabeceraRe = RegExp(
    r'^(?:#![^\n]*\n)?(?:(?:[ \t]*(?://(?!/)|#(?![!\[a-z]))[^\n]*\n)+|/\*[\s\S]*?\*/[ \t]*\n)?\s*');

mixin _Edicion on _EnPiezas {
  String _motivo = '';

  /// Solo rutas editables, y nunca una reescritura que quite comprobaciones,
  /// deje partes sin escribir o pierda funciones que nadie pidió quitar.
  Future<bool> _revision(String ruta, String antes, String despues) async {
    if (stopped()) return false;
    _motivo = '';
    final existe = _files.names.contains(ruta);
    if (AccionModelo.esOrden(despues)) {
      _motivo = 'el contenido de $ruta sería una acción JSON, no el archivo. '
          'La acción va fuera del código.';
    } else if (_files.dePersona.contains(ruta)) {
      _motivo = 'la persona está editando $ruta ahora mismo: no lo toques';
    } else if (existe && !repo.editable(ruta)) {
      if (!Proteccion.esGenerado(ruta)) _pedidos.add(ruta);
      _motivo = '$ruta está protegido: no se puede modificar. Las pruebas '
          'nuevas van en un archivo nuevo, por ejemplo ${rutaPrueba()}.';
    } else if ((Proteccion.esPrueba(ruta) || antes.contains('#[test]')) &&
        Proteccion.comprobaciones(despues) < Proteccion.comprobaciones(antes)) {
      _motivo = 'quitaría comprobaciones de $ruta';
    } else if (_omision.hasMatch(despues) && !_omision.hasMatch(antes)) {
      _motivo = 'has dejado partes sin escribir en $ruta («${_omision.firstMatch(despues)![0]!.trim()}»). '
          'Escribe el contenido completo';
    } else if (existe) {
      _motivo = ContratoCode.perdida(ruta, antes, despues, _objetivo);
    }
    if (existe && _motivo.isEmpty && !_pideQuitar.hasMatch(_objetivo)) {
      final perdidas = _definiciones(antes).difference(_definiciones(despues));
      if (perdidas.isNotEmpty && antes.length > 40) {
        _motivo = 'la versión nueva de $ruta pierde ${perdidas.take(5).join(', ')}. '
            'Conserva lo que la tarea no pide quitar';
      }
    }
    if (_motivo.isNotEmpty) log('Rechazado · $_motivo');
    return _motivo.isEmpty;
  }

  /// Borrar o mover: solo si lo pide el encargo, y nunca algo que se sigue usando.
  Future<bool> _revisionArchivo(String ruta, {required bool borrar}) async {
    if (stopped()) return false;
    _motivo = '';
    if (!(borrar ? Permisos.borra(_objetivo) : Permisos.mueve(_objetivo))) {
      _motivo = 'la tarea no pide ${borrar ? 'borrar' : 'mover'} archivos';
    } else if (_files.dePersona.contains(ruta)) {
      _motivo = 'la persona está editando $ruta ahora mismo: no lo toques';
    } else if (!repo.editable(ruta)) {
      if (!Proteccion.esGenerado(ruta)) _pedidos.add(ruta);
      _motivo = '$ruta está protegido';
    } else if (borrar) {
      final usan = [for (final n in _files.names) if (n != ruta && _files.graph.usa(n).contains(ruta)) n];
      if (usan.isNotEmpty) {
        _motivo = '${usan.take(4).join(', ')} todavía lo importa: cambia eso antes';
      }
    }
    if (_motivo.isNotEmpty) log('Rechazado · $_motivo');
    return _motivo.isEmpty;
  }

  /// El encargo manda quitarlo y ya está hecho.
  bool _yaQuitado(Object? ruta) => ruta is String && !_files.names.contains(ruta) &&
      _files.deleted.contains(ruta) && _ordenes.values.any((o) => o.de == ruta);

  /// Lo que el encargo manda hacer con archivos enteros, según la exigencia que lo pide.
  final _ordenes = <String, OrdenArchivo>{};

  String _anterior = '';
  int _repetidas = 0;

  /// Rondas seguidas sin ningún cambio efectivo. Con temperatura 0 y el mismo
  /// texto delante, el modelo daría la misma respuesta hasta agotar los intentos.
  int _estancado = 0;

  int _cortadas = 0;

  String _noCupo(String ruta) {
    final existe = _files.names.contains(ruta);
    return 'Tu respuesta era demasiado larga y se cortó${ruta.isEmpty ? '' : ' al escribir $ruta'}: '
        'esa parte no se ha guardado. '
        '${existe ? 'No escribas el archivo entero: cambia solo las líneas necesarias con replace, una acción por cambio.'
            : 'Escribe menos código cada vez: primero un archivo corto con lo imprescindible y amplíalo después con replace.'}';
  }

  /// Una ronda de acciones. [destino]: si el modelo devuelve solo un bloque de
  /// código, sin JSON, se toma como contenido de ese archivo.
  Future<({int cambios, String notas, String? fin})> _ronda(String paso,
      {String? destino, bool solo = false, double? temperatura, int? maxTokens}) async {
    if (_porPiezas && destino == null) {
      _otraVez();
      final entrada = _entradaPiezas(_EnPiezas._pasoPiezas(paso), _sitio(maxTokens));
      final salida = await _generar(_sistemaPiezas, entrada, _gramaticaPiezas,
          maxTokens: _sitio(maxTokens), temperatura: _temperatura(temperatura));
      if (stopped()) return (cambios: 0, notas: '', fin: null);
      _repetidas = salida.trim() == _anterior ? _repetidas + 1 : 0;
      _anterior = salida.trim();
      return _aplicar(salida, cortada: medidor.cortada);
    }
    final salida = await _pedir(paso,
        maxTokens: _sitio(maxTokens),
        gramatica: _gramatica(destino, solo),
        temperatura: _temperatura(temperatura));
    if (stopped()) return (cambios: 0, notas: '', fin: null);
    _repetidas = salida.trim() == _anterior ? _repetidas + 1 : 0;
    _anterior = salida.trim();
    return _aplicar(salida, cortada: medidor.cortada, destino: destino, solo: solo);
  }

  /// Lo que no cupo la última vez necesita más sitio.
  int? _sitio(int? maxTokens) => _cortadas == 0
      ? maxTokens
      : math.min((maxTokens ?? policy.salida) * 2, policy.tokens ~/ 2);

  /// Si repite la misma respuesta, el siguiente intento explora un poco más.
  double? _temperatura(double? pedida) => math.max(_repetidas, _estancado) == 0
      ? pedida
      : math.min(0.8, 0.2 + math.max(_repetidas, _estancado) * .2);

  /// Una herramienta externa admite cualquier argumento: ahí va libre.
  String? _gramatica(String? destino, bool solo) => solo
      ? GramaticaCode.codigo
      : _herramientasMcp.isNotEmpty ? null : GramaticaCode.acciones(
          _files.names.where(_puede), _files.names, bloque: destino != null,
          borra: Permisos.borra(_objetivo), mueve: Permisos.mueve(_objetivo));

  /// La misma pregunta que haría [_ronda], con varias respuestas a la vez.
  Future<List<Respuesta>> _pedirVarias(String paso, List<double> temperaturas,
      {String? destino, bool solo = false}) async {
    final sitio = _sitio(null);
    final piezas = _porPiezas && destino == null;
    final sistema = piezas ? _sistemaPiezas : _sistema;
    final entrada = piezas ? _entradaPiezas(_EnPiezas._pasoPiezas(paso), sitio) : _entrada(paso, maxTokens: sitio);
    vigilante.empieza(_papel);
    medidor.empieza();
    alDelegar?.call(_papel, vigilante.gasto[_papel]!);
    final r = await varios!(sistema, entrada, temperaturas,
        gramatica: piezas ? _gramaticaPiezas : _gramatica(destino, solo), maxTokens: sitio);
    if (r.isNotEmpty) vigilante.responde(r.first.texto);
    return r;
  }

  Future<({int cambios, String notas, String? fin})> _aplicarPiezas(String salida, {required bool cortada}) async {
    final r = _leerPiezas(salida);
    if (r.causa.isNotEmpty) log('Causa · ${ProjectTeam.clip(r.causa, 300)}');
    _cortadas = cortada ? _cortadas + 1 : 0;
    var cambios = 0;
    final notas = <String>[
      if (cortada) 'Tu respuesta era demasiado larga y se cortó: cambia menos líneas.'
      else if (r.error.isNotEmpty) r.error
      else if (r.acciones.isEmpty) 'Tu respuesta no traía ninguna línea cambiada.'
    ];
    for (final a in r.acciones) {
      if (stopped()) break;
      final ruta = a['file'] as String;
      _motivo = '';
      final x = await _files.execute(a, _revision);
      if (x.startsWith('Cambio aplicado')) {
        cambios++;
        log('Archivo · modificado $ruta');
      } else {
        final igual = a['content'] == _files.contents(ruta);
        log('Sin aplicar · $ruta · ${igual ? 'las líneas están igual que antes' : _motivo.isEmpty ? x : _motivo}');
        notas.add(igual ? 'Has escrito las mismas líneas que ya había. Escríbelas cambiadas, o cambia otras.'
            : 'No se aplicó el cambio en $ruta: ${_motivo.isEmpty ? ProjectTeam.clip(x, 300) : _motivo}.');
      }
    }
    _estancado = cambios > 0 ? 0 : _estancado + 1;
    return (cambios: cambios, notas: notas.join('\n'), fin: null);
  }

  /// Aplica a la copia de trabajo las acciones que trae [salida].
  Future<({int cambios, String notas, String? fin})> _aplicar(String salida,
      {required bool cortada, String? destino, bool solo = false}) async {
    if (_porPiezas && destino == null) return _aplicarPiezas(salida, cortada: cortada);
    var acciones = AccionModelo.leerTodas(salida);
    var suelto = destino == null ? null : AccionModelo.bloque(salida);
    if (suelto != null && AccionModelo.esOrden(suelto)) suelto = null;
    String? cortado;
    if (cortada && AccionModelo.incompleta(salida)) {
      _cortadas++;
      (acciones, cortado) = AccionModelo.enteras(acciones);
      cortado ??= destino ?? '';
      log('La respuesta no cabía y se cortó${cortado.isEmpty ? '' : ' en $cortado'}.');
    } else {
      _cortadas = 0;
    }
    final aviso = cortado == null ? '' : _noCupo(cortado);
    if (acciones.isEmpty && cortado != null) {
      _estancado++;
      return (cambios: 0, notas: aviso, fin: null);
    }
    if (suelto != null && acciones.isEmpty) {
      acciones = [
        {'tool': 'write', 'file': destino, 'content': suelto}
      ];
    }
    if (acciones.isEmpty) {
      _estancado++;
      log('Respuesta sin acciones válidas.');
      return (
        cambios: 0,
        notas: solo
            ? 'Tu respuesta no traía el código. Escribe solo un bloque ``` con el contenido de $destino, '
                'sin ninguna línea {"tool":…}.\n'
            : 'Tu respuesta no contenía ninguna acción válida. Usa el formato '
                '{"tool":"write","file":"ruta"} seguido de un bloque ``` con el archivo completo.',
        fin: null
      );
    }
    var cambios = 0;
    String? fin;
    final notas = <String>[if (aviso.isNotEmpty) aviso];
    for (final a in acciones) {
      if (stopped()) break;
      if (a['final'] is String) {
        fin = a['final'] as String;
        continue;
      }
      final tool = a['tool'], archivo = a['file'];
      if (tool == 'mcp') {
        final r = await _llamarExterna(a);
        log('Herramienta · ${a['name']}');
        notas.add('${a['name']} →\n${ProjectTeam.clip(r, 2000)}');
        continue;
      }
      if (!const {'write', 'replace', 'batch', 'read', 'search', 'refs', 'map', 'list',
          'delete', 'move', 'patch'}.contains(tool)) {
        notas.add('Herramienta no disponible: $tool');
        continue;
      }
      _motivo = '';
      // Antes de injertar o restaurar una cabecera, descartar la salida
      // contaminada completa. El workspace comprueba también el resultado.
      if (tool == 'write' && archivo is String && a['content'] is String &&
          CodeWorkspace.contieneRegistro(archivo,
              _files.names.contains(archivo) ? _files.contents(archivo) : '', a['content'] as String)) {
        final accion = AccionModelo.esOrden(a['content'] as String);
        log(accion ? 'Rechazado · el contenido de $archivo sería una acción JSON.'
            : 'Rechazado · $archivo contiene texto del registro del agente.');
        notas.add('Corrige $archivo con replace. Incluye solo código fuente.');
        continue;
      }
      if (tool == 'write' && archivo is String && _files.names.contains(archivo) &&
          a['content'] is String) {
        a['content'] = ContratoCode.minimo(
            archivo, _files.contents(archivo), a['content'] as String, _objetivo);
      }
      if (_yaQuitado(archivo) && (tool == 'write' || tool == 'replace' || tool == 'batch' || tool == 'patch')) {
        log('Rechazado · $archivo ya no existe, como pide el encargo.');
        notas.add('$archivo ya está quitado, como pide la tarea: no lo vuelvas a crear.');
        continue;
      }
      _injertar(a);
      _conCabecera(a);
      final deArchivo = tool == 'delete' || tool == 'move';
      final r = await _files.execute(a, deArchivo
          ? (ruta, _, __) => _revisionArchivo(ruta, borrar: tool == 'delete')
          : _revision);
      final aplicado = r.startsWith('Cambio aplicado');
      if (aplicado) cambios++;
      final que = archivo ?? a['query'] ?? '';
      log(aplicado
          ? deArchivo ? 'Archivo · ${r.substring(16)}' : 'Archivo · ${_files.created.contains(archivo) ? 'creado' : 'modificado'} $que'
          : const {'read', 'search', 'refs', 'map', 'list'}.contains(tool)
              ? 'Consulta · $tool $que'
              : 'Sin aplicar · $tool $que · ${_motivo.isEmpty ? r : _motivo}');
      if (!aplicado) {
        final corto = ProjectTeam.clip(r, _files.letrasLectura);
        if (tool == 'write' && _motivo.isEmpty) {
          notas.add('No se pudo escribir $que. $corto');
          continue;
        }
        notas.add(_motivo.isNotEmpty
            ? 'No se aplicó $tool en $que: $_motivo.'
            : tool == 'replace'
                ? 'No se aplicó replace en $que. $corto\nEl primer bloque debe copiar líneas '
                    'que existan tal cual y una sola vez, y el segundo ser distinto.'
                : '$tool $que →\n$corto');
      }
    }
    _estancado = cambios > 0 ? 0 : _estancado + 1;
    return (cambios: cambios, notas: notas.join('\n'), fin: fin);
  }

  /// Código que usan las pruebas que fallan y que el modelo no ha tocado, lo
  /// más cercano a la prueba primero. Un modelo pequeño corrige un archivo y no
  /// ve que el error que queda está en otro.
  List<String> _sinTocar(String salida) {
    final g = _files.graph;
    var cola = [
      for (final n in _files.names)
        if (Proteccion.esPrueba(n) && salida.contains(n)) n
    ];
    if (cola.isEmpty) cola = _files.names.where(Proteccion.esPrueba).toList();
    final vistos = cola.toSet();
    final out = <String>[];
    while (cola.isNotEmpty && out.length < 8) {
      cola = [
        for (final n in cola)
          for (final d in g.usa(n))
            if (vistos.add(d)) d
      ];
      out.addAll(cola.where((n) =>
          _puede(n) &&
          !Proteccion.esPrueba(n) &&
          !_files.modified.contains(n)));
    }
    if (out.isEmpty) {
      out.addAll(_rutas.where((n) =>
          _files.names.contains(n) &&
          _puede(n) &&
          !Proteccion.esPrueba(n) &&
          !_files.modified.contains(n)));
    }
    return out;
  }

  /// Falla alguna prueba creada en esta tarea y ninguna de las del proyecto.
  bool _soloFallanNuevas(String salida) {
    final fallos = [
      for (final l in salida.split('\n'))
        if (RegExp(r'not ok|FAIL|\[E\]|failed').hasMatch(l)) l
    ];
    bool cita(Iterable<String> ns) =>
        ns.any((n) => fallos.any((l) => l.contains(n)));
    return cita(_files.created.where(Proteccion.esPrueba)) &&
        !cita(_files.names.where((n) =>
            Proteccion.esPrueba(n) && !_files.created.contains(n)));
  }

  static final _esperado = RegExp(
      r'expected (.+?), got (.+)|AssertionError: (.+?) != (.+)|Expected: (.+)\n\s*Actual: (.+)|esperado (.+?), obtenido (.+)');
  static final _citado = RegExp(r'''(["'`])((?:(?!\1)[^\n])+)\1''');

  /// Si el valor que espera la prueba lo da el propio encargo, manda el encargo:
  /// quien se equivoca es el código, aunque la prueba la haya escrito el modelo.
  (String, String)? _segunElEncargo(String salida) {
    String limpia(String s) => s.trim().replaceAll(RegExp(r'''^["'`]+|["'`]+$'''), '');
    final dichos = {
      for (final m in _citado.allMatches(_objetivo)) m[2]!,
      for (final c in Casos.delEncargo(_objetivo)) limpia(c.da),
    };
    if (dichos.isEmpty) return null;
    for (final m in _esperado.allMatches(salida)) {
      final (quiere, da) = m[1] != null
          ? (m[1]!, m[2]!)
          : m[3] != null
              ? (m[4]!, m[3]!) // unittest: primero lo que da el código
              : m[5] != null
                  ? (m[5]!, m[6]!)
                  : (m[7]!, m[8]!);
      if (dichos.contains(limpia(quiere)) && !dichos.contains(limpia(da))) return (limpia(quiere), limpia(da));
    }
    return null;
  }

  List<String> get _pruebasDelAgente => [
        for (final n in _files.created)
          if (Proteccion.esPrueba(n) && !_files.dePersona.contains(n)) n
      ];

  /// Quita las pruebas que creó el modelo, para que las escriba de nuevo.
  void _tirarPruebas() {
    for (final n in _pruebasDelAgente) {
      _files.discard(n);
      log('Archivo · descartado $n: no se puede ejecutar.');
    }
  }

  /// Al reescribir un archivo entero, un modelo pequeño suele comerse la
  /// licencia del principio. No es suya: se vuelve a poner.
  void _conCabecera(Map<String, dynamic> a) {
    final ruta = a['file'], nuevo = a['content'];
    if (a['tool'] != 'write' || ruta is! String || nuevo is! String ||
        !_files.names.contains(ruta) || _pideQuitar.hasMatch(_objetivo)) {
      return;
    }
    if (_doc.hasMatch(ruta)) return; // en Markdown, # es un título
    final vieja = _cabeceraRe.firstMatch(_files.contents(ruta))![0]!;
    if (vieja.trim().isEmpty ||
        nuevo.trimLeft().startsWith(vieja.split('\n').first.trim())) {
      return;
    }
    final tiene = _cabeceraRe.firstMatch(nuevo)![0]!.trim().isNotEmpty;
    if (tiene) return; // la ha cambiado a propósito: que se vea en el diff
    a['content'] = '$vieja${nuevo.trimLeft()}';
    log('Se conserva la cabecera de $ruta.');
  }

  /// Cuántas veces el código colocó en su sitio una función suelta.
  int injertos = 0;

  /// Veces que se deshizo un intento del modelo por romper las pruebas.
  int restauraciones = 0;

  /// Un `write` que solo trae algunas funciones del archivo se coloca en él.
  void _injertar(Map<String, dynamic> a) {
    final ruta = a['file'], nuevo = a['content'];
    if (a['tool'] != 'write' || ruta is! String || nuevo is! String ||
        !_files.names.contains(ruta) || _pideQuitar.hasMatch(_objetivo)) {
      return;
    }
    final actual = _files.contents(ruta);
    if (_definiciones(actual).difference(_definiciones(nuevo)).isEmpty) return;
    final r = Injerto.aplicar(actual, nuevo, python: ruta.endsWith('.py'));
    if (r == null) return;
    a['content'] = r;
    injertos++;
    log('Colocado en su sitio · el modelo escribió solo una parte de $ruta');
  }

  Future<TestResult> _probar() async {
    if (_files.conCambios) log('Ejecutando las pruebas…');
    final r = switch (_sabido) {
      (final parche, final t) when parche == repo.parche() => t,
      _ => await repo.test(),
    };
    _sabido = null;
    log('${r.passed ? 'PRUEBAS OK' : 'PRUEBAS FALLIDAS'}'
        '${_cambiados.isEmpty ? ' · antes de cambiar nada' : ''}\n${r.output}');
    if (stopped()) return r;
    // Las pruebas pasan: falta saber si lo cambiado que ellas no tocan compila.
    final c = r.passed ? await _comprobar() : null;
    final fin = c == null || c.passed ? r : c;
    final ahora = _copia();
    if (_cambiados.isNotEmpty && !_noCarga.hasMatch(fin.output)) _apuntar(ahora, _cuantosFallan(fin.output));
    if (fin.passed) {
      vigilante.guarda('pasa las pruebas', ahora, 2);
      _aprender(ahora);
    } else {
      vigilante.falla(ahora);
      _fallaba = (fin.output, ahora);
      if (ahora.keys.every(Proteccion.esPrueba)) _delProyecto = fin.output;
    }
    return fin;
  }

  /// Resultado que acaba de dar el concurso con exactamente este parche.
  (String, TestResult)? _sabido;

  (String, Foto)? _fallaba;

  /// El fallo que ya estaba antes de tocar el código.
  String? _delProyecto;

  /// De lo cambiado que se pudo ejecutar, lo que menos falla. Si empatan, lo último.
  Foto? _queCarga;
  int _queCargaFalla = 0;

  /// Con otras pruebas la cuenta no se puede comparar: vale lo último.
  void _apuntar(Foto f, int fallos) {
    Set<String> pruebas(Foto x) => {for (final n in x.keys) if (Proteccion.esPrueba(n)) n};
    final m = _queCarga;
    if (m != null && fallos > _queCargaFalla) {
      final a = pruebas(m), b = pruebas(f);
      if (a.length == b.length && a.containsAll(b)) return;
    }
    _queCarga = f;
    _queCargaFalla = fallos;
  }

  static int _cuantosFallan(String salida) =>
      RegExp(r'^\s*(?:not ok|FAIL|--- FAIL|ERROR)\b|\[E\]', multiLine: true).allMatches(salida).length;

  /// Antes fallaba, se cambió esto y ahora pasa todo: se recuerda el arreglo. Lo que ha
  /// roto el propio agente y luego deshace no cuenta: no es un error del proyecto.
  void _aprender(Foto ahora) {
    final f = _delProyecto;
    _fallaba = _delProyecto = null;
    if (f == null || !conMemoria) return;
    for (final e in ahora.entries) {
      final antes = repo.original(e.key);
      if (Proteccion.esPrueba(e.key) || e.value == null || antes == e.value || antes.isEmpty) continue;
      _memoria.aprende(f, e.key, Parche.unificado({e.key: (antes, e.value)}));
      return;
    }
  }

  /// Cómo se arregló la otra vez este mismo error, si se sabe.
  String _yaVisto(String salida) {
    final e = conMemoria ? _memoria.conocido(salida) : null;
    if (e == null) return '';
    log('Memoria · este error ya se arregló antes en ${e.archivo}.');
    return 'En este proyecto un error igual se arregló así (${e.archivo}):\n${e.arreglo}\n\n';
  }

  bool _comprobado = false;

  /// Analizador o compilador del lenguaje. Solo falla por errores que ha
  /// introducido el cambio.
  Future<TestResult?> _comprobar() async {
    if (!repo.puedeComprobar || !_files.conCambios) return null;
    final c = await repo.comprobar();
    if (c == null || stopped()) return null;
    _comprobado = true;
    if (c.passed) {
      vigilante.guarda('compila', _copia(), 1);
      log('Comprobación · sin errores nuevos.');
      return c;
    }
    log('Comprobación · errores nuevos\n${c.output}');
    return (passed: false, output: 'El analizador da errores que antes no estaban:\n${c.output}');
  }

  /// Si la persona ha dicho en qué archivo van las pruebas, es ese.
  String rutaPrueba() => _obra?.rutaPrueba ??
      _files.autorizados.where((n) => Proteccion.esSuite(n) && _files.names.contains(n)).firstOrNull ??
      _ejemploPrueba();

  /// Lo que el modelo ha cambiado en archivos que ya existían.
  String _cambiosHechos() {
    final d = repo.parche(_files.modified.where((n) => !_files.created.contains(n)));
    return d.isEmpty ? '' : 'Esto es lo que has cambiado hasta ahora:\n${ProjectTeam.clip(d, 1600)}\n\n';
  }

  /// Datos (`c.ciudad`) que usaban las líneas quitadas y ya no usa el archivo.
  /// Si ninguna prueba los cubre, el cambio pasa y el programa ha perdido algo.
  Map<String, List<String>> _datosPerdidos() {
    if (_pideQuitar.hasMatch(_objetivo)) return const {};
    final re = RegExp(r'\w\.([A-Za-z_]\w*)\b(?!\s*\()');
    final out = <String, List<String>>{};
    for (final n in _files.modified) {
      if (_files.created.contains(n) || !n.contains('.')) continue;
      if (RegExp(r'\.(md|txt|json|ya?ml|toml|html|css)$').hasMatch(n)) continue;
      final ahora = _files.contents(n);
      final fs = Parche.fragmentos(repo.original(n), ahora);
      Set<String> usa(Iterable<String> l) => {
            for (final x in l)
              if (!RegExp(r'^\s*(//|#|\*|import |from |use |const .*require)').hasMatch(x))
                for (final m in re.allMatches(x)) m[1]!
          };
      final nuevas = fs.expand((f) => f.anadidas).join('\n');
      final faltan = [
        for (final d in usa(fs.expand((f) => f.quitadas)))
          if (!RegExp('\\b${RegExp.escape(d)}\\b').hasMatch(nuevas)) d
      ];
      // `Fin` sigue en el archivo, pero Solapa ya no mira el de `b`.
      for (final MapEntry(key: f, value: datos) in _lecturasPerdidas(n).entries) {
        faltan.addAll([
          for (final d in datos)
            if (!faltan.contains(d.split('.').last)) '$d en $f'
        ]);
      }
      if (faltan.isNotEmpty) out[n] = faltan;
    }
    return out;
  }

  Map<String, List<String>> _lecturasPerdidas(String n) =>
      Lecturas.perdidas(repo.original(n), _files.contents(n), n);

  /// Llamadas que estaban en las líneas quitadas y no aparecen en las nuevas.
  /// Es lo que un modelo pequeño no ve al comparar su cambio: p. ej. sustituir
  /// `includes` por `===` al reescribir la condición.
  String _llamadasPerdidas() {
    final re = RegExp(r'\b([A-Za-z_]\w*)\s*\(');
    final out = <String>[];
    for (final n in _files.modified) {
      if (_files.created.contains(n)) continue;
      final fs = Parche.fragmentos(repo.original(n), _files.contents(n));
      Set<String> usa(Iterable<String> l) =>
          {for (final x in l) for (final m in re.allMatches(x)) if (!_palabraClave.hasMatch(m[1]!)) m[1]!};
      final faltan = usa(fs.expand((f) => f.quitadas))
          .difference(usa(fs.expand((f) => f.anadidas)));
      if (faltan.isNotEmpty) {
        final l = faltan.map((f) => '$f()').join(', ');
        out.add('En $n las líneas originales llamaban a $l y las tuyas no. '
            'Vuelve a llamar a $l en las líneas nuevas.');
      }
    }
    return out.isEmpty ? '' : '${out.join('\n')}\n';
  }

  bool _rompeOriginales(String salida, String falloInicial) =>
      ContratoCode.regresion(falloInicial, salida, {
        for (final n in _files.names)
          if (Proteccion.esPrueba(n) && !_files.created.contains(n) &&
              !(_files.autorizados.contains(n) && _files.modified.contains(n))) n,
      });

  Foto _copia() => _files.foto();

  void _restaurar(Foto copia) {
    restauraciones++;
    _files.volver(copia, repo.original);
  }
}
