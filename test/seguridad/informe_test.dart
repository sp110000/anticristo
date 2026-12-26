// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

// El informe de `anticristo-code seguridad`.
import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/js_local.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/seguridad/cve.dart';
import 'package:vierordt/services/seguridad/informe.dart';

void main() {
  test('lo confirmado primero, sin enseñar credenciales', () async {
    final repo = MemoryRepo({
      'src/a.js': 'module.exports = (t) => eval(t);\n',
      'src/k.js': "const k = 'AKIA1234567890ABCDEF';\n",
      'package.json': '{"dependencies":{"minimist":"1.2.0"}}',
    });
    final cve = CvePack.deBytes(File(CvePack.recurso).readAsBytesSync());
    final (texto, confirmados) = await InformeTexto.de(repo, cve);
    expect(confirmados, JsLocal.disponible ? 2 : 1);
    expect(texto, startsWith('CONFIRMADO'));
    expect(texto, isNot(contains('AKIA')));
    expect(texto, contains('minimist 1.2.0 tiene'));
    expect(texto, contains('Tu código no lo importa'));
    if (JsLocal.disponible) expect(texto, contains('es vulnerable: se ejecuta como código'));
    expect(texto, contains('Archivos revisados: 3'));
  });

  test('sin el paquete de avisos lo dice', () async {
    final (texto, confirmados) = await InformeTexto.de(MemoryRepo({'a.js': 'let x;\n'}), null);
    expect(confirmados, 0);
    expect(texto, contains('Las dependencias no se han revisado'));
  });
}
