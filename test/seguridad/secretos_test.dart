// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/code/filtro_fuentes.dart';
import 'package:vierordt/services/seguridad/auditor.dart';
import 'package:vierordt/services/seguridad/hallazgo.dart';
import 'package:vierordt/services/seguridad/secretos.dart';

void main() {
  List<Hallazgo> en(String texto) =>
      Secretos.enLinea('cfg.js', 1, texto).toList();

  group('formatos inequívocos → confirmada', () {
    test('clave de acceso de AWS', () {
      final h = en('const k = "AKIA1234567890ABCDEF";');
      expect(h.single.estado, EstadoHallazgo.confirmada);
      expect(h.single.cwe, 'CWE-798');
    });

    test('token de GitHub', () {
      final h = en('TOKEN=ghp_0123456789abcdefghijklmnopqrstuvwxyzAB');
      expect(h.single.regla, 'github-token');
      expect(h.single.estado, EstadoHallazgo.confirmada);
    });

    test('bloque de clave privada', () {
      final h = en('-----BEGIN RSA PRIVATE KEY-----');
      expect(h.single.estado, EstadoHallazgo.confirmada);
    });
  });

  group('alta entropía → duda, no confirmada', () {
    test('contraseña asignada con cadena aleatoria', () {
      final h = en('const password = "Gx9\$kLm2Qp7Zt4Wv8Rn";');
      expect(h.single.estado, EstadoHallazgo.duda);
    });

    test('valores de ejemplo no se marcan', () {
      expect(en('api_key = "your-api-key-here-xxxx"'), isEmpty);
      expect(en('password = "changeme12345"'), isEmpty);
    });

    test('palabra corriente asignada no dispara', () {
      // Baja entropía: no parece un secreto.
      expect(en('password = "aaaaaaaaaaaa"'), isEmpty);
    });
  });

  group('no molesta donde no toca', () {
    test('en una prueba suele ser inventada', () {
      final h = Secretos.enLinea('test/a_test.dart', 1, "const k = 'AKIA1234567890ABCDEF';").single;
      expect(h.estado, EstadoHallazgo.duda);
      expect(h.descripcion, contains('Está en una prueba'));
    });
    test('línea comentada', () {
      expect(en('// const k = "AKIA1234567890ABCDEF";'), isEmpty);
    });
  });

  test('una credencial tapada se sigue detectando, y no se lee', () {
    const partes = {
      'aws-access-key': 'AKIA' 'Q7ZK2LW9XC4VB8NM',
      'github-token': 'ghp_' 'a1B2c3D4e5F6g7H8i9J0k1L2m3N4o5P6q7R8',
      'clave-sk': 'sk-' 'proj-a1B2c3D4e5F6g7H8i9J0k1L2m3N4',
      'clave-privada': '-----BEGIN RSA PRIVATE KEY-----\nMIIEabc+/=\n-----END RSA PRIVATE KEY-----',
    };
    partes.forEach((regla, valor) {
      final texto = 'a = 1\nk = """$valor"""\nb = 2\n';
      expect(FiltroFuentes.contieneSecreto(texto), isTrue);
      final tapado = FiltroFuentes.sinSecretos(texto);
      final secreto = regla == 'clave-privada' ? 'MIIE' : valor.substring(8);
      expect(tapado, isNot(contains(secreto)), reason: regla);
      expect(tapado.split('\n').length, texto.split('\n').length);
      expect(tapado, endsWith('b = 2\n'));
      final h = Auditor().auditarArchivo('k.py', tapado);
      expect(h.map((x) => (x.regla, x.linea)), contains((regla, 2)));
    });
  });

  test('la entropía sube con la aleatoriedad', () {
    expect(Secretos.entropia('aaaaaaaa'), lessThan(1));
    expect(Secretos.entropia('Gx9kLm2Qp7Zt4Wv8'), greaterThan(3.5));
  });
}
