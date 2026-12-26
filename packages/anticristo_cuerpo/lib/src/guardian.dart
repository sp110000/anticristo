// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import 'ficha.dart';
import 'vehiculo.dart';

/// Lo que decide el guardián. Mismo orden que `guardian_accion` en guardian.h.
enum Accion { pasa, recorta, frena, retira }

enum Motivo {
  zona('se sale de la zona permitida'),
  altura('altura fuera de los límites'),
  velocidad('demasiado rápido'),
  bateria('no queda batería para volver'),
  estadoViejo('no llegan noticias de la máquina'),
  ordenVieja('la orden llegó tarde'),
  datoInvalido('dato imposible'),
  paro('alguien ha pulsado el paro'),
  obstaculo('hay algo delante'),
  sinIniciar('el guardián no está en marcha'),
  tiempo('se acabó el tiempo de la misión');

  const Motivo(this.texto);
  final String texto;
}

final class _Punto extends Struct {
  @Float()
  external double x, y;
}

final class _Circulo extends Struct {
  @Float()
  external double x, y, radio;
}

final class _Limites extends Struct {
  @Int32()
  external int vuela, puedeParar;
  @Float()
  external double velMax, velMaxZ, alturaMin, alturaMax, frenada, reaccion, radioGiro, margen;
  @Float()
  external double bateriaMin, bateriaPorKm, velSinSensor;
  @Uint32()
  external int caducaEstado, caducaOrden, duracionMax;
  @Int32()
  external int vertices;
  @Array(24)
  external Array<_Punto> zona;
  @Int32()
  external int prohibidas;
  @Array(8)
  external Array<_Circulo> prohibida;
}

final class _Estado extends Struct {
  @Uint32()
  external int t;
  @Float()
  external double x, y, z, vx, vy, vz, bateria, libre;
  @Int32()
  external int paro;
}

final class _Velocidad extends Struct {
  @Uint32()
  external int t;
  @Float()
  external double vx, vy, vz;
}

/// El guardián de `guardian/guardian.c` visto desde Dart. Aquí no se decide nada.
class Guardian {
  Guardian(this.ficha, {required int ahora, String? biblioteca})
      : _l = _abre(biblioteca) {
    if (_tamano() < 1 || _tamanoLimites() != sizeOf<_Limites>()) {
      throw FalloVehiculo('La biblioteca del guardián es de otra versión.');
    }
    _g = calloc<Uint8>(_tamano()).cast();
    _e = calloc();
    _v = calloc();
    final l = calloc<_Limites>();
    final r = l.ref
      ..vuela = ficha.tipo.vuela ? 1 : 0
      ..puedeParar = ficha.tipo.puedeParar ? 1 : 0
      ..velMax = ficha.velocidadMax
      ..velMaxZ = ficha.velocidadVertical
      ..alturaMin = ficha.alturaMin
      ..alturaMax = ficha.alturaMax
      ..frenada = ficha.frenada
      ..reaccion = ficha.reaccion
      ..radioGiro = ficha.radioGiro
      ..margen = ficha.margen
      ..bateriaMin = ficha.bateriaMin
      ..bateriaPorKm = ficha.bateriaPorKm
      ..velSinSensor = ficha.velocidadSinSensor
      ..caducaEstado = ficha.caducaEstado.inMilliseconds
      ..caducaOrden = ficha.caducaOrden.inMilliseconds
      ..duracionMax = ficha.duracionMax.inMilliseconds
      ..vertices = ficha.zona.length
      ..prohibidas = ficha.prohibidas.length;
    for (final (i, (x, y)) in ficha.zona.indexed) {
      r.zona[i]
        ..x = x
        ..y = y;
    }
    for (final (i, (x, y, radio)) in ficha.prohibidas.indexed) {
      r.prohibida[i]
        ..x = x
        ..y = y
        ..radio = radio;
    }
    final mal = _inicia(_g, l, ahora);
    calloc.free(l);
    if (mal != 0) {
      cierra();
      throw FichaInvalida(mal == 15
          ? 'La zona se cruza a sí misma.'
          : 'El guardián no acepta los límites de la ficha (código $mal).');
    }
  }

  final Ficha ficha;
  final DynamicLibrary _l;
  Pointer<Void> _g = nullptr;
  Pointer<_Estado> _e = nullptr;
  Pointer<_Velocidad> _v = nullptr;

  static DynamicLibrary _abre(String? ruta) {
    final n = Platform.isWindows
        ? 'guardian.dll'
        : Platform.isMacOS
            ? 'libguardian.dylib'
            : 'libguardian.so';
    final sitios = [
      ruta,
      Platform.environment['ANTICRISTO_GUARDIAN_LIB'],
      '${File(Platform.resolvedExecutable).parent.path}/$n',
      'guardian/build/$n',
    ];
    for (final s in sitios) {
      if (s != null && File(s).existsSync()) return DynamicLibrary.open(File(s).absolute.path);
    }
    throw FalloVehiculo('Falta el guardián: compílalo con guardian/compila.sh.');
  }

  late final _tamano = _l.lookupFunction<Int32 Function(), int Function()>('guardian_tamano');
  late final _tamanoLimites =
      _l.lookupFunction<Int32 Function(), int Function()>('guardian_tamano_limites');
  late final _inicia = _l.lookupFunction<Int32 Function(Pointer<Void>, Pointer<_Limites>, Uint32),
      int Function(Pointer<Void>, Pointer<_Limites>, int)>('guardian_inicia');
  late final _vigila = _l.lookupFunction<Int32 Function(Pointer<Void>, Pointer<_Estado>, Uint32),
      int Function(Pointer<Void>, Pointer<_Estado>, int)>('guardian_vigila');
  late final _miraV = _l.lookupFunction<Int32 Function(Pointer<Void>, Pointer<_Velocidad>, Uint32),
      int Function(Pointer<Void>, Pointer<_Velocidad>, int)>('guardian_mira_velocidad');
  late final _miraP = _l.lookupFunction<
      Int32 Function(Pointer<Void>, Float, Float, Float, Float, Uint32),
      int Function(Pointer<Void>, double, double, double, double, int)>('guardian_mira_punto');
  late final _rearma = _l.lookupFunction<Int32 Function(Pointer<Void>, Uint32),
      int Function(Pointer<Void>, int)>('guardian_rearma');
  late final _motivos = _l.lookupFunction<Uint32 Function(Pointer<Void>),
      int Function(Pointer<Void>)>('guardian_motivos');
  late final _lado = _l.lookupFunction<Int32 Function(Pointer<Void>),
      int Function(Pointer<Void>)>('guardian_lado');
  late final _vuelta = _l.lookupFunction<Int32 Function(Pointer<Void>),
      int Function(Pointer<Void>)>('guardian_vuelta_libre');

  Set<Motivo> get motivos {
    final m = _motivos(_g);
    return {
      for (final x in Motivo.values)
        if (m & (1 << x.index) != 0) x
    };
  }

  int get lado => _lado(_g);
  bool get vueltaLibre => _vuelta(_g) == 1;

  /// null: no ha llegado nada nuevo.
  Accion vigila(Estado? e, int ahora) {
    if (e != null) {
      _e.ref
        ..t = e.t
        ..x = e.x
        ..y = e.y
        ..z = e.z
        ..vx = e.vx
        ..vy = e.vy
        ..vz = e.vz
        ..bateria = e.bateria
        ..libre = e.libre
        ..paro = e.paro ? 1 : 0;
    }
    return Accion.values[_vigila(_g, e == null ? nullptr : _e, ahora)];
  }

  (Accion, double, double, double) velocidad(double vx, double vy, double vz, int t, int ahora) {
    _v.ref
      ..t = t
      ..vx = vx
      ..vy = vy
      ..vz = vz;
    final a = Accion.values[_miraV(_g, _v, ahora)];
    return (a, _v.ref.vx, _v.ref.vy, _v.ref.vz);
  }

  Accion punto(double x, double y, double z, double v, int ahora) =>
      Accion.values[_miraP(_g, x, y, z, v, ahora)];

  bool rearma(int ahora) => _rearma(_g, ahora) == 0;

  void cierra() {
    for (final p in [_g, _e, _v]) {
      if (p != nullptr) calloc.free(p);
    }
    _g = nullptr;
    _e = nullptr;
    _v = nullptr;
  }
}
