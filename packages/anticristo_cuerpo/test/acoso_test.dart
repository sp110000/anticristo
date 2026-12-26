// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:anticristo_cuerpo/anticristo_cuerpo.dart';
import 'package:test/test.dart';

import 'ejecutor_test.dart' show Prueba;
import 'mision_test.dart' show ficha;

/// Misiones al azar con averías al azar: pase lo que pase no se sale, y siempre se sabe cómo acabó.
void main() {
  for (final n in ['dron', 'planeador', 'auto', 'robot']) {
    test('acoso: $n', () async {
      final r = Random(20261225 + n.length), f = ficha(n);
      final x0 = f.zona.map((p) => p.$1).reduce(min), x1 = f.zona.map((p) => p.$1).reduce(max);
      final y0 = f.zona.map((p) => p.$2).reduce(min), y1 = f.zona.map((p) => p.$2).reduce(max);
      final fines = <Final, int>{};
      var hechas = 0, rechazadas = 0;
      while (hechas < 60) {
        final pasos = [
          if (f.tipo.vuela) {'accion': 'despegar', 'altura': f.alturaMin + r.nextDouble() * (f.alturaMax - f.alturaMin)},
          for (var i = 0; i < 1 + r.nextInt(4); i++)
            {'accion': 'ir', 'x': x0 + r.nextDouble() * (x1 - x0), 'y': y0 + r.nextDouble() * (y1 - y0)},
          {'accion': 'volver'},
        ];
        if (Mision.lee(jsonEncode({'pasos': pasos}), f).$1 == null) {
          rechazadas++;
          continue;
        }
        hechas++;
        final p = Prueba(n, pasos), cuando = 3000 + r.nextInt(60000);
        switch (r.nextInt(7)) {
          case 0:
            p.v.paroEn = cuando;
          case 1:
            p.v.callaEn = cuando;
          case 2:
            p.v.mandoAjenoEn = cuando;
          case 3:
            p.v.rechazaEn = cuando;
          case 4:
            p.v.gasto = 1 + r.nextDouble() * 60;
          case 5:
            p.v.vientoX = (r.nextDouble() - 0.5) * 0.2 * f.velocidad;
        }
        final fin = await p.corre();
        fines[fin.fin] = (fines[fin.fin] ?? 0) + 1;
        // Cuando manda otro o ya no contesta, no responde esto.
        final suyo = fin.fin == Final.cedida || fin.fin == Final.sinConfirmar;
        expect(!suyo && p.salio, isFalse, reason: '$fin\n${jsonEncode(pasos)}\n${p.v.ordenes}');
        if (f.tipo.vuela && !suyo) expect(p.v.estado!.enTierra, isTrue, reason: '$fin');
        expect(CajaNegra.comprueba(File(p.ruta).readAsStringSync()).mala, isNull);
      }
      printOnFailure('$fines, $rechazadas rechazadas');
      expect(fines[Final.completada] ?? 0, greaterThan(5), reason: '$fines');
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}
