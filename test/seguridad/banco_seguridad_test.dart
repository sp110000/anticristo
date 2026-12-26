// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'package:flutter_test/flutter_test.dart';

import 'banco_seguridad.dart';

void main() {
  // Corpus pequeño y controlado: cada caso vulnerable espera una regla concreta;
  // los limpios no deben disparar nada. Sirve de prueba de regresión del detector.
  final corpus = <CasoSeguridad>[
    const CasoSeguridad(
        'js-eval', {'a.js': 'const r = eval(entrada);\n'}, {'js-eval'}),
    const CasoSeguridad(
        'py-shell', {'b.py': 'subprocess.run(cmd, shell=True)\n'},
        {'py-shell-true'}),
    const CasoSeguridad('sql',
        {'c.py': 'cur.execute("SELECT * FROM u WHERE n=" + n)\n'}, {'sql-concat'}),
    const CasoSeguridad(
        'secreto', {'k.js': 'const k = "AKIA1234567890ABCDEF";\n'},
        {'aws-access-key'}),
    const CasoSeguridad('limpio-js', {'ok.js': 'function s(a,b){return a+b;}\n'}, {}),
    const CasoSeguridad('limpio-py', {'ok.py': 'def add(a, b):\n    return a + b\n'}, {}),
    const CasoSeguridad('py-system', {'d.py': 'os.system("ls " + ruta)\n'}, {'py-os-system'}),
    const CasoSeguridad('js-function', {'f.js': 'const g = new Function(entrada);\n'}, {'js-eval'}),
    const CasoSeguridad('md5', {'h.py': 'h = hashlib.md5(clave).hexdigest()\n'}, {'crypto-debil'}),
    const CasoSeguridad('sha1-node', {'h.js': "crypto.createHash('sha1')\n"}, {'crypto-debil'}),
    const CasoSeguridad('clave-json', {'c.json': '{"password": "q7Zk2Lw9Xc4Vb8Nm1Rt6"}\n'},
        {'secreto-entropia'}),
    // Ruido visto en proyectos reales.
    const CasoSeguridad('build-id', {'CMakeLists.txt': 'add_link_options(-Wl,--build-id=sha1)\n'}, {}),
    const CasoSeguridad('sha1-de-git', {'x.md': 'El sha1 del commit es otro.\n'}, {}),
    const CasoSeguridad('md5-no-seguridad',
        {'h.py': 'h = hashlib.md5(t, usedforsecurity=False)\n'}, {}),
    const CasoSeguridad('fts', {'t.dart': 'content="docs", tokenize="unicode61 remove_diacritics 2"\n'}, {}),
    const CasoSeguridad('texto-largo',
        {'t.js': "const authError = 'La contraseña no es correcta, prueba otra vez';\n"}, {}),
    const CasoSeguridad('plantilla', {'t.js': r"const token = '${process.env.TOKEN_SECRETO}';" '\n'}, {}),
    const CasoSeguridad('yaml-safe', {'s.py': 'data = yaml.safe_load(t)\n'}, {}),
  ];

  test('el detector actual acierta el corpus (recall y precisión al 100%)', () {
    final r = BancoSeguridad.medir(corpus);
    expect(r.fn, 0, reason: r.detalles.join('\n'));
    expect(r.fp, 0, reason: r.detalles.join('\n'));
    expect(r.recall, 1.0);
    expect(r.precision, 1.0);
  });

  test('cuenta falsos negativos', () {
    final r = BancoSeguridad.medir([
      const CasoSeguridad('espera-de-mas', {'x.js': 'const a = 1;\n'}, {'js-eval'}),
    ]);
    expect(r.fn, 1);
    expect(r.recall, 0.0);
    expect(r.detalles.single, contains('falso negativo'));
  });

  test('cuenta falsos positivos', () {
    final r = BancoSeguridad.medir([
      const CasoSeguridad('limpio-que-no-lo-es', {'x.js': 'eval(a);\n'}, {}),
    ]);
    expect(r.fp, 1);
    expect(r.detalles.single, contains('falso positivo'));
  });
}
