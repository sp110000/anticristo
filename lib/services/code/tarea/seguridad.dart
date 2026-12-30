// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/tarea/seguridad.dart
//
// Encargos de la revisión de seguridad: demostrar el fallo, arreglarlo y
// comprobar que está cerrado.
part of '../tarea_code.dart';

final _deSeguridad = RegExp(
    r'\bsegurid|\bvulnerab|\binyecci|\bCWE-\d|\bXSS\b', caseSensitive: false);

const _sinDemostrar = 'Aquí no se puede ejecutar el código para demostrar el fallo ni su '
    'arreglo: revisa el cambio.';

mixin _Seguridad on _Edicion {
  // ───────────────────────────── Seguridad ─────────────────────────────

  /// Fallos que nombra el encargo y que se han disparado antes de tocar nada.
  List<Demostracion> _fallos = const [];

  /// El encargo es el de la revisión de seguridad, sin nada más: lo comprueba la
  /// demostración y no hay otras exigencias que probar.
  bool _soloSeguridad = false;

  /// El hallazgo de ese encargo, y si su arreglo lo ha escrito el código.
  Hallazgo? _hallazgo;
  bool _curado = false;

  /// Aplica el arreglo mecánico y lo comprueba. Si no vale, lo deshace.
  Future<bool> _curar() async {
    final h = _hallazgo;
    if (h == null || !_soloSeguridad || !_puede(h.archivo)) return false;
    final antes = _files.contents(h.archivo);
    final nuevo = Cura.proponer(h, antes);
    if (nuevo == null) return false;
    final copia = _copia();
    _files.updateCopy(h.archivo, nuevo, repo.original(h.archivo));
    log('Arreglo conocido, sin modelo · modificado ${h.archivo}');
    final r = repo.canTest ? await _probar() : await _comprobar();
    final motivo = r != null && !r.passed ? 'Las pruebas no pasan con él.' : await _sigueAbierto();
    if (stopped()) return false;
    if (motivo == null) return true;
    log('El arreglo conocido no sirve aquí: $motivo Lo intenta el modelo.');
    _restaurar(copia);
    return false;
  }

  Future<void> _demostrarFallos() async {
    _fallos = const [];
    _soloSeguridad = _curado = false;
    _hallazgo = null;
    if (!_deSeguridad.hasMatch(_objetivo)) return;
    final hs = <Hallazgo>[
      for (final r in _refs)
        for (final h in Auditor().auditarArchivo(r.ruta, _files.contents(r.ruta)))
          if (Demostrador.sabe(h) &&
              (r.desde == null || h.linea >= r.desde! && h.linea <= (r.hasta ?? r.desde!)))
            h
    ].take(20).toList();
    if (hs.isEmpty) return;
    final ds = await Demostrador(repo).probar(hs, parado: stopped);
    _fallos = [for (final d in ds) if (d?.dispara ?? false) d!];
    _hallazgo = hs.where((h) => h.encargo == _objetivo).firstOrNull;
    // Sin forma de ejecutarlo aquí también se arregla, pero no se da por comprobado.
    _soloSeguridad = _hallazgo != null && (_fallos.isNotEmpty || ds.every((d) => d == null));
    for (final d in _fallos) {
      log('Fallo demostrado · ${d.archivo}:${d.linea} · ${d.explicacion}');
    }
    if (_fallos.isEmpty) log('No se ha podido demostrar el fallo: su arreglo quedará sin comprobar.');
  }

  /// Qué fallo demostrado sigue abierto con el código actual; `null` si ninguno.
  Future<String?> _sigueAbierto() async {
    for (final d in _fallos) {
      final r = await Demostrador(repo).repetir(d);
      if (r == null) return 'No se ha podido repetir la prueba del fallo de ${d.archivo}.';
      if (r.dispara) return 'El fallo de ${d.archivo} sigue abierto. ${r.explicacion}';
      if (r.estado == EstadoDemostracion.rota) {
        return 'Con el cambio, ${d.funcion.isEmpty ? d.archivo : '${d.funcion}()'} ya no funciona: ${r.texto}';
      }
    }
    return null;
  }

  String get _cierre => '${_fallos.length == 1 ? 'El fallo está demostrado y cerrado' : 'Los fallos están demostrados y cerrados'}: '
      'antes, ${_fallos.map((d) => '${d.explicacion[0].toLowerCase()}${d.explicacion.substring(1)}'.replaceFirst(' es vulnerable: ', ' era vulnerable: ')).join(' ')} '
      'Ahora ese dato ya no llega.'
      '${_curado && _hallazgo?.cwe == 'CWE-78' ? ' Vale para la shell de Linux y macOS. Si el programa corre en Windows, pasa los datos en una lista y sin shell.' : ''}';

  /// ¿Pasa alguna prueba del proyecto por la línea del fallo? Se estropea esa
  /// línea en el original: si nada falla, nadie comprueba que siga haciendo lo mismo.
  Future<bool> _cubierto(Demostracion d) async {
    final l = repo.original(d.archivo).split('\n');
    final i = d.desde - 1;
    if (i < 0 || i >= l.length) return false;
    if (d.archivo.endsWith('.py')) {
      if (RegExp(r'^\s*(?:async |def |class |if |for |while |with |try|else|elif )').hasMatch(l[i])) {
        return false;
      }
      l.insert(i, '${RegExp(r'^\s*').stringMatch(l[i])}raise RuntimeError("anticristo")');
    } else {
      const falla = "(() => { throw Error('anticristo'); })()";
      final antes = l[i];
      l[i] = antes.replaceFirstMapped(
          RegExp(r'\b(?:eval|Function|exec|execSync|spawn|spawnSync|query|execute|all|get|run|write)\s*\('),
          (m) => '${m[0]}$falla, ');
      if (l[i] == antes) {
        l[i] = antes.replaceFirstMapped(
            RegExp(r'(innerHTML\s*=\s*)(?!=)'), (m) => '${m[1]}$falla + ');
      }
      if (l[i] == antes) return false;
    }
    return !(await repo.probarCon({
      for (final n in _files.names)
        if (!_files.created.contains(n)) n: repo.original(n),
      d.archivo: l.join('\n'),
    })).passed;
  }
}
