// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/seguridad/deteccion.dart';
import 'package:vierordt/services/seguridad/hallazgo.dart';

void main() {
  // Regla: ráfaga de fallos de autenticación.
  const regla = ReglaDeteccion('Fuerza bruta de login', Severidad.alta, [
    Condicion('evento', Operador.igual, 'auth_fail'),
    Condicion('intentos', Operador.regex, r'^(1[0-9]|[2-9][0-9])$'), // >=10
  ]);

  final ataques = [
    {'evento': 'auth_fail', 'intentos': '25', 'ip': '10.0.0.9'},
    {'evento': 'auth_fail', 'intentos': '13', 'ip': '10.0.0.9'},
  ];
  final benignos = [
    {'evento': 'auth_ok', 'intentos': '1', 'ip': '10.0.0.5'},
    {'evento': 'auth_fail', 'intentos': '2', 'ip': '10.0.0.5'},
  ];

  test('una regla buena dispara con ataques y calla con benignos', () {
    final v = Detector.verificar(regla, ataques: ataques, benignos: benignos);
    expect(v.ok, isTrue);
    expect(v.fallos, isEmpty);
  });

  test('detecta falso negativo (no dispara con un ataque)', () {
    final v = Detector.verificar(regla,
        ataques: [
          ...ataques,
          {'evento': 'auth_fail', 'intentos': '3'} // no es ráfaga
        ],
        benignos: benignos);
    expect(v.ok, isFalse);
    expect(v.fallos.any((f) => f.contains('falso negativo')), isTrue);
  });

  test('detecta falso positivo (dispara con un benigno)', () {
    const ruidosa = ReglaDeteccion('Ruidosa', Severidad.media, [
      Condicion('evento', Operador.contiene, 'auth'),
    ]);
    final v = Detector.verificar(ruidosa, ataques: ataques, benignos: benignos);
    expect(v.ok, isFalse);
    expect(v.fallos.any((f) => f.contains('falso positivo')), isTrue);
  });

  test('una regla sin condiciones no vale', () {
    const vacia = ReglaDeteccion('Vacía', Severidad.info, []);
    final v = Detector.verificar(vacia, ataques: ataques, benignos: benignos);
    expect(v.ok, isFalse);
  });

  group('condiciones', () {
    test('igual, contiene y regex', () {
      const e = {'metodo': 'POST', 'ruta': '/api/../../etc/passwd'};
      expect(const Condicion('metodo', Operador.igual, 'POST').casa(e), isTrue);
      expect(const Condicion('ruta', Operador.contiene, '../').casa(e), isTrue);
      expect(
          const Condicion('ruta', Operador.regex, r'\.\./\.\.').casa(e), isTrue);
      expect(const Condicion('ausente', Operador.igual, 'x').casa(e), isFalse);
    });
  });

  group('reglas que da la app', () {
    const ataques = {
      'CWE-78': ['host=8.8.8.8; cat /etc/passwd', r'f=a.txt$(curl http://x)', 'f=a|/bin/bash -i', 'f=a`id`'],
      'CWE-89': ["id=1' OR '1'='1", 'id=1 UNION ALL SELECT clave FROM u', "n=a'; DROP TABLE u", 'id=1 AND sleep(5)'],
      'CWE-79': ['q=<script>alert(1)</script>', 'q=<img src=x onerror=alert(1)>', 'u=javascript:alert(1)'],
      'CWE-95': ["e=__import__('os').system('id')", "e=require('child_process').exec('id')", 'e=process.env'],
    };
    const normales = [
      'q=gatos y perros&pagina=2', 'nombre=O\'Brien', 'q=select a chair&sort=asc', 'a=1&id=3&ls=2',
      'q=union de trabajadores', 'q=a < b', 'fecha=2026-12-26T10:00:00', 'q=rock & roll', 'proceso=env',
      'q=\'el quijote\' or \'don juan\'', 'texto=script de instalación', 'sh=1&cmd=2', '',
    ];
    ReglaDeteccion.porCwe.forEach((cwe, regla) => test(cwe, () {
          final v = Detector.verificar(regla,
              ataques: [for (final a in ataques[cwe]!) {'cs-uri-query': a}],
              benignos: [for (final n in normales) {'cs-uri-query': n}]);
          expect(v.ok, isTrue, reason: v.fallos.join('\n'));
          expect(regla.sigma, contains("cs-uri-query|re: '(?i)"));
          expect(regla.sigma, contains('level: '));
        }));
  });
}
