// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/seguridad/cve.dart';
import 'package:vierordt/services/seguridad/dependencias.dart';
import 'package:vierordt/services/seguridad/hallazgo.dart';

void main() {
  const pack = '''
  {
    "version": "2026.12",
    "fecha": "2026-12-01T00:00:00Z",
    "entradas": [
      {"id": "CVE-2021-23337", "paquete": "lodash", "ecosistema": "npm",
       "introducida": "0.0.0", "corregida": "4.17.21", "severidad": "alta",
       "cwe": "CWE-77", "descripcion": "Inyección de comandos en lodash."},
      {"id": "CVE-2020-8116", "paquete": "requests", "ecosistema": "pip",
       "introducida": "2.0.0", "corregida": "2.20.0", "severidad": "media",
       "cwe": "CWE-20", "descripcion": "Problema en requests."}
    ]
  }''';

  final cve = CvePack.deJson(pack);
  final revisor = RevisorDependencias(cve);

  group('comparación de versiones', () {
    test('ordena bien', () {
      expect(Version.comparar('1.2.3', '1.2.4'), lessThan(0));
      expect(Version.comparar('1.10.0', '1.9.9'), greaterThan(0));
      expect(Version.comparar('2.0.0', '2.0.0'), 0);
      expect(Version.comparar('4.17.20', '4.17.21'), lessThan(0));
    });
  });

  group('rango de afectación', () {
    final v = cve.entradas.first; // lodash <4.17.21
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
      expect(h.single.regla, 'CVE-2021-23337');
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
      expect(h.single.descripcion, contains('alcance dudoso'));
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

  test('antigüedad del paquete de CVE', () {
    expect(cve.antiguedadDias(DateTime.parse('2026-12-26T00:00:00Z')),
        greaterThan(20));
  });
}
