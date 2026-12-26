// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/seguridad/auditor.dart';
import 'package:vierordt/services/seguridad/hallazgo.dart';

void main() {
  final auditor = Auditor();

  List<Hallazgo> en(String ruta, String codigo) =>
      auditor.auditarArchivo(ruta, codigo);

  bool tiene(List<Hallazgo> h, String regla) => h.any((x) => x.regla == regla);

  group('detecta patrones de riesgo', () {
    test('eval en JavaScript', () {
      final h = en('src/a.js', 'const r = eval(entrada);\n');
      expect(tiene(h, 'js-eval'), isTrue);
      expect(h.first.cwe, 'CWE-95');
    });

    test('inyección de comandos por concatenación', () {
      final h = en('src/run.js', "exec('ls ' + carpeta);\n");
      expect(tiene(h, 'js-exec-concat'), isTrue);
      expect(h.firstWhere((x) => x.regla == 'js-exec-concat').severidad,
          Severidad.critica);
    });

    test('shell=True en Python', () {
      final h = en('app.py', 'subprocess.run(cmd, shell=True)\n');
      expect(tiene(h, 'py-shell-true'), isTrue);
    });

    test('yaml.load inseguro, pero safe_load no', () {
      expect(tiene(en('c.py', 'data = yaml.load(txt)\n'), 'py-yaml-load'), isTrue);
      expect(tiene(en('c.py', 'data = yaml.safe_load(txt)\n'), 'py-yaml-load'),
          isFalse);
      expect(
          tiene(en('c.py', 'data = yaml.load(txt, Loader=yaml.SafeLoader)\n'),
              'py-yaml-load'),
          isFalse);
    });

    test('SQL por concatenación', () {
      final h = en('q.py', 'cur.execute("SELECT * FROM u WHERE n=" + nombre)\n');
      expect(tiene(h, 'sql-concat'), isTrue);
      expect(h.firstWhere((x) => x.regla == 'sql-concat').cwe, 'CWE-89');
    });
  });

  group('no marca lo seguro', () {
    test('consulta parametrizada', () {
      final h = en('q.py', 'cur.execute("SELECT * FROM u WHERE n=?", [nombre])\n');
      expect(tiene(h, 'sql-concat'), isFalse);
    });

    test('ignora las líneas comentadas', () {
      expect(en('a.js', '// const r = eval(x);\n'), isEmpty);
      expect(en('a.py', '# subprocess.run(cmd, shell=True)\n'), isEmpty);
    });

    test('no mira archivos que no son fuente', () {
      expect(en('node_modules/x/a.js', 'eval(x);\n'), isEmpty);
      expect(en('build/a.min.js', 'eval(x);\n'), isEmpty);
    });
  });

  group('estados honestos', () {
    test('un patrón estático nunca sale confirmado', () {
      final h = en('src/a.js', 'const r = eval(entrada);\n');
      expect(h.single.estado, EstadoHallazgo.sinProbar);
    });

    test('el resumen cuenta por estado', () {
      final h = en('src/a.js', 'eval(a);\nexec("x " + b);\n');
      final r = Auditor.resumen(h);
      expect(r[EstadoHallazgo.sinProbar], greaterThanOrEqualTo(2));
      expect(r[EstadoHallazgo.confirmada], 0);
    });
  });

  test('ordena confirmados primero y por gravedad', () {
    final h = auditor.auditar({
      'a.js': 'const r = eval(x);\n', // sinProbar/alta
      'k.env': 'aws = "AKIA1234567890ABCDEF"\n', // confirmada/critica
    });
    expect(h.first.estado, EstadoHallazgo.confirmada);
  });
}
