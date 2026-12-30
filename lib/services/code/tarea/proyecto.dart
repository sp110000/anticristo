// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/tarea/proyecto.dart
//
// Proyectos desde cero: archivo a archivo, con el compilador y casos sacados del
// encargo como juez.
part of '../tarea_code.dart';

const _rutaHumo = 'test/app_test.dart';

final _sinNombre = RegExp(
    r'ReferenceError|NameError|ImportError|ModuleNotFoundError|Cannot find module|No se encontró|Class "[^"]+" not found|No such file or directory|undefined:|LoadError|NoMethodError|Call to undefined');

String _lenguajeCasos(Obra o) => o.esFlutter ? 'flutter' : o.extension;

final _adorno = RegExp(r'''["'`\s;]|(\.0+$)''');

mixin _ProyectoNuevo on _Edicion {
  /// App de registros: el modelo solo decide qué se guarda. La app y sus pruebas
  /// las escribe el código, así que las pruebas sí son independientes de él.
  Future<ResultadoTarea?> _appDatos() async {
    AppDatos? d;
    var pega = '';
    for (var i = 0; i < 3 && !stopped(); i++) {
      final x = AppDatos.leer(await _generar(
          _como(Papel.arquitecto, 'Eres un arquitecto de software. Decides qué datos guarda una aplicación. Respondes solo con el diseño.'),
          'Encargo: $_objetivo\n\nDiseña los datos que guarda. Incluye todos los que nombra el encargo y '
          'los imprescindibles para que sirva. ${pega.isEmpty ? '' : '$pega\n'}\n${AppDatos.formato}',
          AppDatos.gramatica, maxTokens: 700, temperatura: i == 0 ? null : .2 + i * .2), _objetivo);
      if (x == null) {
        if (guiado == null) break; // sin gramática no va a acertar el formato
        continue;
      }
      final falta = x.faltan(_objetivo);
      if (d == null || falta.length < d.faltan(_objetivo).length) d = x;
      if (falta.isEmpty) break;
      pega = 'No olvides: ${falta.join(', ')}.';
      log('Arquitecto · faltan ${falta.join(', ')}.');
    }
    if (stopped()) return const ResultadoTarea(false, 'Cancelado');
    if (d == null) return null;
    log('Arquitecto · ${d.resumen}');
    for (final n in _files.names.toList()) {
      _files.discard(n);
    }
    d.archivos().forEach(_files.create);
    log('Programador · ${_files.created.length} archivos');
    final faltan = d.faltan(_objetivo);
    final evidencia = <String>[];
    var ok = false;
    if (repo.canTest) {
      final a = await _comprobar();
      final t = a?.passed ?? true ? await repo.test() : null;
      if (t != null) log('Verificador · ${t.passed ? 'PRUEBAS OK' : 'PRUEBAS FALLIDAS'}\n${ProjectTeam.clip(t.output, 1500)}');
      final c = (t?.passed ?? false) && !stopped() ? await _compilarApp() : null;
      ok = (t?.passed ?? false) && (c?.passed ?? false);
      evidencia.addAll([
        a == null ? 'Sin analizar.' : a.passed ? 'El analizador de Dart no ve errores.' : ProjectTeam.clip(a.output, 600),
        if (t != null) t.passed ? 'Pasan las pruebas de guardar, cambiar, borrar, buscar${d.pdf ? ', el PDF' : ''} y de uso de las pantallas.'
            : 'Las pruebas no pasan:\n${ProjectTeam.clip(t.output, 600)}',
        if (c != null) c.passed ? 'La app compila entera (web).' : 'La app no compila:\n${ProjectTeam.clip(c.output, 600)}',
      ]);
    } else {
      evidencia.add('Aquí no hay Flutter para compilarla y probarla. En un equipo que lo tenga: '
          '«flutter pub get», «flutter test» y «flutter run -d chrome».');
    }
    if (stopped()) return const ResultadoTarea(false, 'Cancelado');
    if (faltan.isNotEmpty) evidencia.add('No he incluido, y lo nombras: ${faltan.join(', ')}.');
    return ResultadoTarea(ok && faltan.isEmpty, 'He creado «${d.titulo}», una app de Flutter que guarda los datos en el equipo.\n${d.resumen}',
        duda: ok && faltan.isNotEmpty, plan: d.resumen, evidencia: evidencia);
  }

  Future<TestResult?> _compilarApp() async {
    log('Verificador · compilando la app entera…');
    final c = await repo.compilar();
    if (c != null) log('Verificador · ${c.passed ? 'compila' : 'NO compila\n${ProjectTeam.clip(c.output, 1500)}'}');
    return c;
  }

  /// La app arranca, cabe en un móvil y en un escritorio, y ningún botón la
  /// rompe. No la escribe el modelo.
  Future<String?> _humo(String main) async {
    final app = RegExp(r'runApp\(\s*(?:const\s+)?(\w+)\(').firstMatch(main)?[1];
    if (app == null) return 'lib/main.dart: main() tiene que llamar a runApp(const MiApp())';
    if (!repo.puedeProbar) return null;
    final t = '''
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/main.dart';

void main() {
  for (final tamano in const [Size(360, 640), Size(1280, 800)]) {
    testWidgets('arranca y sus botones responden en \${tamano.width.toInt()} px', (tester) async {
      tester.view
        ..physicalSize = tamano
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget($app());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(find.byType(Text), findsWidgets);
      final botones = find.byWidgetPredicate((w) => w is ButtonStyleButton || w is IconButton || w is FloatingActionButton);
      for (var i = 0; i < 40 && i < botones.evaluate().length; i++) {
        await tester.tap(botones.at(i), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
      }
    });
  }
}
''';
    _files.names.contains(_rutaHumo) ? _files.updateCopy(_rutaHumo, t, '') : _files.create(_rutaHumo, t);
    final r = await repo.probarCon({for (final n in _files.names) if (n == _rutaHumo || !Proteccion.esPrueba(n)) n: _files.contents(n)});
    log('Verificador · la app ${r.passed ? 'arranca y sus botones responden' : 'falla al usarla\n${ProjectTeam.clip(r.output, 900)}'}');
    return r.passed ? null : 'Al abrir la app o pulsar sus botones:\n${ProjectTeam.clip(r.output, 900)}';
  }

  /// Proyecto nuevo: el código pone uno que funciona y el modelo adapta un solo
  /// archivo. Si no le sale, queda la plantilla, no un archivo roto.
  Future<ResultadoTarea> _desdePlantilla(Plantilla p) async {
    for (final n in _files.names.toList()) {
      _files.discard(n);
    }
    p.archivos.forEach(_files.create);
    log('Proyecto de ${p.nombre} · ${p.archivos.keys.join(', ')}');
    var hecho = !Plantilla.conDetalle(_objetivo);
    final pedido = !hecho;
    for (var i = 0; i < 3 && !hecho; i++) {
      final base = p.archivos[p.entrada]!;
      final sale = await _generar(
          'Eres un programador. Respondes solo con un bloque ```${p.lenguaje} que contiene el '
          'archivo completo, sin explicaciones y sin partes omitidas.',
          'Este ${p.entrada} funciona:\n```${p.lenguaje}\n$base```\n\n'
          'Reescríbelo entero para que sea esto: $_objetivo\n'
          'Un solo archivo, corto, sin bibliotecas externas. Textos en español.', null,
          maxTokens: math.min(2400, policy.tokens - (base.length + 700) ~/ 3),
          temperatura: i == 0 ? null : .2 + i * .2);
      if (stopped()) return const ResultadoTarea(false, 'Cancelado');
      final t = AccionModelo.bloque(sale);
      if (t == null || !p.valido(t) || _omision.hasMatch(t) || t.trim() == base.trim()) {
        log('El archivo salió incompleto. ${i < 2 ? 'Otro intento.' : 'Se deja la plantilla.'}');
        continue;
      }
      _files.updateCopy(p.entrada, t, '');
      log('Archivo · modificado ${p.entrada}');
      hecho = true;
    }
    return ResultadoTarea(false,
        !hecho
            ? 'He creado un proyecto de ${p.nombre} que funciona, pero este modelo no consiguió '
                'adaptarlo a lo que pides. Prueba con un modelo mayor o pide un cambio pequeño.'
            : pedido
                ? 'He creado un proyecto de ${p.nombre} y lo he adaptado a tu encargo.'
                : 'He creado un proyecto de ${p.nombre} con una app de ejemplo. Dime qué quieres que haga.',
        evidencia: [p.uso, if (hecho && pedido) 'Está sin comprobar: revisa que hace lo que pediste.']);
  }

  /// Levanta el proyecto archivo a archivo. Cada uno se comprueba con el
  /// compilador de su lenguaje antes de escribir el siguiente, que lo ve ya bueno.
  Future<String> _construir(Obra o) async {
    for (final n in _files.names.where(_files.created.contains).toList()) {
      _files.discard(n);
    }
    o.configuracion.forEach((n, t) {
      if (!_files.names.contains(n)) _files.create(n, t);
    });
    var piezas = [
      for (final r in Obra.rutas(_objetivo))
        if (!Proteccion.esPrueba(r)) (r, '')
    ];
    if (piezas.isEmpty && o.maximo > 1 && policy.tokens >= 4096) {
      piezas = o.leer(await _generar(
          _como(Papel.arquitecto, 'Eres un arquitecto de software. Respondes solo con la lista.'),
          'Encargo: $_aclarado\n\nReparte el código en ${o.nombre} en los menos archivos posibles, '
          'de 1 a ${o.maximo}. Uno solo si es corto. Una línea por archivo, primero los que no '
          'dependen de otros, con este formato:\nnombre.${o.extension}: qué funciones o clases tiene\n'
          'Sin pruebas ni configuración.',
          GramaticaCode.archivos(o.extension, max: o.maximo), maxTokens: 260));
    }
    if (o.esFlutter) {
      final logica = piezas.where((x) => x.$1 != o.principal).toList();
      piezas = [
        if (logica.isEmpty) ('lib/logica.dart', 'los cálculos y las reglas de la app en funciones o clases') else ...logica,
        (o.principal, 'la interfaz: void main() => runApp(const MiApp()), la clase MiApp y las pantallas, que usan los otros archivos'),
      ];
    }
    if (piezas.isEmpty) piezas = [(o.principal, '')];
    final plan = piezas.map((p) => p.$2.isEmpty ? p.$1 : '${p.$1}: ${p.$2}').join('\n');
    log('Plan · Proyecto de ${o.nombre}\n$plan');
    for (final (ruta, papel) in piezas) {
      if (stopped()) break;
      await _pieza(o, ruta, papel, plan);
      // Sobre un archivo que no compila no se puede seguir construyendo.
      if (_rotos.isNotEmpty) break;
    }
    return plan;
  }

  /// Comprueba y aplica los arreglos que da el propio compilador.
  Future<TestResult?> _compilar(String ruta) async {
    var c = await _comprobar();
    for (var i = 0; i < 3 && c != null && !c.passed && !stopped(); i++) {
      final r = ArregloCompilador.aplicar(ruta, _files.contents(ruta), c.output);
      if (r == null) break;
      _files.updateCopy(ruta, r, repo.original(ruta));
      log('Arreglo del compilador, sin modelo · $ruta');
      c = await _comprobar();
    }
    return c;
  }

  Future<String?> _escribirPrueba(Obra o, String error, double? temperatura) async {
    final ruta = o.rutaPrueba;
    final codigo = [
      for (final n in _files.created)
        if (n != ruta && Obra.esCodigo(n) && !o.configuracion.containsKey(n)) '=== $n\n${ProjectTeam.clip(_files.contents(n), 3500)}'
    ].join('\n');
    var t = AccionModelo.bloque(await _generar(
        'Eres un programador experto en ${o.nombre} que escribe pruebas. Respondes solo con un '
        'bloque ``` que contiene el archivo completo, sin explicaciones.',
        '$codigo\n\nEncargo: $_aclarado\n\n${error.isEmpty ? '' : 'Tu prueba anterior no servía:\n'
            '${ProjectTeam.clip(error, 500)}\n\n'}'
        'Escribe el archivo de pruebas $ruta. ${o.pista} ${_comoProbar(ruta)}'
        'Entre 2 y 4 casos cortos, uno por cada cosa que pide el encargo. '
        'Calcula a mano cada valor esperado a partir del encargo, no del código.',
        GramaticaCode.codigo, maxTokens: 900, temperatura: temperatura));
    if (t == null) return null;
    if (o.extension == 'go') {
      // «package x_test» no ve lo que el código no exporta ni lo importa solo.
      final paquete = _files.created.where((n) => n.endsWith('.go') && n != ruta)
          .map((n) => RegExp(r'^package \w+', multiLine: true).stringMatch(_files.contents(n))).firstOrNull;
      if (paquete != null) t = t.replaceFirst(RegExp(r'^package \w+', multiLine: true), paquete);
    }
    if (o.extension == 'js') {
      final usa = {
        for (final m in RegExp(r'^\s*(describe|it|test)\(', multiLine: true).allMatches(t)) m[1]!
      }.where((f) => !RegExp('(const|let|var|import)\\b[^;\\n]*\\b$f\\b').hasMatch(t!));
      if (usa.isNotEmpty) t = "const { ${usa.join(', ')} } = require('node:test');\n$t";
    }
    return t;
  }

  /// Casos del proyecto nuevo que cumple la versión elegida y los que no.
  List<Caso> _cumplidos = const [], _incumplidos = const [];

  Map<String, String> _codigoNuevo(Obra o) => {
    for (final n in _files.created)
      if (!Proteccion.esPrueba(n) && Obra.esCodigo(n) && !o.configuracion.containsKey(n) &&
          !(o.esFlutter && n == o.principal)) n: _files.contents(n)
  };

  /// Verificador: escribe casos mirando el encargo, nunca el código. Solo se le
  /// enseña cómo se llama cada cosa.
  Future<List<Caso>> _pedirCasos(Obra o) async {
    final firmas = _codigoNuevo(o).entries
        .map((e) => '=== ${e.key}\n${Casos.firmas(o.extension, e.value)}').join('\n');
    final out = Casos.delEncargo(_objetivo);
    for (var i = 0; i < 2 && !stopped(); i++) {
      out.addAll(Casos.leer(await _generar(
          _como(Papel.verificador, 'Eres quien comprueba un programa en ${o.nombre} que no has escrito. Respondes solo con casos.'),
          'Encargo: $_aclarado\n\nEl programa ya está escrito y se usa así:\n$firmas\n\n'
          '${i == 0 ? 'Escribe de 3 a 5 casos, uno por cada cosa que pide el encargo.' : 'Escribe de 3 a 5 casos '
              'con los límites y las entradas raras: vacías, justo en el borde, no válidas.'} '
          'Cada caso empieza de cero y crea lo que necesita. '
          'Calcula cada valor a partir del encargo, con números fáciles.\n${Casos.formato}',
          Casos.gramatica, maxTokens: 620, temperatura: i == 0 ? null : .4)));
    }
    return Casos.conReglas(Casos.unir(out).take(8).toList(), _lenguajeCasos(o), _objetivo);
  }

  /// Qué casos fallan; `null` si no se pueden ni ejecutar.
  Future<Set<int>?> _pasar(Obra o, List<Caso> casos) async {
    final t = Casos.archivo(_lenguajeCasos(o), casos, _codigoNuevo(o));
    if (t == null) return null;
    _files.names.contains(o.rutaPrueba)
        ? _files.updateCopy(o.rutaPrueba, t, '')
        : _files.create(o.rutaPrueba, t);
    final r = await repo.probarCon({
      for (final n in _files.names) if (n == o.rutaPrueba || !Proteccion.esPrueba(n)) n: _files.contents(n)
    });
    if (r.passed) return const {};
    _salidaCasos = r.output;
    return Casos.fallan(r.output, casos.length);
  }

  String _salidaCasos = '';

  /// Quita los casos que ni compilan ni se ejecutan: están mal escritos.
  Future<List<Caso>> _ejecutables(Obra o, List<Caso> casos) async {
    if (await _pasar(o, casos) != null) return casos;
    final out = <Caso>[];
    for (final c in casos) {
      if (stopped()) return out;
      if (await _pasar(o, [c]) != null) out.add(c);
    }
    return out;
  }

  /// Comprueba el proyecto nuevo con casos sacados del encargo. Si algo falla,
  /// compiten varias versiones del código y un árbitro que no ve ni el valor
  /// obtenido ni el esperado dice qué debe dar. Devuelve `false` si en este
  /// lenguaje no se puede.
  Future<bool> _verificarObra(Obra o) async {
    if (!Casos.admite(o.extension)) return false;
    final propuestos = await _pedirCasos(o);
    if (propuestos.isEmpty || stopped()) return false;
    final casos = await _ejecutables(o, propuestos);
    log('Verificador · ${casos.length} casos del encargo'
        '${casos.length < propuestos.length ? ', ${propuestos.length - casos.length} mal escritos' : ''}\n'
        '${casos.map((c) => '· ${c.texto.replaceAll('\n', '; ')}').join('\n')}');
    if (casos.isEmpty) {
      if (_files.created.contains(o.rutaPrueba)) _files.discard(o.rutaPrueba);
      return false;
    }
    final piezas = _codigoNuevo(o).keys.toList();
    final versiones = <(Map<String, String>, Set<int>)>[];
    Future<Set<int>> puntuar() async {
      final f = await _pasar(o, casos) ?? {for (var i = 0; i < casos.length; i++) i};
      _files.discard(o.rutaPrueba);
      versiones.add((_copia(), f));
      log('Verificador · versión ${versiones.length}: cumple ${casos.length - f.length} de ${casos.length}');
      return f;
    }

    var falla = await puntuar();
    // Otra versión se escribe sin ver la primera: si repitiera el fallo por
    // haberla leído, su voto no valdría nada.
    for (var i = 0; i < 2 && falla.isNotEmpty && piezas.length == 1 && !stopped(); i++) {
      _files.discard(piezas.single);
      await _pieza(o, piezas.single, '', piezas.single, otra: true);
      final compila = _rotos.isEmpty;
      _rotos.clear();
      if (compila && !stopped()) falla = await puntuar();
    }
    if (stopped()) return true;
    // Gana la que más cumple; a igualdad, la que coincide con más versiones.
    int valor((Map<String, String>, Set<int>) v) => (casos.length - v.$2.length) * 10 +
        versiones.where((x) => x.$2.length == v.$2.length && x.$2.containsAll(v.$2)).length -
        (v.$2.any((i) => casos[i].delEncargo) ? 1000 : 0) - (v.$2.any((i) => casos[i].regla) ? 100 : 0);
    var mejor = versiones.reduce((a, b) => valor(b) > valor(a) ? b : a);
    _restaurar(mejor.$1);
    final fuera = <int>{}, dudosos = <int>{};
    for (var arreglos = 0, vuelta = 0; arreglos < 3 && vuelta < 7 && !stopped(); vuelta++) {
      final i = mejor.$2.where((i) => !fuera.contains(i) && !dudosos.contains(i)).firstOrNull;
      if (i == null) break;
      final c = casos[i];
      if (!c.delEncargo && !c.regla && !await _arbitro(o, c)) {
        log('Árbitro · el caso «${c.titulo}» no se deduce del encargo: se descarta.');
        fuera.add(i);
        continue;
      }
      arreglos++;
      log('Depurador · corrige «${c.titulo}»: ${c.texto.replaceAll('\n', '; ')}');
      final antes = mejor;
      await _corregirObra(o, piezas, c);
      if (stopped()) break;
      final f = await _pasar(o, casos);
      _files.discard(o.rutaPrueba);
      if (f != null && !f.contains(i) && f.difference(antes.$2).isEmpty) {
        mejor = (_copia(), f);
        log('Depurador · corregido.');
      } else {
        _restaurar(antes.$1);
        dudosos.add(i);
      }
    }
    if (stopped()) return true;
    _restaurar(mejor.$1);
    _incumplidos = [for (final i in mejor.$2) if (!fuera.contains(i)) casos[i]];
    _cumplidos = [for (final (i, c) in casos.indexed) if (!mejor.$2.contains(i)) c];
    if (_cumplidos.isEmpty) return true;
    await _pasar(o, _cumplidos);
    if (o.esFlutter && !stopped()) _compilada = await _compilarApp();
    return true;
  }
  TestResult? _compilada;

  /// ¿Debe dar eso según el encargo? Se pregunta sin decir ni lo que dio el
  /// código ni lo que esperaba el caso, y tiene que coincidir con el caso.
  Future<bool> _arbitro(Obra o, Caso c) async {
    final t = await _generar(_como(Papel.revisor, 'Eres un revisor. Calculas a mano lo que debe devolver un programa, paso a paso.'),
        'Encargo: $_aclarado\n\nEn ${o.nombre}:\n${c.usa.map((u) => '$u\n').join()}${c.llama}\n\n'
        'Escribe «paso:» con la cuenta en una línea y debajo «da:» con el valor exacto que devuelve '
        'según el encargo, o ERROR si debe fallar.',
        'root ::= pienso? "paso: " texto "da: " texto\ntexto ::= [^\\n]+ "\\n"\n${GramaticaCode.pienso}',
        maxTokens: 260);
    String n(String s) => s.replaceAll(_adorno, '').toLowerCase();
    final da = RegExp(r'da:\s*(.+)').firstMatch(t)?[1];
    return da != null && (n(da) == n(c.da) || c.esError && RegExp(r'error|lanza|excep', caseSensitive: false).hasMatch(da));
  }

  /// Reescribe los archivos para que cumplan [c]. Se compila cada intento.
  Future<void> _corregirObra(Obra o, List<String> piezas, Caso c) async {
    for (final ruta in piezas.where((p) => !p.endsWith('.h')).take(3)) {
      _papel = Papel.depurador;
      final x = AccionModelo.bloque(await _generar(
          'Eres un programador experto en ${o.nombre}. Respondes solo con un bloque ``` que contiene '
          'el archivo completo, sin explicaciones ni partes omitidas.',
          '=== $ruta\n```\n${_files.contents(ruta)}```\n\nEncargo: $_aclarado\n\n'
          'Este caso falla:\n${c.texto}\n${ProjectTeam.clip(_salidaCasos, 500)}\n\n'
          'Corrige $ruta para que cumpla ese caso y todo lo que pide el encargo. ${o.regla}',
          GramaticaCode.codigo, maxTokens: math.min(2600, policy.tokens * 45 ~/ 100)));
      final t = x == null ? null : Aclaraciones.divisiones(o.extension, _objetivo, x);
      if (t == null || _omision.hasMatch(t) || t == _files.contents(ruta) || stopped()) continue;
      final antes = _files.contents(ruta);
      _files.updateCopy(ruta, t, '');
      final r = await _compilar(ruta);
      if (r != null && !r.passed) _files.updateCopy(ruta, antes, '');
    }
  }

  /// Prueba el proyecto nuevo y decide quién tiene razón si algo falla. La
  /// prueba también la escribe el modelo y se equivoca tanto como el código, así
  /// que se compara con una segunda versión independiente: si las dos fallan la
  /// misma prueba, la que está mal es la prueba.
  Future<void> _piezaPrueba(Obra o) async {
    final ruta = o.rutaPrueba;
    final piezas = [
      for (final n in _files.created) if (Obra.esCodigo(n) && !o.configuracion.containsKey(n)) n
    ];
    final primera = _copia();
    Map<String, String>? segunda;
    var error = '';
    for (var i = 0; i < 4 && !stopped(); i++) {
      final t = await _escribirPrueba(o, error, i == 0 ? null : .2 + i * .2);
      if (t == null || stopped()) continue;
      _files.create(ruta, t);
      log('Archivo · creado $ruta');
      var r = await _probar();
      if (!r.passed) {
        final arreglo = ArregloCompilador.aplicar(ruta, _files.contents(ruta), r.output);
        if (arreglo != null) {
          _files.updateCopy(ruta, arreglo, '');
          r = await _probar();
        }
      }
      if (r.passed || stopped()) return;
      if (_noCarga.hasMatch(r.output) || _sinNombre.hasMatch(r.output)) {
        error = r.output;
        _tirarPruebas();
        continue;
      }
      // Carga y falla: que opine otra versión del código.
      final prueba = _files.contents(ruta);
      if (piezas.length == 1) {
        if (segunda == null) {
          log('La prueba falla. Se escribe otra versión del código para saber cuál se equivoca.');
          _files.discard(ruta);
          _files.discard(piezas.single);
          await _pieza(o, piezas.single, '', piezas.single, otra: true);
          if (_rotos.isEmpty) segunda = _copia();
          _rotos.clear();
        }
        if (stopped()) break;
        if (segunda != null) {
          _restaurar(segunda);
          _files.create(ruta, prueba);
          if ((await _probar()).passed) {
            log('La segunda versión cumple la prueba: se queda.');
            return;
          }
        }
        _restaurar(primera);
        log('Las dos versiones fallan la misma prueba: se descarta la prueba.');
      } else {
        _files.discard(ruta);
      }
      _pruebasDescartadas++;
      error = 'Sus valores esperados no cuadran con el encargo:\n${r.output}';
      if (_pruebasDescartadas >= 2) return;
    }
  }

  int _pruebasDescartadas = 0;

  /// Archivos del proyecto nuevo que no compilan, con su error.
  final Map<String, String> _rotos = {};

  /// Un archivo. El compilador elige: se corrige el error una vez y, si sigue, se
  /// escribe otro desde cero. Un modelo pequeño repite su error si lo ve delante.
  Future<void> _pieza(Obra o, String ruta, String papel, String plan, {bool otra = false}) async {
    String? texto, error;
    (String, String)? mejor;
    final tope = math.min(2600, policy.tokens * 45 ~/ 100);
    for (var i = 0; i < 5 && !stopped(); i++) {
      final corrige = i.isOdd && texto != null && error != null;
      final hechos = [
        for (final n in _files.created)
          if (n != ruta && Obra.esCodigo(n) && !o.configuracion.containsKey(n)) '=== $n\n${ProjectTeam.clip(_files.contents(n), 2500)}'
      ].join('\n');
      _papel = corrige ? Papel.depurador : Papel.programador;
      final salida = await _generar(
          'Eres un programador experto en ${o.nombre}. Respondes solo con un bloque ``` que contiene '
          'el archivo completo, sin explicaciones ni partes omitidas.',
          '${hechos.isEmpty ? '' : 'Archivos ya escritos:\n$hechos\n\n'}Encargo: $_aclarado\n\n'
          '${papel.isEmpty ? '' : 'Archivos del proyecto:\n$plan\n\n'}'
          '${corrige ? 'Tu versión anterior de $ruta:\n```\n$texto```\nda este error:\n${ProjectTeam.clip(error, 900)}\n\n' : ''}'
          'Escribe el archivo $ruta completo${papel.isEmpty ? '' : ' ($papel)'}'
          '${corrige ? ', con el error corregido' : i > 0 || otra ? ', de la forma más sencilla que se te ocurra' : ''}. ${o.regla} '
          'Los nombres que da el encargo se respetan tal cual. Sin pruebas.',
          GramaticaCode.codigo, maxTokens: tope, temperatura: otra ? .6 + i * .1 : i < 2 ? null : .3 + i * .1);
      var t = AccionModelo.bloque(salida);
      // En un proyecto nuevo se exporta siempre por nombre: así lo importan los
      // demás archivos y las pruebas.
      if (o.extension == 'js') {
        t = t?.replaceFirstMapped(RegExp(r'^module\.exports\s*=\s*(\w+)\s*;?[ \t]*$', multiLine: true),
            (m) => 'module.exports = { ${m[1]} };');
      }
      t = t == null ? null : Aclaraciones.divisiones(o.extension, _objetivo, t);
      if (t == null || _omision.hasMatch(t)) {
        log('$ruta salió incompleto.');
        continue;
      }
      if (t == texto) {
        log('$ruta · el modelo repite lo mismo. Se prueba de otra forma.');
        continue;
      }
      texto = t;
      if (_files.names.contains(ruta)) {
        _files.updateCopy(ruta, t, '');
      } else {
        _files.create(ruta, t);
      }
      log('Archivo · ${i == 0 ? 'creado' : 'modificado'} $ruta');
      error = Obra.estructura(o.extension, t);
      if (error == null) {
        if (o.esFlutter && ruta != o.principal && t.contains('package:flutter/')) {
          error = '$ruta no puede importar Flutter: aquí solo van cálculos y reglas, sin interfaz.';
        }
        final c = error != null ? null : await _compilar(ruta);
        if (c != null && !c.passed) error = c.output;
        if (error == null && o.esFlutter && ruta == o.principal && !stopped()) {
          error = await _humo(_files.contents(ruta));
        }
      } else {
        error = '$ruta, $error';
        log('Comprobación · errores nuevos\n$error');
      }
      if (error == null) return;
      if (mejor == null || error.length < mejor.$2.length) mejor = (t, error);
    }
    if (mejor == null) {
      _rotos[ruta] = 'el modelo no llegó a escribirlo entero';
    } else {
      _files.updateCopy(ruta, mejor.$1, '');
      _rotos[ruta] = mejor.$2;
    }
  }
}
