// Comprobación estática por lenguaje, dentro del aislamiento.
import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/aislamiento.dart';
import 'package:vierordt/services/code/comprobador.dart';
import 'package:vierordt/services/code/repository.dart';

void main() {
  test('solo cuentan los errores nuevos, aunque cambien de línea', () {
    expect(Comprobador.nuevos('a.js:3: falta x', 'a.js:9: falta x'), isEmpty);
    expect(Comprobador.nuevos('a:3: x', 'a:9: x\na:12: x\nb:1: y'), ['a:12: x', 'b:1: y']);
  });

  if (!Aislamiento.disponible) return;
  final casos = <String, (String, String, String)>{
    // ejecutable: (archivo, bueno, malo)
    'python3': ('a.py', 'x = 1\n', 'def f(:\n  pass\n'),
    'node': ('a.js', 'const x = 1;\n', 'const x = ;\n'),
    'php': ('a.php', '<?php echo 1;\n', '<?php echo 1\n}\n'),
    'ruby': ('a.rb', 'puts 1\n', 'def f(\n'),
    'gcc': ('a.c', 'int f(void){return 1;}\n', 'int f(void){return x;}\n'),
    'javac': ('A.java', 'class A { int f(){ return 1; } }\n', 'class A { int f(){ return "x"; } }\n'),
    'bash': ('a.sh', 'echo 1\n', 'if true; then\n'),
    'perl': ('a.pl', 'print 1;\n', 'print (;\n'),
  };
  for (final MapEntry(key: exe, value: (archivo, bueno, malo)) in casos.entries) {
    final hay = (Platform.environment['PATH'] ?? '').split(':').any((d) => File('$d/$exe').existsSync());
    test('$exe detecta el error nuevo y perdona el viejo', () async {
      final d = await Directory.systemTemp.createTemp('comprueba-');
      addTearDown(() => d.delete(recursive: true));
      File('${d.path}/$archivo').writeAsStringSync(bueno);
      final r = await LocalRepo.open(d.path);
      expect(r.puedeComprobar, isTrue);
      expect(await r.comprobar(), isNull, reason: 'sin cambios no hay nada que mirar');
      r.files.updateCopy(archivo, malo, bueno);
      final c = (await r.comprobar())!;
      expect(c.passed, isFalse);
      expect(c.output, isNotEmpty);
      expect(c.output, isNot(contains('/work/')));

      // El mismo archivo roto de antes: no es culpa del cambio.
      File('${d.path}/$archivo').writeAsStringSync(malo);
      final r2 = await LocalRepo.open(d.path);
      r2.files.updateCopy(archivo, '$malo\n', malo);
      expect((await r2.comprobar())?.passed, isNot(false));
    }, skip: hay ? false : 'falta $exe');
  }

  test('#use de OCaml no es un error de sintaxis; lo demás sí', () {
    String error(String linea) => 'File "./tests/a.ml", line 1, characters 0-1:\n1 | $linea\n    ^\nError: Syntax error\n';
    expect(Comprobacion.ajeno(error('#use "src/suma.ml";;')), isTrue);
    expect(Comprobacion.ajeno(error('let = = 1')), isFalse);
  });
}
