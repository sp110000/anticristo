// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:async';
import 'dart:math';

import 'caja_negra.dart';
import 'ficha.dart';
import 'guardian.dart';
import 'mision.dart';
import 'vehiculo.dart';

enum Final {
  completada,

  /// El guardián o un fallo la cortó y la máquina quedó a salvo.
  retirada,

  /// Una persona, o la protección del propio aparato, tomó el mando.
  cedida,

  /// No se pudo confirmar que la máquina quedara a salvo: hay que ir a verla.
  sinConfirmar,
}

class Resultado {
  const Resultado(this.fin, this.motivo, this.pasos);
  final Final fin;
  final String motivo;

  /// Los que se terminaron.
  final int pasos;
  @override
  String toString() => '${fin.name}: $motivo';
}

/// Lleva una misión aprobada paso a paso. No piensa: el modelo ya no interviene aquí, así que
/// da igual lo que tarde o que se caiga.
class Ejecutor {
  Ejecutor(this.v, this.caja,
      {this.periodo = const Duration(milliseconds: 100), this.biblioteca, Future<void> Function(Duration)? pausa})
      : _pausa = pausa ?? Future<void>.delayed;

  final Vehiculo v;
  final CajaNegra caja;
  final Duration periodo;
  final String? biblioteca;
  final Future<void> Function(Duration) _pausa;

  late Guardian _g;
  Future<void>? _orden;
  String? _fallo;
  int _ultimo = -1, _anotado = -100000;
  bool _paro = false, _girando = false;

  /// Lo que se avisa a quien mira.
  final _dice = StreamController<String>.broadcast();
  Stream<String> get dice => _dice.stream;

  /// El paro de la persona: vale en cualquier momento.
  void para() => _paro = true;

  void _di(String s, [Map<String, Object?> d = const {}]) {
    caja.anota(s, d);
    _dice.add(s);
  }

  /// Las órdenes no se esperan parados: mientras contestan hay que seguir vigilando.
  void _manda(String que, Future<void> Function() f) {
    caja.anota('orden', {'que': que});
    _fallo = null;
    late final Future<void> esta;
    esta = f().catchError((Object e) {
      if (identical(_orden, esta)) _fallo = '$que: $e';
    }).whenComplete(() {
      if (identical(_orden, esta)) _orden = null;
    });
    _orden = esta;
  }

  /// Una vuelta: lee, vigila y anota.
  Accion _vuelta() {
    var e = v.estado;
    final nuevo = e != null && (e.t != _ultimo || _paro);
    if (nuevo) _ultimo = e.t;
    if (nuevo && _paro) {
      e = Estado(t: e.t, x: e.x, y: e.y, z: e.z, vx: e.vx, vy: e.vy, vz: e.vz,
          bateria: e.bateria, libre: e.libre, paro: true, enTierra: e.enTierra, mandoAjeno: e.mandoAjeno);
    }
    final a = _g.vigila(nuevo ? e : null, v.ahora);
    if (e != null && v.ahora - _anotado >= 1000) {
      _anotado = v.ahora;
      double c(double n) => (n * 100).roundToDouble() / 100;
      caja.anota('estado', {
        'x': c(e.x), 'y': c(e.y), 'z': c(e.z), 'vx': c(e.vx), 'vy': c(e.vy), 'vz': c(e.vz),
        'bateria': c(e.bateria), 'libre': c(e.libre), 'guardian': a.name,
      });
    }
    return a;
  }

  /// Un ala fija que da vueltas sale de la vuelta cuando ya mira hacia donde va: si no, el giro
  /// de salida pasa por donde nadie ha comprobado.
  bool _encarado(double x, double y) {
    final e = v.estado!;
    final dx = x - e.x, dy = y - e.y, d = sqrt(dx * dx + dy * dy), q = sqrt(e.vx * e.vx + e.vy * e.vy);
    return q < 1 || d < 1 || (dx * e.vx + dy * e.vy) / (d * q) > 0.94;
  }

  String get _porque => _g.motivos.map((m) => m.texto).join(', ');

  /// [aprobada]: la huella que vio la persona. Si no es la de esta misión, no arranca.
  Future<Resultado> ejecuta(Mision m, {required String aprobada}) async {
    final f = m.ficha;
    if (f.nivel.index > nivelMaximo.index) {
      return _acaba(Final.retirada, 'El nivel «${f.nivel.name}» no está habilitado en esta versión.', 0);
    }
    if (aprobada != m.huella) {
      return _acaba(Final.retirada, 'La misión aprobada no es esta (${m.huella}).', 0);
    }
    _di('misión', {'huella': m.huella, 'ficha': f.nombre, 'pasos': [for (final p in m.pasos) p.json]});
    try {
      await v.prepara();
    } on FalloVehiculo catch (e) {
      return _acaba(Final.retirada, 'No arranca: ${e.motivo}', 0);
    }
    final e = v.estado;
    if (e == null) return _acaba(Final.retirada, 'No arranca: no llegan noticias de la máquina.', 0);
    if (sqrt(e.x * e.x + e.y * e.y) > max(2, f.cerca)) {
      return _acaba(Final.retirada, 'No arranca: la máquina no está en la base.', 0);
    }
    _g = Guardian(f, ahora: v.ahora, biblioteca: biblioteca);
    var hechos = 0;
    try {
      if (_vuelta() != Accion.pasa) return _acaba(Final.retirada, 'No arranca: $_porque.', 0);
      for (final (i, p) in m.pasos.indexed) {
        _di('Paso ${i + 1} de ${m.pasos.length}: $p');
        final r = await _paso(p, f);
        if (r is Resultado) return _acaba(r.fin, r.motivo, hechos);
        if (r is String) return await _retira(r, f, hechos);
        _girando = p is Ir || p is Esperar;
        hechos++;
      }
      return _acaba(Final.completada, 'Misión completada.', hechos);
    } finally {
      _g.cierra();
      await _dice.close();
    }
  }

  Resultado _acaba(Final f, String motivo, int pasos) {
    _di('fin', {'fin': f.name, 'motivo': motivo, 'pasos': pasos});
    return Resultado(f, motivo, pasos);
  }

  /// null: hecho. String: hay que retirarse. Resultado: se acabó.
  Future<Object?> _paso(Paso p, Ficha f) async {
    final desde = v.ahora;
    var mandado = false, frenado = -1;
    double lejos(double x, double y) {
      final e = v.estado!;
      return sqrt(pow(x - e.x, 2) + pow(y - e.y, 2));
    }

    final double vuelta = lejos(0, 0);
    // Lo que se tarda, con holgura: si no llega, es que algo no va.
    final tope = (switch (p) {
              Despegar(:final altura) => altura / f.velocidadVertical * 3 + 60,
              Ir(:final x, :final y, :final altura, :final velocidad) =>
                lejos(x, y) / velocidad * 3 + (altura - v.estado!.z).abs() / f.velocidadVertical * 3 + 30,
              Esperar(:final segundos) => segundos + 30,
              Volver() => vuelta / f.velocidad * 4 + v.estado!.z / 0.3 + (f.tipo.puedeParar ? 60 : 300),
              Aterrizar() => v.estado!.z / 0.3 + 60,
              Parar() => 30,
            } *
            1000)
        .round();
    final cerca = f.tipo.puedeParar ? f.cerca : f.radioGiro + f.cerca;
    // Un vehículo de tierra vuelve yendo a la base.
    final va = p is Volver && !f.tipo.vuela ? Ir(0, 0, 0, f.velocidad) : p;
    final unaVuelta = 2 * pi * f.radioGiro / f.velocidad * 1500; // vuelta y media, en ms
    bool sale(double x, double y) =>
        f.tipo.puedeParar || !_girando || _encarado(x, y) || v.ahora - desde > unaVuelta;

    while (true) {
      final a = _vuelta();
      final e = v.estado!;
      if (e.mandoAjeno) return const Resultado(Final.cedida, 'Ha tomado el mando una persona o el propio aparato.', 0);
      if (a == Accion.retira) return '$_porque.';
      if (_fallo case final m?) return m;
      if (v.ahora - desde > tope) return 'El paso no termina: $va.';

      if (a == Accion.frena) {
        if (frenado < 0) {
          frenado = v.ahora;
          _di('Frena: $_porque');
          if (!v.porVelocidad) _manda('espera', () => v.espera(lado: _g.lado < 0 ? -1 : 1));
        }
        if (v.porVelocidad && _orden == null) _manda('quieto', () => v.velocidad(0, 0, 0));
        if (v.ahora - frenado > 15000) return '$_porque, y no se resuelve.';
        await _pausa(periodo);
        continue;
      }
      if (frenado >= 0 && !(v.porVelocidad && va is Ir)) {
        frenado = -1;
        mandado = false; // se retoma el paso
      }

      switch (va) {
        case Despegar(:final altura):
          if (!mandado) _manda('despega', () => v.despega(altura));
          if (e.z > altura - max(1, altura * 0.08)) return null;
        case Ir(:final x, :final y, :final altura, :final velocidad):
          final d = lejos(x, y);
          if (d <= cerca && (!f.tipo.vuela || (e.z - altura).abs() <= max(2, f.cerca))) {
            if (v.porVelocidad) _manda('quieto', () => v.velocidad(0, 0, 0));
            return null;
          }
          if (v.porVelocidad) {
            final q = min(velocidad, max(0.05, d * 0.8));
            v.apunta(x - e.x, y - e.y);
            final (b, vx, vy, vz) = _g.velocidad((x - e.x) / d * q, (y - e.y) / d * q, 0, v.ahora, v.ahora);
            if (b == Accion.retira) return '$_porque.';
            if (b == Accion.frena) {
              if (frenado < 0) {
                frenado = v.ahora;
                _di('Frena: $_porque');
              }
              if (v.ahora - frenado > 15000) return '$_porque, y no se resuelve.';
            } else {
              frenado = -1;
            }
            if (_orden == null) _manda('velocidad', () => v.velocidad(vx, vy, vz));
          } else if (!mandado) {
            if (!sale(x, y)) {
              await _pausa(periodo);
              continue;
            }
            if (_g.punto(x, y, altura, velocidad, v.ahora) != Accion.pasa) return '$_porque.';
            _manda('ve', () => v.ve(x, y, altura, velocidad));
          }
        case Esperar(:final segundos):
          if (!mandado) _manda('espera', () => v.espera(lado: _g.lado < 0 ? -1 : 1));
          if (v.ahora - desde >= segundos * 1000) return null;
        case Volver():
          if (!mandado) {
            if (!sale(0, 0)) {
              await _pausa(periodo);
              continue;
            }
            _manda('vuelve', v.vuelve);
          }
          if (e.enTierra) return null;
        case Aterrizar():
          if (!mandado) _manda('aterriza', v.aterriza);
          if (e.enTierra) return null;
        case Parar():
          if (!mandado) _manda('espera', v.espera);
          if (sqrt(e.vx * e.vx + e.vy * e.vy) < 0.1) return null;
      }
      mandado = true;
      await _pausa(periodo);
    }
  }

  /// Deja la máquina a salvo. A partir de aquí no se vuelve a la misión.
  Future<Resultado> _retira(String motivo, Ficha f, int hechos) async {
    final paro = _g.motivos.contains(Motivo.paro);
    _di('Se retira: $motivo', {'lado': _g.lado});
    final desde = v.ahora;
    var fase = 0, visto = v.ahora, quieta = -1;
    var intento = -100000;
    while (true) {
      _vuelta();
      final e = v.estado!;
      final ahora = v.ahora;
      if (e.mandoAjeno) return _acaba(Final.cedida, '$motivo Después tomó el mando una persona o el propio aparato.', hechos);
      if (ahora - e.t < f.caducaEstado.inMilliseconds) visto = ahora;
      // Sin noticias no se insiste a ciegas: callar es lo que activa su propia protección.
      if (ahora - visto > 10000) {
        return _acaba(Final.sinConfirmar, '$motivo No hay noticias de la máquina: queda en manos de su propia protección.', hechos);
      }
      if (ahora - desde > 900000) return _acaba(Final.sinConfirmar, '$motivo No consta que haya parado.', hechos);
      final va = sqrt(e.vx * e.vx + e.vy * e.vy);

      if (!f.tipo.vuela) {
        if (ahora - intento > 500 && _orden == null) {
          intento = ahora;
          _manda('quieto', () => v.porVelocidad ? v.velocidad(0, 0, 0) : v.espera());
        }
        if (va > 0.1) {
          quieta = -1;
        } else if (quieta < 0) {
          quieta = ahora;
        } else if (ahora - quieta > 1000) {
          return _acaba(Final.retirada, motivo, hechos);
        }
      } else if (e.enTierra) {
        return _acaba(Final.retirada, motivo, hechos);
      } else if (fase == 0) {
        fase = 1;
        intento = ahora;
        _manda('espera', () => v.espera(lado: _g.lado < 0 ? -1 : 1));
      } else if (fase == 1 && (f.tipo.puedeParar ? va < 0.7 : true) && ahora - intento > 2000 ||
          fase == 1 && ahora - intento > 8000) {
        // Volver si el camino está libre; si no, un dron baja donde está.
        final baja = f.tipo.puedeParar && (paro || !_g.vueltaLibre);
        if (baja || _g.vueltaLibre && (f.tipo.puedeParar || _encarado(0, 0))) {
          fase = 2;
          intento = ahora;
          _di(baja ? 'Baja donde está.' : 'Vuelve a la base.');
          _manda(baja ? 'aterriza' : 'vuelve', baja ? v.aterriza : v.vuelve);
        }
      } else if (fase == 2 && _fallo != null && ahora - intento > 3000) {
        fase = 1; // no la aceptó: se prueba otra vez
      }
      await _pausa(periodo);
    }
  }
}
