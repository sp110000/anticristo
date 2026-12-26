// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/enlace/emparejamiento.dart
//
// Cómo se reconocen el PC y el teléfono. El PC enseña un código de un solo uso que la
// persona escribe en el teléfono. Ninguno lo envía: cada uno demuestra que lo sabe con
// una huella que incluye el certificado que ve. Quien se ponga en medio tiene otro
// certificado, y las huellas no cuadran.

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

final _azar = Random.secure();
String azarHex(int bytes) => List.generate(
    bytes, (_) => _azar.nextInt(256).toRadixString(16).padLeft(2, '0')).join();

/// Sin letras que se confundan (I, L, O, U). Doce son 60 bits.
const _letras = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

String _limpio(String codigo) => codigo.toUpperCase()
    .replaceAll('O', '0').replaceAll(RegExp('[IL]'), '1')
    .replaceAll(RegExp('[^0-9A-Z]'), '');

/// Prueba de que [quien] sabe el código, atada a esta conexión.
String pruebaDe(String codigo, String quien, String nonce, String huella, [String extra = '']) =>
    '${Hmac(sha256, utf8.encode(_limpio(codigo))).convert(utf8.encode('$quien\n$nonce\n$huella\n$extra'))}';

/// Compara sin que el tiempo diga en qué letra difieren.
bool igual(String a, String b) {
  var d = a.length ^ b.length;
  for (var i = 0; i < min(a.length, b.length); i++) {
    d |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return d == 0;
}

/// La ventana de emparejamiento del PC: un código, cinco minutos, cinco intentos.
class Emparejador {
  final DateTime Function() _ahora;
  Emparejador([this._ahora = DateTime.now]);

  static const duracion = Duration(minutes: 5);
  String? _codigo;
  DateTime? _fin;
  var _intentos = 0;

  bool get abierto => _codigo != null && _ahora().isBefore(_fin!);

  String abrir() {
    final c = List.generate(12, (_) => _letras[_azar.nextInt(32)]).join();
    _codigo = c;
    _fin = _ahora().add(duracion);
    _intentos = 0;
    return '${c.substring(0, 4)}-${c.substring(4, 8)}-${c.substring(8)}';
  }

  void cerrar() => _codigo = null;

  /// El código, si [prueba] demuestra que el teléfono lo sabe. Sirve una vez.
  String? comprobar(String nonce, String huella, String prueba) {
    if (!abierto || nonce.length < 32) return null;
    final c = _codigo!;
    if (igual(prueba, pruebaDe(c, 'telefono', nonce, huella))) {
      cerrar();
      return c;
    }
    if (++_intentos >= 5) cerrar();
    return null;
  }
}

typedef Equipo = ({String id, String nombre, DateTime alta});

/// Los teléfonos con permiso. De cada clave solo se guarda la huella.
class Equipos {
  final File _archivo;
  final _lista = <String, Equipo>{}; // huella de la clave → equipo
  Equipos(Directory carpeta) : _archivo = File(p.join(carpeta.path, 'equipos.json')) {
    if (!_archivo.existsSync()) return;
    for (final e in jsonDecode(_archivo.readAsStringSync()) as List) {
      _lista[e['clave'] as String] = (id: e['id'] as String,
          nombre: e['nombre'] as String, alta: DateTime.parse(e['alta'] as String));
    }
  }

  List<Equipo> get todos => _lista.values.toList();

  String autorizar(String nombre) {
    final clave = azarHex(32);
    final corto = nombre.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ').trim();
    _lista[_huella(clave)] = (id: azarHex(8),
        nombre: corto.isEmpty ? 'Teléfono' : corto.substring(0, min(40, corto.length)),
        alta: DateTime.now());
    _guardar();
    return clave;
  }

  Equipo? de(String clave) => _lista[_huella(clave)];

  void retirar(String id) {
    _lista.removeWhere((_, e) => e.id == id);
    _guardar();
  }

  static String _huella(String clave) => '${sha256.convert(utf8.encode(clave))}';

  void _guardar() => escribirPrivado(_archivo, jsonEncode([
        for (final MapEntry(:key, :value) in _lista.entries)
          {'clave': key, 'id': value.id, 'nombre': value.nombre, 'alta': value.alta.toIso8601String()},
      ]));
}

/// Escribe de una vez y, donde se puede, solo para esta persona.
void escribirPrivado(File f, String texto) {
  f.parent.createSync(recursive: true);
  final tmp = File('${f.path}.tmp')..writeAsStringSync('');
  if (Platform.isLinux || Platform.isMacOS) {
    Process.runSync('chmod', ['600', tmp.path]);
  }
  tmp
    ..writeAsStringSync(texto, flush: true)
    ..renameSync(f.path);
}
