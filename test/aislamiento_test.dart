@TestOn('linux')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:test/test.dart';
import 'package:vierordt/services/code/aislamiento.dart';

int _gasta(int n) {
  var x = 0;
  for (var i = 0; i < n; i++) {
    x ^= i * 31;
  }
  return x;
}

void main() {
  final falta = Aislamiento.disponible ? false : 'sin Bubblewrap';
  Future<Process> lanza(List<String> orden) => Process.start(
      '/usr/bin/prlimit', Aislamiento.argumentos('/usr', orden, limites: const []),
      includeParentEnvironment: false, environment: Aislamiento.entorno);

  test('una ejecución larga y callada no muere al reciclarse los hilos', () async {
    final p = await lanza(['/usr/bin/sleep', '14']);
    p.stdout.drain<void>();
    p.stderr.drain<void>();
    for (var i = 0; i < 2; i++) {
      await Future.wait([for (var k = 0; k < 4; k++) Isolate.run(() => _gasta(100000000))]);
      await Future<void>.delayed(const Duration(seconds: 6));
    }
    expect(await p.exitCode, 0);
  }, skip: falta);

  test('entrada, salida y código de error llegan enteros y sin esperas', () async {
    var mejor = 1 << 30; // el mejor de tres: el equipo puede estar cargado
    for (var i = 0; i < 3; i++) {
      final r = Stopwatch()..start();
      final p = await lanza(['/bin/sh', '-c', 'cat; echo fin >&2; exit 7']);
      p.stdin.write('hola ñ');
      await p.stdin.close();
      expect(await p.stdout.transform(utf8.decoder).join(), 'hola ñ');
      expect(await p.stderr.transform(utf8.decoder).join(), 'fin\n');
      expect(await p.exitCode, 7);
      if (r.elapsedMilliseconds < mejor) mejor = r.elapsedMilliseconds;
    }
    expect(mejor, lessThan(900));
  }, skip: falta);

  // El propio programa, no quien lo vigila (que lleva la orden en sus argumentos).
  Future<bool> vive(int marca) async =>
      (await Process.run('pgrep', ['-f', '^/usr/bin/sleep $marca\$'])).exitCode == 0;
  Future<bool> muere(int marca) async {
    for (var i = 0; i < 50; i++) {
      if (!await vive(marca)) return true;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return false;
  }

  test('al cancelar no queda nada en marcha', () async {
    final p = await lanza(['/usr/bin/sleep', '7391']);
    p.stdout.drain<void>();
    p.stderr.drain<void>();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(await vive(7391), isTrue);
    p.kill(ProcessSignal.sigkill);
    expect(await muere(7391), isTrue);
  }, skip: falta);

  test('si la app se cierra de golpe, tampoco', () async {
    // Un `sh` hace de app.
    final app = await Process.start('/bin/sh', [
      '-c', '"\$@" & wait', 'sh', '/usr/bin/prlimit',
      ...Aislamiento.argumentos('/usr', ['/usr/bin/sleep', '7392'], limites: const []),
    ], includeParentEnvironment: false, environment: Aislamiento.entorno);
    app.stdout.drain<void>();
    app.stderr.drain<void>();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(await vive(7392), isTrue);
    app.kill(ProcessSignal.sigkill);
    expect(await muere(7392), isTrue);
  }, skip: falta);
}
