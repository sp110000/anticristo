// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/tarea/concurso.dart
//
// Un modelo pequeño acierta a veces, no siempre, y no sabe cuándo. El código sí:
// ejecuta. La primera respuesta es una sola; si falla, se piden varias a la vez (el
// motor las genera en el mismo lote, por bastante menos que una detrás de otra), se
// aplica cada una desde el mismo punto y gana la que las pruebas y los ejemplos de la
// persona dan por mejor. El modelo nunca juzga.
//
// El código que ya había también compite: si ninguna lo mejora, se queda. Se piden de dos
// en dos: si las dos primeras llevan al mismo código, el modelo no tiene más ideas para
// esa pregunta. No se piden las otras, y el paso siguiente vuelve a ser una respuesta.
part of '../tarea_code.dart';

/// Hasta dónde llega una propuesta, de peor a mejor.
enum _Nota { noCarga, rompe, falla, sinEjemplo, cumple }

class _Propuesta {
  final Foto archivos;
  final ({int cambios, String notas, String? fin}) ronda;

  /// Veces que el modelo ha llegado al mismo código por su cuenta.
  int votos = 1;

  /// Cambia una prueba que escribió el agente: puede ser la forma de que «pase».
  final bool tocaPruebas;
  _Nota nota = _Nota.noCarga;
  int fallos = 0;
  TestResult? resultado;
  _Propuesta(this.archivos, this.ronda, {required this.tocaPruebas});

  bool mejorQue(_Propuesta o) => _mejor((nota, fallos), (o.nota, o.fallos));

  static bool _mejor((_Nota, int) a, (_Nota, int) b) =>
      a.$1 != b.$1 ? a.$1.index > b.$1.index : a.$2 < b.$2;
}

mixin _Concurso on _Contraste {
  /// Cuántas compiten. Más no aporta: con un modelo pequeño se repiten.
  static const _tanda = 2;
  int _concursos = 0;

  /// La última tanda dio propuestas distintas.
  bool _variado = true;

  /// Un paso que ya ha salido mal una vez. Compite si el motor sabe generar varias y
  /// hay con qué juzgarlas; si no, es una [_ronda] normal. La primera del concurso es la
  /// misma respuesta que daría esa ronda. Deja aplicada la mejor.
  Future<({int cambios, String notas, String? fin})> _otroIntento(String paso,
      {required String falloInicial, String? destino, bool solo = false, double? temperatura}) async {
    final pedir = varios;
    final toca = _variado;
    _variado = true;
    if (pedir == null || !toca || !repo.puedeProbar || !repo.canTest) {
      return _ronda(paso, destino: destino, solo: solo, temperatura: temperatura);
    }
    _otraVez();
    final primera = _temperatura(temperatura) ?? 0;
    // Las dos primeras, lo más distintas que se puede: si coinciden, coincidirán todas.
    final temperaturas = [
      primera,
      for (final i in const [3, 1, 2]) math.min(1.0, math.max(primera, .2) + i * .2),
    ];
    final salidas = await _pedirVarias(paso, temperaturas.take(_tanda).toList(), destino: destino, solo: solo);
    if (stopped()) return (cambios: 0, notas: '', fin: null);
    if (salidas.isEmpty) return _ronda(paso, destino: destino, solo: solo, temperatura: temperatura);

    // El motor no ha podido con más: es una ronda normal.
    if (salidas.length == 1) {
      return _aplicar(salidas.single.texto, cortada: salidas.single.cortada, destino: destino, solo: solo);
    }

    final partida = _copia();
    final antes = _notaDe(partida, falloInicial);
    final propuestas = <String, _Propuesta>{};
    ({int cambios, String notas, String? fin})? sinCambios;
    final (estancado, cortadas) = (_estancado, _cortadas);
    for (var tanda = salidas.toList();;) {
      for (final s in tanda) {
        _estancado = estancado;
        _cortadas = cortadas;
        final r = await _enSilencio(() => _aplicar(s.texto, cortada: s.cortada, destino: destino, solo: solo));
        if (stopped()) break;
        final nuevo = _copia();
        if (r.cambios == 0 || !_files.conCambios || mismaFoto(nuevo, partida) || _soloDocs) {
          sinCambios ??= r.cambios == 0 ? r : null;
        } else {
          propuestas.update(repo.parche(), (p) => p..votos += 1,
              ifAbsent: () => _Propuesta(nuevo, r,
                  tocaPruebas: _pruebasDelAgente.any((n) => nuevo[n] != partida[n])));
        }
        _files.volver(partida, repo.original);
      }
      if (stopped() || salidas.length != _tanda || propuestas.length < 2) break;
      tanda = await _pedirVarias(paso, temperaturas.skip(_tanda).toList(), destino: destino, solo: solo);
      if (tanda.isEmpty) break;
      salidas.addAll(tanda);
    }
    _estancado = estancado;
    _cortadas = cortadas;
    if (stopped()) return (cambios: 0, notas: '', fin: null);
    _variado = propuestas.length > 1;
    if (propuestas.isEmpty) {
      _estancado++;
      log('Ninguna de las ${salidas.length} propuestas cambia el código.');
      return sinCambios ?? (cambios: 0, notas: 'Tu respuesta no cambiaba el código.', fin: null);
    }

    // Primero lo que no toca sus pruebas y en lo que más coincide: si dos cumplen, gana
    // la que el modelo repite, no la que salió antes.
    final orden = propuestas.values.toList();
    final puesto = {for (final (i, p) in orden.indexed) p: i};
    orden.sort((a, b) => a.tocaPruebas != b.tocaPruebas
        ? (a.tocaPruebas ? 1 : -1)
        : a.votos != b.votos ? b.votos - a.votos : puesto[a]! - puesto[b]!);
    var mejor = orden.first;
    for (final p in orden) {
      _files.volver(p.archivos, repo.original);
      await _juzgar(p, falloInicial);
      if (stopped()) break;
      if (p == mejor || p.mejorQue(mejor)) mejor = p;
      if (mejor.nota == _Nota.cumple) break;
    }
    _concursos++;
    if (antes != null && _Propuesta._mejor(antes, (mejor.nota, mejor.fallos))) {
      _files.volver(partida, repo.original);
      _estancado++;
      log('Concurso · ${salidas.length} propuestas, ${orden.length} distintas: ninguna mejora lo que hay.');
      return (
        cambios: 0,
        notas: 'Tu último cambio no se ha guardado: dejaba el código peor. Daba este resultado:\n'
            '${SalidaPruebas.breve(mejor.resultado?.output ?? '', 500)}',
        fin: null
      );
    }
    _files.volver(mejor.archivos, repo.original);
    if (mejor.resultado case final t?) _sabido = (repo.parche(), t);
    _estancado = 0;
    log('Concurso · ${salidas.length} propuestas, ${orden.length} distintas: ${switch (mejor.nota) {
      _Nota.cumple => 'una pasa las pruebas',
      _Nota.sinEjemplo => 'una pasa las pruebas, pero no cumple el ejemplo del encargo',
      _Nota.falla => 'ninguna pasa todavía; sigo con la que más se acerca',
      _ => 'ninguna sirve',
    }}.');
    return mejor.ronda;
  }

  Future<void> _juzgar(_Propuesta p, String falloInicial) async {
    final t = p.resultado = await repo.test();
    if (t.passed) {
      final e = await _correrEjemplos();
      p.nota = e == null || e.pasa ? _Nota.cumple : _Nota.sinEjemplo;
      return;
    }
    final (nota, fallos) = _puntuar(t.output, falloInicial);
    p
      ..nota = nota
      ..fallos = fallos;
  }

  /// Lo que vale el código del que se parte, o `null` si es el original: lo que lo
  /// empeore se deshace en el bucle, que le explica al modelo qué ha roto.
  (_Nota, int)? _notaDe(Foto partida, String falloInicial) {
    if (!_files.conCambios) return null;
    return switch (_fallaba) {
      (final salida, final f) when mismaFoto(f, partida) => _puntuar(salida, falloInicial),
      _ => null,
    };
  }

  (_Nota, int) _puntuar(String salida, String falloInicial) => (
        _noCarga.hasMatch(salida)
            ? _Nota.noCarga
            : _rompeOriginales(salida, falloInicial) ? _Nota.rompe : _Nota.falla,
        _Edicion._cuantosFallan(salida)
      );

  Future<T> _enSilencio<T>(Future<T> Function() f) async {
    _callado = true;
    try {
      return await f();
    } finally {
      _callado = false;
    }
  }
}
