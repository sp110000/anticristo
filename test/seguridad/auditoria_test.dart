// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/seguridad/auditoria.dart';
import 'package:vierordt/services/seguridad/cve.dart';
import 'package:vierordt/services/seguridad/hallazgo.dart';

void main() {
  const pack = '''
  {"version":"t","fecha":"2026-12-01T00:00:00Z","entradas":[
    {"id":"CVE-2021-23337","paquete":"lodash","ecosistema":"npm",
     "introducida":"0.0.0","corregida":"4.17.21","severidad":"alta",
     "cwe":"CWE-77","descripcion":"Inyección en lodash."}]}''';

  test('agrega código, configuración y dependencias en un informe', () {
    final a = AuditoriaSeguridad(cve: CvePack.deJson(pack));
    final inf = a.revisar({
      'src/app.js': "const _ = require('lodash');\nconst r = eval(x);\n",
      'package.json': '{"dependencies":{"lodash":"4.17.20"}}',
      'Dockerfile': 'FROM node:latest\nCMD ["node"]\n',
    });
    final reglas = inf.hallazgos.map((h) => h.regla).toSet();
    expect(reglas, contains('js-eval')); // SAST
    expect(reglas, contains('CVE-2021-23337')); // SCA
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
    expect(reglas.any((r) => r.startsWith('CVE')), isFalse);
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
    final cve = inf.hallazgos.firstWhere((h) => h.regla == 'CVE-2021-23337');
    expect(cve.estado, EstadoHallazgo.duda);
  });
}
