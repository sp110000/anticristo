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
}
