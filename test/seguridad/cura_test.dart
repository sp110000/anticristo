// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

// Arreglos que escribe el código: el texto exacto, y cuándo no se atreve.
import 'package:test/test.dart';
import 'package:vierordt/services/seguridad/auditor.dart';
import 'package:vierordt/services/seguridad/cura.dart';

/// Arregla el primer hallazgo de [codigo]; `null` si no propone nada.
String? cura(String codigo, {String ruta = 'a.py', String? regla}) {
  final h = Auditor().auditarArchivo(ruta, codigo).firstWhere((h) => regla == null || h.regla == regla);
  return Cura.proponer(h, codigo);
}

void main() {
  String py(String cuerpo, [String cabecera = 'import subprocess\n']) => '$cabecera\ndef f(x, y, con):\n    $cuerpo\n';

  group('shell en Python', () {
    const casos = {
      'subprocess.run("wc -l < " + x, shell=True)': 'subprocess.run("wc -l < " + shlex.quote(x), shell=True)',
      "subprocess.run(f'cat {x} | wc -l', shell=True)": "subprocess.run('cat ' + shlex.quote(str(x)) + ' | wc -l', shell=True)",
      'subprocess.run(f"cat \'{x}\' | wc", shell=True)': 'subprocess.run("cat " + shlex.quote(str(x)) + " | wc", shell=True)',
      'subprocess.run(f"cat \'d/{x}.txt\' > y", shell=True)':
          'subprocess.run("cat " + shlex.quote(\'d/\' + str(x) + \'.txt\') + " > y", shell=True)',
      'subprocess.run("cp %s %s" % (x, y), shell=True)':
          'subprocess.run("cp " + shlex.quote(str(x)) + " " + shlex.quote(str(y)), shell=True)',
      'subprocess.run("ls {} {b}".format(x, b=y), shell=True)':
          'subprocess.run("ls " + shlex.quote(str(x)) + " " + shlex.quote(str(y)), shell=True)',
      'os.system("rm " + x)': 'os.system("rm " + shlex.quote(x))',
    };
    casos.forEach((antes, despues) => test(antes, () {
          expect(cura(py(antes)), py(despues, 'import shlex\nimport subprocess\n'));
        }));

    test('dos llamadas en la misma línea', () {
      expect(cura(py('return os.popen("a " + x).read() + subprocess.getoutput("b " + y)')),
          py('return os.popen("a " + shlex.quote(x)).read() + subprocess.getoutput("b " + shlex.quote(y))',
              'import shlex\nimport subprocess\n'));
    });
    test('varias líneas y una variable', () {
      expect(cura(py('orden = "wc -l < " + x\n    r = subprocess.run(\n        orden,\n        shell=True,\n    )')),
          py('orden = "wc -l < " + shlex.quote(x)\n    r = subprocess.run(\n        orden,\n        shell=True,\n    )',
              'import shlex\nimport subprocess\n'));
    });
  });

  group('SQL', () {
    test('suma, f-string y texto partido', () {
      expect(cura(py('con.execute("SELECT id FROM u WHERE n = \'" + x + "\'").fetchall()'), regla: 'sql-concat'),
          py('con.execute("SELECT id FROM u WHERE n = ?", (x,)).fetchall()'));
      expect(cura(py('con.execute("SELECT id FROM u WHERE n LIKE \'%" + x + "%\' AND m = " + y)'), regla: 'sql-concat'),
          py("con.execute(\"SELECT id FROM u WHERE n LIKE ? AND m = ?\", ('%' + x + '%', y))"));
    });
    test('variable y controlador con %s', () {
      expect(
          cura(py('sql = "SELECT id FROM u WHERE n = \'" + x + "\'"\n    con.execute(sql)', 'import psycopg2\n'),
              regla: 'sql-concat'),
          py('sql = "SELECT id FROM u WHERE n = %s"\n    con.execute(sql, (x,))', 'import psycopg2\n'));
    });
    test('JavaScript: plantilla, función al final y pg', () {
      expect(cura('const f = (x, g) => db.query(`SELECT * FROM u WHERE n = \'\${x}\' LIMIT 3`, g => g);\n', ruta: 'a.js'),
          'const f = (x, g) => db.query(`SELECT * FROM u WHERE n = ? LIMIT 3`, [x], g => g);\n');
      expect(cura("const p = require('pg');\nconst f = (x) => db.query('SELECT * FROM u WHERE a = ' + x + ' AND b = ' + x);\n",
          ruta: 'a.js'),
          "const p = require('pg');\nconst f = (x) => db.query('SELECT * FROM u WHERE a = \$1 AND b = \$2', [x, x]);\n");
    });
    test('Django lleva %s y Sequelize no se toca', () {
      expect(cura(py('con.execute("SELECT id FROM u WHERE n = " + x)', 'from django.db import connection\n'),
          regla: 'sql-concat'), contains('WHERE n = %s", (x,))'));
      expect(cura("const f = (x) => sequelize.query('SELECT * FROM u WHERE a = ' + x);\n", ruta: 'a.js'), isNull);
    });
    test('una columna o una tabla no son un parámetro', () {
      expect(cura(py('con.execute("SELECT id FROM u ORDER BY " + x)'), regla: 'sql-concat'), isNull);
      expect(cura(py('con.execute("SELECT id FROM " + x + " LIMIT 1")'), regla: 'sql-concat'), isNull);
      expect(cura(py('con.execute("SELECT id FROM u WHERE n=\'" + x + "\' AND m=?", (y,))'), regla: 'sql-concat'), isNull);
    });
  });

  group('JavaScript', () {
    test('exec y execSync', () {
      final r = cura("'use strict';\nconst { exec } = require('child_process');\n\nmodule.exports = (x) => exec(`ping -c1 \${x}`);\n",
          ruta: 'a.js')!;
      expect(r, startsWith("'use strict';\nconst { exec } = require('child_process');\n\nconst entreComillas = "));
      expect(r, contains(r'exec(`ping -c1 ${entreComillas(x)}`)'));
      expect(cura("const f = (x) => execSync('cat \"' + x + '\" | wc');\n", ruta: 'a.js'),
          contains("execSync('cat ' + entreComillas(x) + ' | wc')"));
    });
    test('innerHTML', () {
      expect(cura("function f(n) {\n  e.innerHTML = '<b>' + n + '</b>';\n}\n", ruta: 'a.js'),
          contains("e.innerHTML = '<b>' + escaparHtml(n) + '</b>';"));
      expect(cura("function f(n) {\n  e.innerHTML = '<a href=\"' + n + '\">x</a>';\n}\n", ruta: 'a.js'), isNull);
    });
    test('eval', () {
      expect(cura('module.exports = (t) => eval(t);\n', ruta: 'a.js'), 'module.exports = (t) => JSON.parse(t);\n');
    });
  });

  test('eval, yaml y dónde va el import en Python', () {
    expect(cura('"""Doc."""\nfrom __future__ import annotations\n\ndef f(x):\n    return eval(x)\n'),
        '"""Doc."""\nfrom __future__ import annotations\nimport ast\n\n\ndef f(x):\n    return ast.literal_eval(x)\n');
    expect(cura('import yaml\nd = yaml.load(open(r), Loader=yaml.Loader)\n'), 'import yaml\nd = yaml.safe_load(open(r))\n');
  });

  test('no se atreve con lo que no entiende', () {
    for (final x in [
      'subprocess.run(x, shell=True)',
      'subprocess.run("ls " + (x if y else "a") + z if x else "b", shell=True)',
      'subprocess.run(f"echo {x!r}", shell=True)',
      'subprocess.run(f"echo {x:>10}", shell=True)',
      'subprocess.run("echo \\"\$HOME " + x + "\\"", shell=True)',
      'subprocess.run("echo \'" + x, shell=True)',
      'subprocess.run("ls -la", shell=True)',
      'subprocess.run("cmd /c dir " + x, shell=True)',
    ]) {
      expect(cura(py(x)), isNull, reason: x);
    }
  });
}
