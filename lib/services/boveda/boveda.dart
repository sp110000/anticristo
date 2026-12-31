// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/boveda/boveda.dart
//
// Cifra lo que se guarda de las conversaciones. La clave es una por instalación y
// no está con los datos: la custodia el sistema (custodia.dart). Sin Flutter:
// también la usa la terminal.
//
// Nada se pierde por esto. Lo escrito antes de cifrar se sigue leyendo. Y si el
// sistema no da la clave de siempre no se inventa otra: se guarda en claro, se dice
// en «Mi LILI» y se cifra en cuanto la clave vuelve.

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/dart.dart';
import 'package:cryptography/cryptography.dart';
import 'package:logging/logging.dart';

/// Dónde está la clave.
enum Guarda {
  /// Aún no se ha pedido, o no hay quien la guarde (las pruebas).
  ninguna,

  /// En el sistema: solo la da a quien ha entrado en este equipo.
  sistema,

  /// En un archivo que solo lee este usuario: el sistema no tiene dónde guardarla.
  archivo,

  /// Hay clave, pero el sistema no la ha dado.
  bloqueada,
}

/// Da la clave de siempre o, si nunca la hubo o se pide [nueva], crea una. Lanza
/// [ClaveInaccesible] si la hay y no se puede leer.
typedef Custodia = Future<(Uint8List, Guarda)> Function({bool nueva});

class ClaveInaccesible implements Exception {
  final String motivo;
  const ClaveInaccesible(this.motivo);
  @override
  String toString() => motivo;
}

Uint8List claveNueva() {
  final r = Random.secure();
  return Uint8List.fromList([for (var i = 0; i < 32; i++) r.nextInt(256)]);
}

class Boveda {
  Boveda();
  static final Boveda instance = Boveda();
  static final _log = Logger('Boveda');
  static const ilegible = 'No se puede leer: falta la clave que lo cifró.';

  /// Quién guarda la clave. Sin nadie, no se cifra.
  Custodia? custodia;

  Guarda _guarda = Guarda.ninguna;
  Guarda get guarda => _guarda;
  String motivo = '';

  SecretKeyData? _clave;
  bool get cifra => _clave != null;
  bool get bloqueada => _guarda == Guarda.bloqueada;

  Future<void>? _abierta;

  /// Pide la clave, una vez. No falla: mira [guarda].
  Future<void> abre() => _abierta ??= _abre();

  /// Vuelve a pedirla.
  Future<void> reintenta() => _abierta = _abre();

  /// Empieza con otra clave. Lo cifrado con la anterior deja de poder leerse.
  Future<void> cambiaClave() => _abierta = _abre(nueva: true);

  Future<void> _abre({bool nueva = false}) async {
    final c = custodia;
    if (c == null) {
      _clave = null;
      _guarda = Guarda.ninguna;
      return;
    }
    try {
      final (clave, guarda) = await c(nueva: nueva);
      if (clave.length != 32) throw const ClaveInaccesible('La clave guardada está dañada.');
      _clave = SecretKeyData(clave);
      _guarda = guarda;
      motivo = '';
    } catch (e) {
      _clave = null;
      _guarda = Guarda.bloqueada;
      motivo = e is ClaveInaccesible ? e.motivo : '${e.runtimeType}';
      _log.warning('Sin la clave de las conversaciones: $motivo');
    }
  }

  // XChaCha20-Poly1305: con 24 bytes de nonce al azar no hay que llevar la cuenta.
  static const _metodo = DartXchacha20.poly1305Aead();
  static const _marca = 'lili1:';
  static final _aad = ascii.encode(_marca);
  static final _forma = RegExp(r'^lili1:[A-Za-z0-9_-]{54,}=*$');

  static bool cifrado(String s) => s.startsWith(_marca) && _forma.hasMatch(s);

  /// [texto] cifrado, o tal cual si no hay clave.
  String cierra(String texto) {
    final k = _clave;
    if (k == null) return texto;
    final caja = _metodo.encryptSync(utf8.encode(texto),
        secretKey: k, nonce: _metodo.newNonce(), aad: _aad);
    return _marca + base64Url.encode(caja.concatenation());
  }

  /// Lo que se guardó con [cierra]. Lo que no va cifrado se devuelve igual; lo que
  /// no se puede descifrar, `null`.
  String? abreTexto(String guardado) {
    if (!cifrado(guardado)) return guardado;
    final k = _clave;
    if (k == null) return null;
    try {
      final caja = SecretBox.fromConcatenation(
          base64Url.decode(guardado.substring(_marca.length)),
          nonceLength: 24, macLength: 16, copy: false);
      return utf8.decode(_metodo.decryptSync(caja, secretKey: k, aad: _aad));
    } on SecretBoxAuthenticationError {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// `true` si [anterior] está cifrado y ahora no se puede leer porque el sistema no
  /// da la clave: pisarlo lo perdería.
  bool protege(String? anterior) => bloqueada && anterior != null && cifrado(anterior);
}
