// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/tarea/contraste.dart
//
// ¿Hace el código lo que pide el encargo? Cada exigencia necesita una prueba
// que falle sin ella.
part of '../tarea_code.dart';

mixin _Contraste on _Archivos {
  /// Casos de contraste que se pudieron ejecutar.
  int get casosContraste => _exigencias?.where((e) => e.probada).length ?? 0;

  /// Lo que pide el encargo y nadie ha demostrado que se cumpla.
  List<String> get sinProbar =>
      [for (final e in _exigencias ?? const <_Exigencia>[]) if (!e.probada) e.texto];

  /// Lo que exige el encargo, cada cosa con su prueba; `null` si aún no se ha
  /// mirado. Sin todas demostradas, el resultado no se da por verificado.
  List<_Exigencia>? _exigencias;
  String _rutaCasos = '', _suiteCasos = '';

  /// ¿Se pueden escribir y ejecutar casos con la forma de una suite existente?
  bool _prepararCasos() {
    if (!aFondo || _basta) return false;
    if (_exigencias != null) return _suiteCasos.isNotEmpty;
    _exigencias = [
      for (final t in Contraste.requisitos(_objetivo))
        if (!_ordenHecha(t)) _Exigencia(t)
    ];
    if (_exigencias!.isEmpty) return false;
    final suites = _files.names
        .where((n) =>
            Proteccion.esSuite(n) &&
            !_files.created.contains(n) &&
            Contraste.admite(n, _files.contents(n)))
        .toList();
    final codigo = _codigoAntes();
    final ruta = _ejemploPrueba().replaceFirst('nueva', 'contraste');
    if (suites.isEmpty || codigo.isEmpty || _files.names.contains(ruta)) return false;
    // La suite que usa lo que se ha tocado es el mejor ejemplo.
    final g = _files.graph;
    _suiteCasos = suites.firstWhere((n) => g.usa(n).any(codigo.containsKey),
        orElse: () => suites.first);
    _rutaCasos = ruta;
    return true;
  }

  /// Busca, para cada exigencia, un caso que pase con el código y falle con ese
  /// mismo código sin la exigencia. Devuelve los casos que el código no cumple.
  /// Nada de esto entra en la copia de trabajo.
  Future<List<({String caso, String salida})>> _contrastar() async {
    if (!_prepararCasos()) return const [];
    // Con el mismo código el resultado sería el mismo.
    final firma = repo.parche();
    if (_contrastado case (final f, final antes) when f == firma) return antes;
    _limite ??= Duration(
        milliseconds: math.max(120000, _reloj.elapsedMilliseconds * 3 ~/ 2));
    _comprobando.start();
    final fallan = await _contrastarCodigo();
    _comprobando.stop();
    if (_sinTiempo && !_basta) log('Encargo · se acaba el tiempo de comprobar: lo que falte queda señalado.');
    if (!stopped()) _contrastado = (firma, fallan);
    return fallan;
  }

  /// Comprobar no puede tardar mucho más que programar, sobre todo con un modelo
  /// grande en un equipo lento. Lo que quede fuera se dice: nunca se da por bueno.
  final _reloj = Stopwatch(), _comprobando = Stopwatch();
  Duration? _limite;
  bool get _sinTiempo => _basta || _limite != null && _comprobando.elapsed > _limite!;
  (String, List<({String caso, String salida})>)? _contrastado;

  Future<List<({String caso, String salida})>> _contrastarCodigo() async {
    final fallan = <({String caso, String salida})>[];
    // Solo el caso: las suites del proyecto ya se han ejecutado aparte.
    final base = {
      for (final n in _files.names)
        if (!Proteccion.esSuite(n)) n: _files.contents(n)
    };
    if (await _ejemplosDelEncargo() case final mal?) return [mal];
    for (final (i, e) in _exigencias!.indexed) {
      if (stopped()) break;
      if (e.probada && e.deLaPersona) continue;
      log('Encargo · ${i + 1} de ${_exigencias!.length}: «${e.texto}»');
      final f = await _demostrar(e, base);
      if (f != null) fallan.add((caso: Contraste.cuerpo(e.caso!, _rutaCasos), salida: f));
    }
    if (fallan.isEmpty) await _exigirConcretos(base);
    if (fallan.isEmpty) fallan.addAll(await _conMutantes(base));
    if (fallan.isEmpty) await _oirPegas(base);
    if (fallan.isEmpty) await _oirObjeciones(base);
    if (fallan.isEmpty) _mirarLecturas();
    log('Encargo · demostrado $casosContraste de ${_exigencias!.length}');
    return fallan;
  }

  (String, ResultadoEjemplo?)? _ejemplosCorridos;
  List<Caso> get _ejemplos => EjemploPersona.seguros(_files, Casos.delEncargo(_objetivo));

  String get _ejemplosTexto =>
      _ejemplos.map((c) => '${c.llama} tiene que dar ${c.da}').join('\n');

  /// Los ejemplos del encargo con el código de ahora; `null` si no hay o no se pueden
  /// ejecutar. No usa el modelo.
  Future<ResultadoEjemplo?> _correrEjemplos() async {
    final casos = _ejemplos;
    if (casos.isEmpty || !_files.conCambios) return null;
    final firma = repo.parche();
    if (_ejemplosCorridos case (final f, final r) when f == firma) return r;
    final r = await EjemploPersona.ejecutar(repo, casos);
    final sirve = r.ejecutado && (r.pasa || !Contraste.malEscrito(r.detalle));
    _ejemplosCorridos = (firma, sirve ? r : null);
    return sirve ? r : null;
  }

  /// El ejemplo de la persona guía la corrección desde el principio: no hace falta
  /// que el modelo escriba bien una prueba para saber que el código está mal.
  Future<String?> _ejemploIncumplido() async {
    if (_cambiados.isEmpty) return null;
    final r = await _correrEjemplos();
    if (r == null || r.pasa) return null;
    log('Encargo · no se cumple el ejemplo que da');
    return 'el código no hace lo que dice el encargo: $_ejemplosTexto\n'
        'Al ejecutarlo:\n${SalidaPruebas.breve(r.detalle, 500)}\nEl error está en el código.';
  }

  /// El modelo no ha sabido escribir la prueba que se pide: la escribe el ejemplo.
  Future<void> _pruebaDeEjemplo() async {
    if (!_pidePruebas || _pruebasNuevas.isNotEmpty || stopped()) return;
    final r = await _correrEjemplos();
    if (r == null || r.ruta.isEmpty) return;
    _files.create(r.ruta, r.prueba);
    _files.dePersona.add(r.ruta);
    log('Archivo · creado ${r.ruta} con el ejemplo de tu encargo.');
  }

  /// «iniciales('ana ruiz') da 'AR'» lo dice la persona: se ejecuta tal cual, sin
  /// que el modelo lo escriba. Si no se cumple, el código está mal y no hay más que
  /// hablar. Si se cumple, antes no, y el encargo pide una sola cosa, está demostrada.
  Future<({String caso, String salida})?> _ejemplosDelEncargo() async {
    for (final e in _exigencias!) {
      if (e.deLaPersona) e.probada = false;
    }
    final r = await _correrEjemplos();
    if (r == null) return null;
    if (!r.pasa) {
      log('Encargo · no se cumple el ejemplo que da');
      return (caso: _ejemplosTexto, salida: r.detalle);
    }
    log('Encargo · se cumple el ejemplo que da');
    if (r.antesFallaba && _exigencias!.length == 1) {
      _exigencias!.single
        ..caso = r.prueba
        ..probada = true
        ..distingue = true
        ..deLaPersona = true;
    }
    return null;
  }

  Future<({bool passed, String output})> _probarCaso(
          Map<String, String> base, _Exigencia e, String codigo, String caso) =>
      repo.probarCon({
        ...base,
        if (codigo.isNotEmpty) _codigoAntes().keys.first: codigo,
        _rutaCasos: Contraste.conOrden(caso, _rutaCasos, e.texto)
      });

  /// Un programa que lo hace todo mal falla cualquier caso, y eso no demuestra
  /// ninguna exigencia. El caso de cada una tiene que pasar en el programa que
  /// olvida alguna otra.
  Future<void> _exigirConcretos(Map<String, String> base) async {
    final todas = _exigencias!;
    if (todas.length < 2) return;
    final vagas = <_Exigencia>[];
    for (final e in todas) {
      if (!e.probada || e.distingue) continue;
      var concreta = false;
      for (final otro in {for (final o in todas) if (o != e) o.olvido ?? ''}) {
        if (stopped()) return;
        if (otro.isEmpty || otro == e.olvido) continue;
        concreta = (await _probarCaso(base, e, otro, e.caso!)).passed;
        if (concreta) break;
      }
      if (!concreta) vagas.add(e);
    }
    for (final e in vagas) {
      e.probada = false;
    }
    for (final e in vagas) {
      if (stopped()) return;
      await _conDefecto(e, base, [e.caso!]);
    }
  }

  /// La salida del caso que el código no cumple, o `null`. [_Exigencia.probada]
  /// dice si ha quedado demostrada.
  Future<String?> _demostrar(_Exigencia e, Map<String, String> base) async {
    e.probada = e.floja = false;
    final n = _codigoAntes().keys.first;
    e.olvido ??= await _olvidar(e, n) ?? '';
    final olvido = e.olvido!;
    if (olvido.isEmpty || stopped()) return null;
    Future<({bool passed, String output})> con(String codigo, String caso) =>
        _probarCaso(base, e, codigo, caso);
    // Casos que el código cumple, pero que no notan que falte la exigencia.
    final flojos = <String>[];
    final vistos = <String>{};
    var pega = '';
    while (!stopped()) {
      if (e.caso == null) {
        if (e.intentos == 3 || _sinTiempo) break;
        e.intentos++;
        final salida = await generate(
            Contraste.sistema,
            Contraste.peticionCaso(
                    objetivo: _objetivo,
                    requisito: e.texto,
                    rutaSuite: _suiteCasos,
                    suite: ProjectTeam.clip(_files.contents(_suiteCasos), 2500),
                    ruta: n,
                    incompleto: ProjectTeam.clip(olvido, 3000),
                    destino: _rutaCasos) +
                pega,
            maxTokens: 400);
        if (stopped()) return null;
        e.caso = Contraste.casos(salida, _rutaCasos, _files.contents(_suiteCasos)).firstOrNull;
        e.distingue = false;
        // Si repite un caso ya rechazado, preguntar otra vez daría lo mismo.
        if (e.caso != null && !vistos.add(e.caso!)) e.caso = null;
        if (e.caso == null) break;
      }
      var r = await con('', e.caso!);
      final cuerpo = Contraste.cuerpo(e.caso!, _rutaCasos);
      if (!r.passed && Contraste.malEscrito(r.output)) {
        pega = Contraste.peticionOtra(cuerpo, 'no se puede ejecutar');
        e.caso = null;
        continue;
      }
      final h = r.passed ? null : Contraste.huecoEsperado(e.caso!, _rutaCasos);
      if (h != null) {
        // ¿Está mal el código o el valor que esperaba el modelo?
        final v = await _calcular(e.caso!, h);
        if (stopped()) return null;
        final corregido = v == null ? null : '${h.$1}$v${h.$3}';
        if (corregido != null && (await con('', corregido)).passed) {
          casosDescartados++;
          e.caso = corregido;
          r = (passed: true, output: '');
        } else if (v == null || !Contraste.mismoValor(v, h.$2, _rutaCasos)) {
          // Dos cuentas a ciegas que no coinciden: el caso no es de fiar.
          _pegas.add(e.caso!);
          if (v != null) _pegas.add('${h.$1}$v${h.$3}');
          e.discutidos.add(e.caso!);
          pega = Contraste.peticionOtra(cuerpo, 'su valor esperado está mal calculado');
          e.caso = null;
          continue;
        }
      }
      if (r.passed) e.cumplidos.add(e.caso!);
      final t = await con(olvido, e.caso!);
      if (!r.passed) {
        if (!Contraste.otraForma(t.output)) return r.output;
        pega = Contraste.peticionOtra(
            cuerpo,
            'el valor esperado no tiene la forma de lo que devuelve el programa',
            Contraste.consejoForma(t.output));
        e.caso = null;
        continue;
      }
      // Si la exigencia es crear algo, sin ella el caso ni se puede ejecutar.
      final nota = !t.passed &&
          (!Contraste.malEscrito(t.output) || olvido == repo.original(n));
      if (e.distingue || nota) {
        e.probada = true;
        return null;
      }
      flojos.add(e.caso!);
      if (!t.passed) break;
      pega = Contraste.peticionOtra(
          Contraste.cuerpo(e.caso!, _rutaCasos),
          'también la pasa el programa incompleto',
          'Compara el programa con el encargo, busca unos datos con los que se '
              'equivoque y escribe otra prueba con ellos.');
      e.caso = null;
    }
    if (flojos.isEmpty || stopped()) return null;
    await _conDefecto(e, base, flojos);
    return null;
  }

  /// El olvido no sirve (el modelo cumple la exigencia aunque no se la pidan, o
  /// lo deja todo mal): se estropea el código a propósito, y solo vale si lo
  /// demás sigue funcionando.
  Future<void> _conDefecto(
      _Exigencia e, Map<String, String> base, List<String> flojos) async {
    final m = await _estropear(e, _codigoAntes().keys.first);
    if (m == null || stopped()) return;
    for (final o in _exigencias!) {
      if (o == e || o.caso == null) continue;
      if ((await _probarCaso(base, o, '', o.caso!)).passed &&
          !(await _probarCaso(base, o, m, o.caso!)).passed) {
        return;
      }
    }
    casos:
    for (final c in flojos.reversed) {
      // Lo pasa el programa sin esta exigencia y no el que solo olvida otra: el
      // caso habla de la otra («JOSÉ» sin tildes comprueba las mayúsculas).
      for (final o in _exigencias!) {
        if (o == e || (o.olvido ?? '').isEmpty) continue;
        if (!(await _probarCaso(base, e, o.olvido!, c)).passed) continue casos;
      }
      final t = await _probarCaso(base, e, m, c);
      if (!t.passed && !Contraste.malEscrito(t.output)) {
        e.caso = c;
        e.distingue = e.probada = true;
        break;
      }
    }
  }

  /// ¿Le falta [e] al programa? Lo que el modelo usa cuando la cumple y no cuando la
  /// olvida es lo propio de ella («normalize» para las tildes). Si el programa no tiene
  /// nada de eso, que su caso pase es casualidad.
  bool _leFalta(_Exigencia e) {
    final conElla = [
      for (final o in _exigencias!)
        if (o != e && (o.olvido ?? '').isNotEmpty) Mutantes.usa(o.olvido!)
    ];
    if (conElla.isEmpty || (e.olvido ?? '').isEmpty) return false;
    final n = _codigoAntes().keys.first;
    final propio = conElla.reduce((a, b) => a.intersection(b))
      ..removeAll({...Mutantes.usa(e.olvido!), ...Mutantes.usa(repo.original(n))});
    return propio.isNotEmpty &&
        propio.intersection(Mutantes.usa(_files.contents(n))).isEmpty;
  }

  /// Las pruebas no notan lo que una función ha dejado de mirar: ni ellas ni los cambios
  /// mecánicos hablan de lo que ya no está en el programa.
  void _mirarLecturas() {
    final todas = _exigencias!;
    if (todas.isEmpty || !todas.every((e) => e.probada) || _pideQuitar.hasMatch(_objetivo)) return;
    for (final n in _codigoAntes().keys) {
      for (final MapEntry(key: f, value: datos) in _lecturasPerdidas(n).entries) {
        log('Encargo · $f ya no mira ${datos.join(' ni ')}, y ninguna prueba dice si hace falta');
        todas.last.probada = todas.last.distingue = false;
        return;
      }
    }
  }

  /// Un caso que se dejó de lado porque su arreglo rompía otra prueba sigue en pie
  /// mientras el programa no lo cumpla: que después salga bien otro no lo contesta.
  Future<void> _oirObjeciones(Map<String, String> base) async {
    for (final e in _exigencias!) {
      for (final c in e.objeciones) {
        if (!e.probada || stopped()) break;
        if ((await _probarCaso(base, e, '', c)).passed) continue;
        log('Encargo · sigue sin cumplirse: ${Contraste.cuerpo(c, _rutaCasos)}');
        e.probada = e.distingue = false;
      }
    }
  }

  /// Resultados del modelo que contradicen al programa y se tomaron por errores
  /// de cuenta.
  final _pegas = <String>{};

  /// Si otra versión del programa escrita por el modelo da justo el resultado que
  /// contradice a esta, ya son dos los que le llevan la contraria.
  Future<void> _oirPegas(Map<String, String> base) async {
    final todas = _exigencias!;
    if (todas.isEmpty || !todas.every((e) => e.probada)) return;
    // El dato lo eligió el modelo para esa exigencia: que otra prueba más floja
    // salga bien no lo resuelve.
    for (final e in todas) {
      if (!e.floja) continue;
      for (final c in e.discutidos) {
        if (!(await _probarCaso(base, e, '', c)).passed) {
          e.probada = e.distingue = false;
          break;
        }
      }
    }
    if (!todas.every((e) => e.probada)) return;
    final otras = {for (final e in todas) e.olvido ?? ''}..remove('');
    // El encargo pide un error concreto y el programa acaba en otro, donde otra
    // versión da el pedido: minutos('5') en IndexError en vez de ValueError.
    final n = _codigoAntes().keys.first, codigo = _files.contents(n);
    final suite = _files.contents(_suiteCasos);
    if (Contraste.daError(_objetivo, "AssertionError: 1 != '\u00a7'") != null) {
      final vistos = <String>{};
      for (final s in {
        for (final e in todas) ...e.cumplidos,
        ...Contraste.casos('```\n$suite\n```', _rutaCasos, suite)
      }) {
        for (final v in Contraste.variantes(s, _rutaCasos)) {
          final c = Contraste.sonda(v, _rutaCasos)!;
          if (stopped() || !vistos.add(Contraste.datos(c, _rutaCasos))) continue;
          final o = _errores[(codigo, v)] ??= (await _probarCaso(base, todas.first, '', c)).output;
          if (Contraste.obtenido(o) != null || Contraste.daError(_objetivo, o)!) continue;
          for (final p in otras) {
            final suyo = (await _probarCaso(base, todas.first, p, c)).output;
            if (!Contraste.daError(_objetivo, suyo)!) continue;
            log('Encargo · no da el error pedido en: ${Contraste.cuerpo(v, _rutaCasos)}');
            todas.last.probada = todas.last.distingue = false;
            return;
          }
        }
      }
    }
    for (final c in _pegas) {
      if (stopped() || (await _probarCaso(base, todas.first, '', c)).passed) continue;
      for (final p in otras) {
        if (!(await _probarCaso(base, todas.first, p, c)).passed) continue;
        log('Encargo · otra versión da un resultado distinto en: '
            '${Contraste.cuerpo(c, _rutaCasos)}');
        todas.last.probada = todas.last.distingue = false;
        return;
      }
    }
  }

  /// Los cambios mecánicos enseñan qué comprueba cada caso. Una exigencia queda
  /// demostrada si su caso falla con el programa de antes y con algún cambio, y
  /// ninguna otra tiene un caso que mire lo mismo: quien olvida una exigencia
  /// acaba con un caso que repite el de otra. Lo que falte se busca variando los
  /// datos, y si no, pidiendo un caso para un cambio que todavía no nota nadie.
  Future<List<({String caso, String salida})>> _conMutantes(Map<String, String> base) async {
    final todas = _exigencias!;
    // El ejemplo que da el encargo tiene que estar en su prueba, y unos mismos
    // datos no demuestran dos exigencias.
    bool sirve(_Exigencia e, String c) =>
        Contraste.ejemplos(e.texto).every(Contraste.cuerpo(c, _rutaCasos).contains) &&
        todas.every((o) =>
            o == e ||
            !o.probada ||
            Contraste.datos(o.caso!, _rutaCasos) != Contraste.datos(c, _rutaCasos));
    for (final e in todas.reversed) {
      if (e.probada && (!sirve(e, e.caso!) || e.distingue && _leFalta(e))) {
        e.probada = e.distingue = false;
      }
    }
    if (todas.isEmpty || todas.length < 2 && !todas.first.probada) return const [];
    final n = _codigoAntes().keys.first;
    final original = repo.original(n);
    final mutantes = Mutantes.de(_files.contents(n), original, n);
    final notas = <(String, String), int>{};
    final colgados = <String>{};
    // 0: pasa; 1: falla; 2: no se puede ejecutar o no acaba.
    Future<int> nota(_Exigencia e, String codigo, String caso) async {
      if (colgados.contains(codigo)) return 2;
      if (notas[(codigo, caso)] case final n?) return n;
      final reloj = Stopwatch()..start();
      final r = await _probarCaso(base, e, codigo, caso);
      if (!r.passed && reloj.elapsed.inSeconds >= 4) {
        colgados.add(codigo);
        return 2;
      }
      return notas[(codigo, caso)] = r.passed ? 0 : (Contraste.malEscrito(r.output) ? 2 : 1);
    }

    String? caso(_Exigencia o) => o.probada ? o.caso : o.cumplidos.lastOrNull;

    Future<void> repartir() async {
      for (final e in todas) {
        if (e.probada || _leFalta(e)) continue;
        final otras = [for (final o in todas) if (o != e && caso(o) != null) (o, caso(o)!)];
        if (otras.isEmpty) continue;
        buscar:
        for (final c in e.cumplidos.toList().reversed) {
          if (!sirve(e, c)) continue;
          // Lo que ya cumplía el programa de antes no dice nada del cambio.
          if (await nota(e, original, c) == 0) continue;
          // Si la pasa el programa que olvida la exigencia, no la demuestra: los
          // cambios mecánicos solo dirían que mira otra cosa.
          final olvido = e.olvido ?? '';
          if (olvido.isEmpty || olvido != original && await nota(e, olvido, c) != 1) continue;
          var delata = false; // algún cambio la hace fallar
          for (final m in mutantes) {
            if (stopped() || _sinTiempo) return;
            if (delata = await nota(e, m, c) == 1) break;
          }
          if (!delata) continue;
          var otra = true;
          for (final (o, suyo) in otras) {
            otra = false;
            for (final m in mutantes) {
              if (stopped() || _sinTiempo) return;
              final p = await nota(e, m, c), q = await nota(o, m, suyo);
              if (otra = p != 2 && q != 2 && p != q) break;
            }
            if (!otra) break;
          }
          if (!otra) continue;
          e.caso = c;
          e.probada = e.distingue = e.floja = true;
          break buscar;
        }
      }
    }

    await repartir();
    // Las pruebas que ya tenía el proyecto son de fiar; si fallaban antes y ahora
    // pasan, hablan del encargo.
    final suite = _files.contents(_suiteCasos);
    final propias = Contraste.casos('```\n$suite\n```', _rutaCasos, suite);
    Future<void> asignar(String c) async {
      for (final p in todas) {
        if (p.probada) continue;
        final estaba = !p.cumplidos.add(c);
        await repartir();
        if (p.probada) return;
        if (!estaba) p.cumplidos.remove(c);
      }
    }

    for (final c in propias) {
      if (stopped() || _sinTiempo || todas.every((e) => e.probada)) break;
      if (await nota(todas.first, original, c) == 1 && await nota(todas.first, '', c) == 0) {
        await asignar(c);
      }
    }
    // Datos que nadie probaba: el resultado lo calcula el modelo a ciegas.
    final semillas = <String>{for (final e in todas) ...e.cumplidos, ...propias};
    final limites = Mutantes.limites(_files.contents(n), original);
    final porVer = {
      for (final s in semillas) ...Contraste.variantes(s, _rutaCasos, limites: limites)
    }.toList();
    final hechos = <String>[], vistos = <String>{};
    var cuentas = 0;
    // Un cambio que ninguna prueba nota puede ser el programa correcto: con
    // «(n - 1) / t» la página 1 sale bien por casualidad. Hace falta un dato que
    // los separe y que el modelo, sin ver el resultado, llegue al del programa.
    // Devuelve el primer cambio que no se puede descartar.
    Future<String?> sobrevive() async {
      for (final m in mutantes) {
        if (!vistos.add(m)) continue;
        var vivo = true;
        for (final c in {for (final o in todas) ...o.cumplidos, ...propias, ...hechos}) {
          if (vivo) vivo = await nota(todas.first, m, c) == 0;
        }
        if (!vivo) continue;
        var intentos = 0, acierta = false;
        for (final v in porVer) {
          if (stopped() || _sinTiempo) return m;
          if (intentos == 3 || acierta) break;
          final lleno = _llenos[(_files.contents(n), v)] ??= await _llenar(todas.first, base, v) ?? '';
          if (lleno.isEmpty || await nota(todas.first, m, lleno) != 1) continue;
          intentos++;
          cuentas++;
          final h = Contraste.huecoEsperado(lleno, _rutaCasos)!;
          final valor = await _calcular(lleno, h);
          if (valor == null || !Contraste.mismoValor(valor, h.$2, _rutaCasos)) {
            if (valor != null) _pegas.add('${h.$1}$valor${h.$3}');
            continue;
          }
          acierta = true;
          hechos.add(lleno);
          if (await nota(todas.first, original, lleno) == 1) await asignar(lleno);
        }
        if (intentos > 0 && !acierta) return m;
        // Un dato con el que solo uno de los dos da el error que pide el encargo.
        for (final v in intentos > 0 ? const <String>[] : porVer) {
          if (stopped() || _sinTiempo) return m;
          final c = Contraste.sonda(v, _rutaCasos);
          if (c == null) continue;
          final a = _errores[(_files.contents(n), v)] ??= (await _probarCaso(base, todas.first, '', c)).output;
          final suyo = Contraste.daError(_objetivo, a);
          if (suyo == null) break;
          final b = (await _probarCaso(base, todas.first, m, c)).output;
          if (Contraste.malEscrito(b) || Contraste.daError(_objetivo, b) == suyo) continue;
          // El modelo escribe la prueba sin ver qué hace el programa bueno.
          final todo = _Exigencia(_objetivo);
          await _casoPara(todo, base, m);
          final suya = todo.cumplidos.lastOrNull;
          if (suya == null || await nota(todo, m, suya) != 1) return m;
          hechos.add(suya);
          break;
        }
        // Sin datos que los separen, hacen lo mismo.
        if (cuentas >= 12) break;
      }
      // Un solo punto no demuestra una fórmula: cada número que recibe una
      // función se prueba también con otro que cambie el resultado.
      final sitios = <String, Map<String, List<String>>>{};
      for (final c in {...propias, for (final o in todas) ...o.cumplidos, ...hechos}) {
        for (final x in Contraste.numeros(c, _rutaCasos)) {
          (sitios[x.sitio] ??= {})[x.valor] ??= [c, ...x.otros];
        }
      }
      for (final MapEntry(key: sitio, value: valores) in sitios.entries) {
        if (valores.length > 1) continue;
        final [semilla, ...otros] = valores.values.single;
        final antes = Contraste.huecoEsperado(semilla, _rutaCasos)!.$2;
        // Primero los que cambian el resultado. Si ninguno lo cambia, quizá el
        // programa no hace caso de ese número: también hay que mirarlo.
        final cambian = <String>[], iguales = <String>[];
        for (final v in otros) {
          if (stopped() || _sinTiempo) return sitio;
          final lleno = _llenos[(_files.contents(n), v)] ??= await _llenar(todas.first, base, v) ?? '';
          if (lleno.isEmpty) continue;
          final h = Contraste.huecoEsperado(lleno, _rutaCasos)!;
          (Contraste.mismoValor(h.$2, antes, _rutaCasos) ? iguales : cambian).add(lleno);
        }
        var intentos = 0, acierta = false;
        for (final lleno in cambian.isEmpty ? iguales : cambian) {
          if (stopped() || _sinTiempo) return sitio;
          if (intentos == 3 || acierta) break;
          intentos++;
          final h = Contraste.huecoEsperado(lleno, _rutaCasos)!;
          final valor = await _calcular(lleno, h);
          if (valor == null || !Contraste.mismoValor(valor, h.$2, _rutaCasos)) {
            if (valor != null) _pegas.add('${h.$1}$valor${h.$3}');
            continue;
          }
          acierta = true;
          hechos.add(lleno);
        }
        if (intentos > 0 && !acierta) return sitio;
      }
      return null;
    }

    void dudar(String m) {
      final linea = Mutantes.linea(_files.contents(n), m);
      log(m.contains('\n')
          ? 'Encargo · ninguna prueba distingue el programa de «$linea»'
          : 'Encargo · falta probar $m con otro número');
      todas.last.probada = todas.last.distingue = false;
    }

    if (await sobrevive() case final m?) {
      dudar(m);
      return const [];
    }

    final ensenados = <String>{};
    for (var vuelta = 0; ; vuelta++) {
      await repartir();
      if (vuelta == 3 || todas.every((e) => e.probada)) return const [];
      for (final e in todas) {
        if (e.probada) continue;
        String? libre;
        for (final m in mutantes) {
          if (stopped() || _sinTiempo) return const [];
          if (ensenados.contains(m)) continue;
          var vivo = true;
          for (final o in todas) {
            if (caso(o) case final c? when vivo) vivo = await nota(o, m, c) == 0;
          }
          if (!vivo) continue;
          libre = m;
          break;
        }
        if (libre == null) continue;
        ensenados.add(libre);
        final f = await _casoPara(e, base, libre);
        if (f != null) return [(caso: Contraste.cuerpo(e.caso!, _rutaCasos), salida: f)];
      }
    }
  }

  final _llenos = <(String, String), String>{};
  final _errores = <(String, String), String>{};

  /// El caso con el resultado que da el código, o `null` si no se puede saber.
  Future<String?> _llenar(_Exigencia e, Map<String, String> base, String caso) async {
    final h = Contraste.huecoEsperado(caso, _rutaCasos);
    if (h == null) return null;
    final r = await _probarCaso(base, e, '', Contraste.sonda(caso, _rutaCasos)!);
    final v = Contraste.obtenido(r.output);
    if (r.passed || v == null) return null;
    final lleno = '${h.$1}${Contraste.comoCodigo(v, caso, _rutaCasos)}${h.$3}';
    return (await _probarCaso(base, e, '', lleno)).passed ? lleno : null;
  }

  /// Pide para [e] un caso que falle con [programa]. Si el código lo cumple, se
  /// guarda; si no y el valor esperado es de fiar, devuelve la salida.
  Future<String?> _casoPara(_Exigencia e, Map<String, String> base, String programa) async {
    final c = Contraste.casos(
            await generate(
                Contraste.sistema,
                Contraste.peticionCaso(
                    objetivo: _objetivo,
                    requisito: e.texto,
                    rutaSuite: _suiteCasos,
                    suite: ProjectTeam.clip(_files.contents(_suiteCasos), 2500),
                    ruta: _codigoAntes().keys.first,
                    incompleto: ProjectTeam.clip(programa, 3000),
                    destino: _rutaCasos) +
                    Contraste.peticionLinea(
                        Mutantes.linea(_files.contents(_codigoAntes().keys.first), programa),
                        e.cumplidos.lastOrNull == null
                            ? null
                            : Contraste.cuerpo(e.cumplidos.last, _rutaCasos)),
                maxTokens: 400),
            _rutaCasos,
            _files.contents(_suiteCasos))
        .firstOrNull;
    if (c == null || stopped() || e.cumplidos.contains(c)) return null;
    final r = await _probarCaso(base, e, '', c);
    if (r.passed) {
      e.cumplidos.add(c);
      return null;
    }
    final h = Contraste.huecoEsperado(c, _rutaCasos);
    if (Contraste.malEscrito(r.output) || h == null) return null;
    final v = await _calcular(c, h);
    if (v == null || stopped()) return null;
    if (Contraste.mismoValor(v, h.$2, _rutaCasos)) {
      if (Contraste.otraForma(r.output)) return null;
      e.caso = c;
      return r.output;
    }
    final corregido = '${h.$1}$v${h.$3}';
    if ((await _probarCaso(base, e, '', corregido)).passed) {
      casosDescartados++;
      e.cumplidos.add(corregido);
    }
    return null;
  }

  /// El archivo [n] como quedaría de olvidar la exigencia [e].
  Future<String?> _olvidar(_Exigencia e, String n) async {
    final original = repo.original(n);
    final corto = Contraste.sinRequisito(_objetivo, e.texto);
    if (corto.isEmpty) return original;
    if (original.length > 6000 || _sinTiempo) return null;
    final c = Contraste.bloque(await generate(Contraste.sistemaOlvido,
        Contraste.peticionOlvido(objetivo: corto, ruta: n, codigo: original),
        maxTokens: original.length ~/ 2 + 600));
    return c == null ? null : '$c\n';
  }

  /// El archivo cambiado, estropeando solo la exigencia [e].
  Future<String?> _estropear(_Exigencia e, String n) async {
    final codigo = _files.contents(n);
    if (codigo.length > 6000 || _sinTiempo) return null;
    final c = Contraste.bloque(await generate(
        Contraste.sistemaOlvido,
        Contraste.peticionDefecto(
            objetivo: _objetivo, requisito: e.texto, ruta: n, codigo: codigo),
        maxTokens: codigo.length ~/ 2 + 300));
    return c == null || Contraste.mismoValor(c, codigo) || Mutantes.anade(codigo, c)
        ? null
        : '$c\n';
  }

  /// Casos cuyo valor esperado estaba mal calculado.
  int casosDescartados = 0;

  /// Valor recalculado de cada caso que ha fallado; `null` si no se pudo.
  final _calculados = <String, String?>{};

  /// Vuelve a calcular el valor esperado a ciegas: sin ver ni el que puso el
  /// modelo ni el que da el código.
  Future<String?> _calcular(String archivo, (String, String, String) h) async {
    if (!_calculados.containsKey(archivo)) {
      final salida = await generate(
          Contraste.sistemaCuenta,
          Contraste.peticionCuenta(
              objetivo: _objetivo,
              suite: ProjectTeam.clip(_files.contents(_suiteCasos), 1500),
              codigoAntes: _codigoAntes(),
              caso: Contraste.cuerpo('${h.$1}____${h.$3}', _rutaCasos)),
          maxTokens: 600);
      if (stopped()) return null;
      _calculados[archivo] = Contraste.valorCalculado(salida, h.$2);
    }
    return _calculados[archivo];
  }

  Map<String, String> _codigoAntes() => {
        for (final n in _files.modified)
          if (!_files.created.contains(n) && !Proteccion.esPrueba(n))
            n: ProjectTeam.clip(repo.original(n), 2500)
      };
}
