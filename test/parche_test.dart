// El parche exportado tiene que aplicarse con `git apply`, y rechazar un
// fragmento no puede tocar el resto.
import 'dart:io';
import 'dart:math';

import 'package:test/test.dart';
import 'package:vierordt/services/code/filtro_fuentes.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/parche.dart';
import 'package:vierordt/services/code/zip_proyecto.dart';

void main() {
  test('git apply reproduce exactamente cada cambio', () {
    final azar = Random(7);
    for (var i = 0; i < 40; i++) {
      String linea() => 'l${azar.nextInt(9)}';
      final antes = List.generate(azar.nextInt(25), (_) => linea());
      final despues = [...antes];
      for (var k = 0; k < 4; k++) {
        final n = azar.nextInt(despues.length + 1);
        if (azar.nextBool() || despues.isEmpty) {
          despues.insert(n, 'nueva $k');
        } else {
          despues.removeAt(min(n, despues.length - 1));
        }
      }
      String texto(List<String> l) => l.isEmpty ? '' : l.join('\n') + (azar.nextBool() ? '\n' : '');
      final a = texto(antes), d = texto(despues);
      if (a == d || a.isEmpty || d.isEmpty) continue;
      final dir = Directory.systemTemp.createTempSync('parche-');
      try {
        File('${dir.path}/a.txt').writeAsStringSync(a);
        File('${dir.path}/p.patch').writeAsStringSync(Parche.unificado(
            {'a.txt': (a, d), 'sub/nuevo.js': (null, 'x\ny')}));
        final r = Process.runSync('git', ['apply', 'p.patch'],
            workingDirectory: dir.path);
        expect(r.exitCode, 0, reason: '${r.stderr}\n$a\n---\n$d');
        expect(File('${dir.path}/a.txt').readAsStringSync(), d);
        expect(File('${dir.path}/sub/nuevo.js').readAsStringSync(), 'x\ny');
      } finally {
        dir.deleteSync(recursive: true);
      }
      // Rechazar todos los fragmentos, uno a uno, devuelve el original.
      var t = d;
      while (Parche.fragmentos(a, t).isNotEmpty) {
        final n = Parche.fragmentos(a, t).length;
        t = Parche.rechazar(a, t, 0);
        expect(Parche.fragmentos(a, t).length, lessThan(n));
      }
      expect(Parche.lineas(t), Parche.lineas(a));
    }
  });

  test('el ZIP exportado se vuelve a abrir igual', () {
    final r = MemoryRepo.nuevo('Ñandú');
    final otra = MemoryRepo.zip(r.zip(), nombre: 'x');
    expect({for (final n in otra.files.names) n: otra.files.contents(n)},
        {for (final n in r.files.names) n: r.files.contents(n)});
  });

  test('un ZIP no puede colar rutas de fuera ni secretos', () {
    final z = ZipProyecto.escribir({
      'a.js': '1',
      'credentials.json': '{}',
      'node_modules/x.js': '3',
    });
    expect(ZipProyecto.leer(z).archivos.keys, ['a.js']);
    for (final n in ['../fuera.js', '.env']) {
      expect(() => ZipProyecto.escribir({n: '2'}), throwsFormatException);
    }
  });

  test('.gitignore y secretos', () {
    final f = FiltroFuentes()..ignorar('', '*.txt\n!si.txt\n/raiz.js\ntmp/\n');
    for (final n in ['a.js', 'si.txt', 'sub/raiz.js']) {
      expect(f.fichero(n), isTrue, reason: n);
    }
    for (final n in [
      'no.txt', 'raiz.js', 'tmp/a.js', 'id_rsa.txt', 'secrets.yaml',
      '../a.js', '.git/a.js', 'build/a.js',
    ]) {
      expect(f.fichero(n), isFalse, reason: n);
    }
    expect(FiltroFuentes.contieneSecreto('x -----BEGIN RSA PRIVATE KEY-----'), isTrue);
  });
}
