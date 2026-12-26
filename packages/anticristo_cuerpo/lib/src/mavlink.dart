// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Los mensajes MAVLink que se usan, y solo esos: (número, extra del CRC, campos en el orden en
/// que viajan). Sacados de `ardupilotmega.xml`; una prueba los compara con la biblioteca oficial.
/// Tipos como en Python: b B h H i I Q f, y `c` texto.
const _mensajes = <String, (int, int, String)>{
  'HEARTBEAT': (0, 50, 'I custom_mode B type B autopilot B base_mode B system_status B mavlink_version'),
  'SYS_STATUS': (1, 124, 'I presentes I activos I sanos H carga H voltaje h corriente H perdidos H errores H e1 H e2 H e3 H e4 b bateria I p2 I a2 I s2'),
  'PARAM_REQUEST_READ': (20, 214, 'h indice B sistema B componente c16 nombre'),
  'PARAM_VALUE': (22, 220, 'f valor H total H indice c16 nombre B tipo'),
  'PARAM_SET': (23, 168, 'f valor B sistema B componente c16 nombre B tipo'),
  'ATTITUDE': (30, 39, 'I t f alabeo f cabeceo f guinada f va f vc f vg'),
  'GLOBAL_POSITION_INT': (33, 104, 'I t i lat i lon i alt i alt_rel h vx h vy h vz H rumbo'),
  'MISSION_REQUEST_INT': (51, 196, 'H seq B sistema B componente B clase'),
  'REQUEST_DATA_STREAM': (66, 148, 'H frecuencia B sistema B componente B flujo B activo'),
  'COMMAND_INT': (75, 158, 'f p1 f p2 f p3 f p4 i x i y f z H orden B sistema B componente B marco B actual B seguir'),
  'COMMAND_LONG': (76, 152, 'f p1 f p2 f p3 f p4 f p5 f p6 f p7 H orden B sistema B componente B vez'),
  'COMMAND_ACK': (77, 143, 'H orden B resultado B progreso i r2 B sistema B componente'),
  'SET_POSITION_TARGET_LOCAL_NED': (84, 143, 'I t f x f y f z f vx f vy f vz f ax f ay f az f guinada f giro H mascara B sistema B componente B marco'),
  'DISTANCE_SENSOR': (132, 85, 'I t H min H max H distancia B tipo B id B hacia B cov f fh f fv f q0 f q1 f q2 f q3 B calidad'),
  'SIMSTATE': (164, 154, 'f a f c f g f ax f ay f az f gx f gy f gz i lat i lon'),
  'EKF_STATUS_REPORT': (193, 71, 'f vel f hor f ver f brujula f terreno H marcas f aire'),
  'HOME_POSITION': (242, 104, 'i lat i lon i alt f x f y f z f q0 f q1 f q2 f q3 f ax f ay f az Q t'),
  'EXTENDED_SYS_STATE': (245, 130, 'B vtol B tierra'),
  'STATUSTEXT': (253, 83, 'B gravedad c50 texto H id B trozo'),
};

class _Campo {
  _Campo(this.tipo, this.nombre, this.sitio, this.largo);
  final String tipo, nombre;
  final int sitio, largo;
}

class _Forma {
  _Forma(this.nombre, this.id, this.extra, String s) {
    final p = s.split(' ');
    for (var i = 0; i < p.length; i += 2) {
      final t = p[i][0];
      final n = t == 'c' ? int.parse(p[i].substring(1)) : const {'b': 1, 'B': 1, 'h': 2, 'H': 2, 'Q': 8}[t] ?? 4;
      campos.add(_Campo(t, p[i + 1], largo, n));
      largo += n;
    }
  }
  final String nombre;
  final int id, extra;
  final campos = <_Campo>[];
  int largo = 0;
}

final _porNombre = {
  for (final MapEntry(:key, value: (id, extra, s)) in _mensajes.entries) key: _Forma(key, id, extra, s)
};
final _porId = {for (final f in _porNombre.values) f.id: f};

class Mensaje {
  Mensaje(this.nombre, this.datos, {this.sistema = 0, this.componente = 0});
  final String nombre;
  final Map<String, Object> datos;
  final int sistema, componente;
  int entero(String k) => (datos[k] as num).toInt();
  double real(String k) => (datos[k] as num).toDouble();
  String texto(String k) => datos[k] as String;
}

/// Comprobación de MAVLink (X.25).
int crcMavlink(Iterable<int> b, [int crc = 0xFFFF]) {
  for (final x in b) {
    var t = (x ^ (crc & 0xFF)) & 0xFF;
    t = (t ^ (t << 4)) & 0xFF;
    crc = ((crc >> 8) ^ (t << 8) ^ (t << 3) ^ (t >> 4)) & 0xFFFF;
  }
  return crc;
}

/// Firma de MAVLink 2: sin ella, cualquiera que alcance el enlace puede dar órdenes. Con clave
/// puesta no se acepta nada sin firmar, mal firmado o repetido.
class Firma {
  Firma(List<int> clave, {this.enlace = 0, int Function()? reloj})
      : _clave = List.of(clave),
        _reloj = reloj ?? _ahora {
    if (clave.length != 32) throw ArgumentError('La clave de MAVLink son 32 bytes.');
  }

  final List<int> _clave;
  final int enlace;
  final int Function() _reloj;
  int _ultimo = 0;
  final _vistos = <int, int>{};

  /// Decenas de microsegundos desde 2015, como pide el protocolo.
  static int _ahora() =>
      (DateTime.now().microsecondsSinceEpoch - DateTime.utc(2015).microsecondsSinceEpoch) ~/ 10;

  List<int> _calcula(List<int> trama, List<int> cola) =>
      sha256.convert([..._clave, ...trama, ...cola]).bytes.sublist(0, 6);

  List<int> firma(List<int> trama) {
    final r = _reloj();
    _ultimo = r > _ultimo ? r : _ultimo + 1;
    final cola = [enlace, for (var i = 0; i < 6; i++) (_ultimo >> (8 * i)) & 0xFF];
    return [...cola, ..._calcula(trama, cola)];
  }

  bool vale(List<int> trama, List<int> f, int sistema, int componente) {
    final bien = _calcula(trama, f.sublist(0, 7));
    var dif = 0;
    for (var i = 0; i < 6; i++) {
      dif |= bien[i] ^ f[7 + i];
    }
    if (dif != 0) return false;
    var t = 0;
    for (var i = 0; i < 6; i++) {
      t |= f[1 + i] << (8 * i);
    }
    final quien = f[0] << 16 | sistema << 8 | componente;
    final antes = _vistos[quien];
    // Hasta un minuto de desfase con uno nuevo; de uno conocido, solo hacia delante.
    if (antes == null ? t < _reloj() - 6000000 : t <= antes) return false;
    _vistos[quien] = t;
    return true;
  }
}

/// Convierte mensajes en bytes y al revés. Lo que llega puede venir cortado, sucio o ser de otro.
class Mavlink {
  Mavlink({this.sistema = 255, this.componente = 190, this.firma});

  final int sistema, componente;
  final Firma? firma;
  int _seq = 0;
  final _cola = <int>[];

  /// Tramas tiradas por estar rotas o sin firma válida.
  int rechazadas = 0;

  Uint8List codifica(String nombre, Map<String, Object> datos) {
    final f = _porNombre[nombre] ?? (throw ArgumentError('Mensaje desconocido: $nombre'));
    final b = ByteData(f.largo);
    for (final k in datos.keys) {
      if (!f.campos.any((c) => c.nombre == k)) throw ArgumentError('$nombre no tiene «$k».');
    }
    for (final c in f.campos) {
      final v = datos[c.nombre];
      if (v == null) continue;
      switch (c.tipo) {
        case 'b':
          b.setInt8(c.sitio, v as int);
        case 'B':
          b.setUint8(c.sitio, v as int);
        case 'h':
          b.setInt16(c.sitio, v as int, Endian.little);
        case 'H':
          b.setUint16(c.sitio, v as int, Endian.little);
        case 'i':
          b.setInt32(c.sitio, v as int, Endian.little);
        case 'I':
          b.setUint32(c.sitio, v as int, Endian.little);
        case 'Q':
          b.setUint32(c.sitio, (v as int) & 0xFFFFFFFF, Endian.little);
          b.setUint32(c.sitio + 4, v ~/ 0x100000000, Endian.little);
        case 'f':
          b.setFloat32(c.sitio, (v as num).toDouble(), Endian.little);
        case 'c':
          final s = latin1.encode(v as String);
          for (var i = 0; i < s.length && i < c.largo; i++) {
            b.setUint8(c.sitio + i, s[i]);
          }
      }
    }
    var carga = b.buffer.asUint8List();
    var n = carga.length;
    while (n > 1 && carga[n - 1] == 0) {
      n--; // MAVLink 2 no manda los ceros del final
    }
    carga = carga.sublist(0, n);
    final cuerpo = [
      n, firma == null ? 0 : 1, 0, _seq, sistema, componente, //
      f.id & 0xFF, (f.id >> 8) & 0xFF, (f.id >> 16) & 0xFF, ...carga,
    ];
    _seq = (_seq + 1) & 0xFF;
    final crc = crcMavlink([...cuerpo, f.extra]);
    final trama = [0xFD, ...cuerpo, crc & 0xFF, crc >> 8];
    return Uint8List.fromList([...trama, ...?firma?.firma(trama)]);
  }

  List<Mensaje> recibe(List<int> bytes) {
    _cola.addAll(bytes);
    final salida = <Mensaje>[];
    var i = 0;
    while (true) {
      while (i < _cola.length && _cola[i] != 0xFD && _cola[i] != 0xFE) {
        i++;
      }
      if (i + 3 > _cola.length) break;
      final v2 = _cola[i] == 0xFD, n = _cola[i + 1], firmada = v2 && _cola[i + 2] & 1 != 0;
      final cabecera = v2 ? 10 : 6;
      final total = cabecera + n + 2 + (firmada ? 13 : 0);
      if (v2 && _cola[i + 2] & ~1 != 0) {
        i++; // pide algo que no se conoce: el protocolo manda tirarla
        rechazadas++;
        continue;
      }
      if (i + total > _cola.length) break;
      final t = _cola.sublist(i, i + total);
      final id = v2 ? t[7] | t[8] << 8 | t[9] << 16 : t[5];
      final s = v2 ? t[5] : t[3], c = v2 ? t[6] : t[4];
      final f = _porId[id];
      if (f == null) {
        // No es nuestro. Sin su extra no se puede comprobar; se salta entero si detrás empieza
        // otra trama, y si no, byte a byte.
        final sigue = i + total == _cola.length || const [0xFD, 0xFE].contains(_cola[i + total]);
        i += sigue ? total : 1;
        continue;
      }
      final fin = cabecera + n;
      if (crcMavlink([...t.sublist(1, fin), f.extra]) != (t[fin] | t[fin + 1] << 8)) {
        rechazadas++;
        i++;
        continue;
      }
      i += total;
      if (firma case final k?) {
        if (!firmada || !k.vale(t.sublist(0, fin + 2), t.sublist(fin + 2), s, c)) {
          rechazadas++;
          continue;
        }
      }
      salida.add(Mensaje(f.nombre, _lee(f, t.sublist(cabecera, fin)), sistema: s, componente: c));
    }
    _cola.removeRange(0, i);
    return salida;
  }

  static Map<String, Object> _lee(_Forma f, List<int> carga) {
    final lleno = Uint8List(f.largo)
      ..setRange(0, carga.length < f.largo ? carga.length : f.largo, carga);
    final b = ByteData.sublistView(lleno);
    return {
      for (final c in f.campos)
        c.nombre: switch (c.tipo) {
          'b' => b.getInt8(c.sitio),
          'B' => b.getUint8(c.sitio),
          'h' => b.getInt16(c.sitio, Endian.little),
          'H' => b.getUint16(c.sitio, Endian.little),
          'i' => b.getInt32(c.sitio, Endian.little),
          'I' => b.getUint32(c.sitio, Endian.little),
          'Q' => b.getUint32(c.sitio, Endian.little) + b.getUint32(c.sitio + 4, Endian.little) * 0x100000000,
          'f' => b.getFloat32(c.sitio, Endian.little),
          _ => latin1.decode(lleno.sublist(c.sitio, c.sitio + c.largo)).split('\x00').first,
        }
    };
  }
}

/// Número, extra del CRC y bytes de un mensaje.
(int, int, int) formaMavlink(String nombre) {
  final f = _porNombre[nombre]!;
  return (f.id, f.extra, f.largo);
}
