// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/seguridad/hallazgo.dart';
import 'package:vierordt/services/seguridad/verja.dart';

/// Doble del motor: devuelve lo que le digan, para probar solo la lógica de la
/// verja sin modelo ni ejecución real.
class _MotorFake implements MotorVerja {
  final String? poc;
  final bool disparaEnActual;
  final bool disparaEnArreglo;
  final Map<String, String>? arreglo;
  final bool pasan;
  _MotorFake({
    this.poc = 'test_poc',
    this.disparaEnActual = true,
    this.disparaEnArreglo = false,
    this.arreglo = const {'a.js': 'seguro'},
    this.pasan = true,
  });

  @override
  Future<String?> generarPoc(Hallazgo h, Map<String, String> c) async => poc;

  @override
  Future<bool> disparaPoc(String poc, Map<String, String> c) async =>
      c.values.first == 'seguro' ? disparaEnArreglo : disparaEnActual;

  @override
  Future<Map<String, String>?> generarArreglo(
          Hallazgo h, Map<String, String> c) async =>
      arreglo;

  @override
  Future<bool> pruebasPasan(Map<String, String> c) async => pasan;
}

void main() {
  const hallazgo = Hallazgo(
    regla: 'js-eval',
    cwe: 'CWE-95',
    severidad: Severidad.alta,
    estado: EstadoHallazgo.sinProbar,
    archivo: 'a.js',
    linea: 1,
    fragmento: 'eval(x)',
    descripcion: 'd',
    arreglo: 'a',
  );
  final codigo = {'a.js': 'eval(x)'};

  test('sin PoC generable → queda sin probar', () async {
    final r = await Verja(_MotorFake(poc: null)).verificar(hallazgo, codigo);
    expect(r.hallazgo.estado, EstadoHallazgo.sinProbar);
    expect(r.arregloVerificado, isFalse);
  });

  test('el PoC no dispara → baja a duda (posible falso positivo)', () async {
    final r = await Verja(_MotorFake(disparaEnActual: false))
        .verificar(hallazgo, codigo);
    expect(r.hallazgo.estado, EstadoHallazgo.duda);
    expect(r.motivo, contains('falso positivo'));
  });

  test('PoC dispara y el arreglo lo cierra sin romper → verificado', () async {
    final r = await Verja(_MotorFake()).verificar(hallazgo, codigo);
    expect(r.hallazgo.estado, EstadoHallazgo.confirmada);
    expect(r.arregloVerificado, isTrue);
    expect(r.arreglo, {'a.js': 'seguro'});
  });

  test('el arreglo no cierra el hueco → confirmada, sin verificar', () async {
    final r = await Verja(_MotorFake(disparaEnArreglo: true))
        .verificar(hallazgo, codigo);
    expect(r.hallazgo.estado, EstadoHallazgo.confirmada);
    expect(r.arregloVerificado, isFalse);
    expect(r.motivo, contains('NO cierra'));
  });

  test('el arreglo rompe pruebas → rechazado', () async {
    final r =
        await Verja(_MotorFake(pasan: false)).verificar(hallazgo, codigo);
    expect(r.arregloVerificado, isFalse);
    expect(r.motivo, contains('rompe pruebas'));
  });

  test('sin arreglo propuesto → confirmada pero sin cura', () async {
    final r = await Verja(_MotorFake(arreglo: null)).verificar(hallazgo, codigo);
    expect(r.hallazgo.estado, EstadoHallazgo.confirmada);
    expect(r.arregloVerificado, isFalse);
    expect(r.motivo, contains('sin arreglo'));
  });

  test('un secreto ya confirmado salta el PoC y solo exige no romper', () async {
    final secreto = hallazgo.con(EstadoHallazgo.confirmada);
    final r = await Verja(_MotorFake(poc: null)).verificar(secreto, codigo);
    // Aunque no haya PoC, al estar confirmado pasa al arreglo.
    expect(r.hallazgo.estado, EstadoHallazgo.confirmada);
    expect(r.arregloVerificado, isTrue);
  });
}
