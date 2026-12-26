// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/seguridad/auditoria.dart';
import 'package:vierordt/services/seguridad/cve.dart';
import 'package:vierordt/services/seguridad/hallazgo.dart';

void main() {
  const pack = '''
  {"fecha": "2026-12-01", "fuente": "prueba", "ecosistemas": {
    "npm": {"lodash": [
      ["CVE-2021-23337", 3, "CWE-77", "Command Injection in lodash", [["0", "4.17.21", null]]],
      ["CVE-2020-8203", 2, "CWE-1321", "Prototype pollution", [["3.7.0", "4.17.19", null]]]]},
    "pip": {"requests": [
      ["CVE-2020-8116", 2, "CWE-20", "Problem", [["2.0.0", "2.20.0", null]]]]}}}''';

  test('agrega código, configuración y dependencias en un informe', () {
    final a = AuditoriaSeguridad(cve: CvePack.deJson(pack));
    final inf = a.revisar({
      'src/app.js': "const _ = require('lodash');\nconst r = eval(x);\n",
      'package.json': '{"dependencies":{"lodash":"4.17.20"}}',
      'Dockerfile': 'FROM node:latest\nCMD ["node"]\n',
    });
    final reglas = inf.hallazgos.map((h) => h.regla).toSet();
    expect(reglas, contains('js-eval')); // SAST
    expect(reglas, contains('dependencia-lodash')); // SCA
    expect(reglas, contains('docker-latest')); // hardening
  });

  test('sin paquete de CVE no revisa dependencias, pero sí lo demás', () {
    final a = AuditoriaSeguridad();
    final inf = a.revisar({
      'package.json': '{"dependencies":{"lodash":"4.17.20"}}',
      'src/a.js': 'eval(x);\n',
    });
    final reglas = inf.hallazgos.map((h) => h.regla).toSet();
    expect(reglas, contains('js-eval'));
    expect(reglas.any((r) => r.startsWith('dependencia')), isFalse);
  });

  test('el informe resume por estado y gravedad', () {
    final a = AuditoriaSeguridad();
    final inf = a.revisar({
      'k.js': 'const k = "AKIA1234567890ABCDEF";\n', // confirmada/crítica
      'a.js': 'eval(x);\n', // sinProbar/alta
    });
    expect(inf.porEstado[EstadoHallazgo.confirmada], greaterThanOrEqualTo(1));
    expect(inf.confirmados.first.severidad, Severidad.critica);
    expect(inf.hayCritico, isTrue);
  });

  test('alcance: lodash vulnerable pero sin usar queda en duda', () {
    final a = AuditoriaSeguridad(cve: CvePack.deJson(pack));
    final inf = a.revisar({
      'package.json': '{"dependencies":{"lodash":"4.17.20"}}',
      'src/a.js': 'console.log("sin lodash");\n',
    });
    final cve = inf.hallazgos.firstWhere((h) => h.regla == 'dependencia-lodash');
    expect(cve.estado, EstadoHallazgo.duda);
  });
}
