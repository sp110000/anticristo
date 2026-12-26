// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/seguridad/cve.dart';
import 'package:vierordt/services/seguridad/dependencias.dart';
import 'package:vierordt/services/seguridad/hallazgo.dart';

void main() {
  const pack = '''
  {"fecha": "2026-12-01", "fuente": "prueba", "ecosistemas": {
    "npm": {"lodash": [
      ["CVE-2021-23337", 3, "CWE-77", "Command Injection in lodash", [["0", "4.17.21", null]]],
      ["CVE-2020-8203", 2, "CWE-1321", "Prototype pollution", [["3.7.0", "4.17.19", null]]]]},
    "pip": {"requests": [
      ["CVE-2020-8116", 2, "CWE-20", "Problem", [["2.0.0", "2.20.0", null]]]]}}}''';

  final cve = CvePack.deJson(pack);
  final revisor = RevisorDependencias(cve);

  group('comparación de versiones', () {
    test('ordena bien', () {
      expect(Version.comparar('1.2.3', '1.2.4'), lessThan(0));
      expect(Version.comparar('1.10.0', '1.9.9'), greaterThan(0));
      expect(Version.comparar('2.0.0', '2.0.0'), 0);
      expect(Version.comparar('4.17.20', '4.17.21'), lessThan(0));
      expect(Version.comparar('1.0.0-beta.2', '1.0.0'), lessThan(0));
      expect(Version.comparar('1.0.0-beta.2', '1.0.0-beta.10'), lessThan(0));
      expect(Version.comparar('1.0rc1', '1.0'), lessThan(0));
      expect(Version.comparar('1.0.post1', '1.0'), greaterThan(0));
      expect(Version.comparar('2.0', '2.0.0'), 0);
      expect(Version.comparar('1!2.0', '3.0'), lessThan(0));
    });
  });

  group('rango de afectación', () {
    final v = cve.paraPaquete('npm', 'lodash').first; // <4.17.21
    test('afecta por debajo de la corregida', () {
      expect(v.afecta('4.17.20'), isTrue);
      expect(v.afecta('4.17.21'), isFalse);
      expect(v.afecta('5.0.0'), isFalse);
    });
  });

  group('lectura de manifiestos', () {
    test('package.json', () {
      final (eco, deps) = RevisorDependencias.leer('package.json',
          '{"dependencies":{"lodash":"^4.17.20","left-pad":"1.0.0"}}');
      expect(eco, 'npm');
      expect(deps.firstWhere((d) => d.nombre == 'lodash').exacta, isFalse);
      expect(deps.firstWhere((d) => d.nombre == 'left-pad').exacta, isTrue);
    });

    test('requirements.txt', () {
      final (eco, deps) =
          RevisorDependencias.leer('requirements.txt', 'requests==2.19.0\n# nota\n');
      expect(eco, 'pip');
      expect(deps.single.version, '2.19.0');
    });

    test('pubspec.lock', () {
      final (eco, deps) = RevisorDependencias.leer('pubspec.lock',
          'packages:\n  http:\n    dependency: "direct main"\n    version: "0.13.0"\n');
      expect(eco, 'pub');
      expect(deps.single.nombre, 'http');
      expect(deps.single.version, '0.13.0');
    });
  });

  group('revisión con CVE', () {
    test('marca una dependencia vulnerable que se usa', () {
      final h = revisor.revisar(
        {'package.json': '{"dependencies":{"lodash":"4.17.20"}}'},
        codigoFuente: "const _ = require('lodash');",
      );
      expect(h.single.descripcion, contains('CVE-2021-23337'));
      expect(h.single.estado, EstadoHallazgo.confirmada);
      expect(h.single.arreglo, contains('4.17.21'));
    });

    test('alcance: si no se usa, baja a duda y menos gravedad', () {
      final h = revisor.revisar(
        {'package.json': '{"dependencies":{"lodash":"4.17.20"}}'},
        codigoFuente: "console.log('nada que ver');",
      );
      expect(h.single.estado, EstadoHallazgo.duda);
      expect(h.single.severidad, Severidad.media); // bajó de alta
      expect(h.single.descripcion, contains('no lo importa'));
    });

    test('una versión ya corregida no se marca', () {
      final h = revisor.revisar(
          {'package.json': '{"dependencies":{"lodash":"4.17.21"}}'},
          codigoFuente: "require('lodash')");
      expect(h, isEmpty);
    });

    test('un rango (no exacto) nunca sale confirmado', () {
      final h = revisor.revisar(
          {'package.json': '{"dependencies":{"lodash":"^4.17.20"}}'},
          codigoFuente: "require('lodash')");
      expect(h.single.estado, EstadoHallazgo.duda);
    });
  });

  test('archivos .lock: npm, yarn, poetry y uv', () {
    List<String> leer(String r, String t) =>
        [for (final d in RevisorDependencias.leer(r, t).$2) '${d.nombre} ${d.version}'];
    expect(leer('package-lock.json', '{"packages":{"":{"version":"1.0.0"},'
        '"node_modules/lodash":{"version":"4.17.20"},'
        '"node_modules/a/node_modules/@x/y":{"version":"2.0.0"}}}'), ['lodash 4.17.20', '@x/y 2.0.0']);
    expect(leer('package-lock.json', '{"dependencies":{"a":{"version":"1.0.0",'
        '"dependencies":{"b":{"version":"2.0.0"}}}}}'), ['a 1.0.0', 'b 2.0.0']);
    expect(leer('yarn.lock', '# yarn\n\n"@x/y@^2.0.0":\n  version "2.1.0"\n  resolved "u"\n\n'
        'lodash@^4.0.0, lodash@^4.1.0:\n  version "4.17.20"\n'), ['@x/y 2.1.0', 'lodash 4.17.20']);
    expect(leer('api/poetry.lock', '[[package]]\nname = "requests"\nversion = "2.19.0"\n'),
        ['requests 2.19.0']);
  });

  test('con .lock no se repite el rango del manifiesto', () {
    final h = revisor.revisar({
      'package.json': '{"dependencies":{"lodash":"^4.17.0"}}',
      'package-lock.json': '{"packages":{\n"node_modules/lodash":{"version":"4.17.20"}}}',
    });
    expect(h.single.archivo, 'package-lock.json');
    expect(h.single.linea, 2);
  });

  test('el paquete que va en la app', () {
    final p = CvePack.deBytes(File(CvePack.recurso).readAsBytesSync());
    expect(p.fecha.year, greaterThanOrEqualTo(2026));
    bool tiene(String eco, String n, String v, String id) =>
        p.paraPaquete(eco, n).any((x) => x.id == id && x.afecta(v));
    expect(tiene('npm', 'lodash', '4.17.20', 'CVE-2021-23337'), isTrue);
    expect(tiene('npm', 'lodash', '4.17.21', 'CVE-2021-23337'), isFalse);
    expect(tiene('pip', 'PyYAML', '5.3', 'CVE-2020-14343'), isTrue);
    expect(tiene('pip', 'PyYAML', '6.0', 'CVE-2020-14343'), isFalse);
    expect(tiene('pub', 'http', '0.13.0', 'CVE-2020-35669'), isTrue);
  });

  test('antigüedad del paquete de CVE', () {
    expect(cve.antiguedadDias(DateTime.parse('2026-12-26T00:00:00Z')),
        greaterThan(20));
  });
}
