// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/enlace/certificado.dart
//
// Certificado propio del PC. No lo avala nadie: el teléfono guarda su huella al
// emparejarse y desde entonces no acepta otro.

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:pointycastle/asn1.dart';
import 'package:pointycastle/export.dart';

typedef Certificado = ({String cadena, String clave});

String huellaDe(List<int> der) => '${c.sha256.convert(der)}';

Certificado crearCertificado() {
  final azar = Random.secure();
  final fortuna = FortunaRandom()
    ..seed(KeyParameter(Uint8List.fromList(List.generate(32, (_) => azar.nextInt(256)))));
  final curva = ECCurve_secp256r1();
  final par = (ECKeyGenerator()
        ..init(ParametersWithRandom(ECKeyGeneratorParameters(curva), fortuna)))
      .generateKeyPair();
  final d = par.privateKey.d!, q = par.publicKey.Q!.getEncoded(false);

  ASN1ObjectIdentifier oid(String s) => ASN1ObjectIdentifier.fromIdentifierString(s);
  ASN1Sequence sec(List<ASN1Object> e) => ASN1Sequence(elements: e);
  final algoritmo = sec([oid('1.2.840.10045.4.3.2')]); // ecdsa-with-SHA256
  final nombre = sec([
    ASN1Set(elements: [sec([oid('2.5.4.3'), ASN1UTF8String(utf8StringValue: 'Intelligence')])]),
  ]);
  final hoy = DateTime.now().toUtc();
  final datos = sec([
    _etiqueta(0xa0, ASN1Integer(BigInt.two)),
    ASN1Integer(_entero(List.generate(16, (_) => azar.nextInt(256))) >> 1 | BigInt.one),
    algoritmo,
    nombre,
    sec([
      ASN1UtcTime(hoy.subtract(const Duration(days: 1))),
      ASN1UtcTime(DateTime.utc(min(hoy.year + 10, 2049), 1, 1)),
    ]),
    nombre,
    sec([
      sec([oid('1.2.840.10045.2.1'), oid('1.2.840.10045.3.1.7')]),
      ASN1BitString(stringValues: q),
    ]),
  ]);
  final firma = (ECDSASigner(SHA256Digest())
        ..init(true, ParametersWithRandom(PrivateKeyParameter(par.privateKey), fortuna)))
      .generateSignature(datos.encode()) as ECSignature;
  final cert = sec([
    datos,
    algoritmo,
    ASN1BitString(stringValues: sec([ASN1Integer(firma.r), ASN1Integer(firma.s)]).encode()),
  ]);
  final secreto = Uint8List(32);
  for (var i = 31, x = d; i >= 0; i--, x >>= 8) {
    secreto[i] = (x & BigInt.from(255)).toInt();
  }
  final clave = sec([
    ASN1Integer(BigInt.one),
    ASN1OctetString(octets: secreto),
    _etiqueta(0xa0, oid('1.2.840.10045.3.1.7')),
    _etiqueta(0xa1, ASN1BitString(stringValues: q)),
  ]);
  return (
    cadena: _pem('CERTIFICATE', cert.encode()),
    clave: _pem('EC PRIVATE KEY', clave.encode()),
  );
}

BigInt _entero(List<int> b) =>
    b.fold(BigInt.zero, (n, x) => n << 8 | BigInt.from(x));

ASN1Object _etiqueta(int etiqueta, ASN1Object dentro) {
  final v = dentro.encode();
  return ASN1Object(tag: etiqueta)
    ..valueBytes = v
    ..valueByteLength = v.length;
}

String _pem(String tipo, Uint8List der) {
  final b = base64.encode(der);
  return [
    '-----BEGIN $tipo-----',
    for (var i = 0; i < b.length; i += 64) b.substring(i, min(i + 64, b.length)),
    '-----END $tipo-----\n',
  ].join('\n');
}
