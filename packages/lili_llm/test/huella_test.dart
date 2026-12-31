// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// La suma de un archivo tiene que ser la de verdad en cada procesador: con una mal
// hecha se borraría un modelo bueno. Pide LILI_LLM_LIB.

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lili_llm/huella.dart';

void main() {
  final falta = Platform.environment['LILI_LLM_LIB'] == null
      ? 'Falta LILI_LLM_LIB'
      : null;

  test('coincide con la de Dart en cualquier tamaño, con y sin instrucciones', () async {
    final tmp = await Directory.systemTemp.createTemp('huella ñ');
    addTearDown(() => tmp.delete(recursive: true));
    final f = File('${tmp.path}/módelo.gguf');
    final azar = Random(3);
    const mega = 1 << 20;
    for (final n in [0, 1, 55, 56, 63, 64, 65, 119, 120, 1000, mega - 1, mega, mega + 1, 3 * mega + 60]) {
      final b = Uint8List.fromList([for (var i = 0; i < n; i++) azar.nextInt(256)]);
      f.writeAsBytesSync(b);
      final bien = sha256.convert(b).toString();
      expect(await sha256Nativo(f.path), bien, reason: '$n bytes');
      expect(await sha256Nativo(f.path, simple: true), bien, reason: '$n bytes, simple');
    }
    expect(await sha256Nativo('${tmp.path}/no está'), isNull);
  }, skip: falta);
}
