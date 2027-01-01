// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/casos.dart
//
// Un modelo pequeño sabe decir «total() da 40», pero escribe mal el archivo que
// lo prueba: importa lo que no es, usa bibliotecas que no están, no cierra. Aquí
// el modelo solo dice los casos y el archivo de pruebas lo escribe el código.
import 'gramatica_code.dart';

/// Una comprobación: preparar, llamar y qué tiene que dar.
class Caso {
  final String titulo, llama, da;
  final List<String> usa;

  /// Lo dice el encargo con esas palabras: no es una opinión del modelo.
  final bool delEncargo;

  /// Lo exige una regla del encargo que se comprueba sin saber el resultado.
  final bool regla;

  /// El encargo no dice los argumentos de la función: se ha supuesto que es uno.
  final bool supuesto;
  const Caso(this.titulo, this.usa, this.llama, this.da, {this.delEncargo = false, this.regla = false,
      this.supuesto = false});

  bool get esError => da == 'ERROR';

  /// Dos casos con la misma clave preguntan lo mismo.
  String get clave => '${usa.join(';')}|$llama'.replaceAll(RegExp(r'\s|;$'), '');
  String get texto => '${usa.map((u) => '$u\n').join()}$llama → ${esError ? 'debe dar un error' : da}';
}

abstract final class Casos {
  static const _lenguajes = {'py', 'js', 'ts', 'go', 'rs', 'rb', 'php', 'c', 'cpp', 'java', 'dart', 'flutter'};
  static bool admite(String ext) => _lenguajes.contains(ext);

  static final gramatica = '''
root ::= pienso? caso caso${' (caso' * 4}${')?' * 4}
caso ::= "caso: " texto "usa: " texto? "\\n"* mas* "llama: " texto "da: " texto "\\n"*
mas ::= "usa: " texto
texto ::= [^\\n]{1,200} "\\n"
${GramaticaCode.pienso}''';

  static const formato = 'Cada caso lleva estas líneas y nada más:\n'
      'caso: qué se comprueba\n'
      'usa: una línea de código que prepara el caso (repite «usa:» si hacen falta más; vacía si no hace falta)\n'
      'llama: UNA expresión que se evalúa, sin punto y coma\n'
      'da: el valor que devuelve, escrito como en el lenguaje, o ERROR si tiene que fallar\n';

  static List<Caso> leer(String texto) {
    final out = <Caso>[];
    String? titulo, llama;
    var usa = <String>[];
    for (final l in texto.split('\n')) {
      final m = RegExp(r'^\s*(caso|usa|llama|da):\s*(.*?)\s*$').firstMatch(l);
      if (m == null) continue;
      final v = m[2]!;
      switch (m[1]) {
        case 'caso':
          (titulo, llama, usa) = (v, null, []);
        case 'usa':
          if (v.isNotEmpty && !RegExp(r'^(nada|vac[ií]a?|ninguna?|-+)$', caseSensitive: false).hasMatch(v)) usa.add(v);
        case 'llama':
          llama = v.replaceFirst(RegExp(r';$'), '');
        case 'da':
          var d = v.replaceFirst(RegExp(r';$'), '');
          if (RegExp(r'^(ERROR|Error|error)\b|^(lanza|throws?|raises?)\b').hasMatch(d)) d = 'ERROR';
          if (titulo != null && llama != null && llama.isNotEmpty && d.isNotEmpty && _sirve(llama, d)) {
            out.add(Caso(titulo, List.unmodifiable(usa), llama, d));
          }
          (titulo, llama, usa) = (null, null, []);
      }
    }
    return out;
  }

  /// Un valor esperado que llama al propio código no comprueba nada.
  static bool _sirve(String llama, String da) {
    final f = RegExp(r'([A-Za-z_]\w*)\s*\(').allMatches(llama).map((m) => m[1]!).toSet();
    return !f.any((n) => RegExp('\\b$n\\s*\\(').hasMatch(da)) && da != llama;
  }

  /// Junta varias tandas. Si para la misma llamada dicen cosas distintas, el
  /// modelo no lo sabe: fuera las dos.
  static List<Caso> unir(Iterable<Caso> casos) {
    final por = <String, List<Caso>>{};
    for (final c in casos) {
      (por[c.clave] ??= []).add(c);
    }
    return [
      for (final l in por.values)
        if (l.any((c) => c.delEncargo)) l.firstWhere((c) => c.delEncargo)
        else if (l.map((c) => c.da).toSet().length == 1) l.first
    ];
  }

  /// Ejemplos que ya trae el encargo: `romano(4)` devuelve `"IV"`.
  static List<Caso> delEncargo(String encargo) {
    const literal = r'''("[^"\n]*"|'[^'\n]*'|-?\d+(?:[.]\d+)?|true|false|True|False|null|None|nil|\[[^\]\n]*\])''';
    final re = RegExp(r'`?\b([A-Za-z_][\w.]*\((?:[^()\n]|\([^()\n]*\))*\))`?\s*(?:=+>?|->|→|devuelve|da|vale|es|returns?|'
        r'(?:debe|deber[ií]a|tiene que|should|must)\s+(?:dar|devolver|valer|ser|return|give|be))\s*`?'
        '$literal');
    // «iniciales(nombre) …: 'ana ruiz' da 'AR'»: con una sola función de un
    // argumento en todo el encargo, no hay duda de a quién se llama.
    final firmas = {
      for (final m in RegExp(r'(?<![\w.$])([A-Za-z_]\w*)\(([^()\n]*)\)').allMatches(encargo)) (m[1]!, m[2]!.trim())
    };
    final unica = firmas.length == 1 && RegExp(r'^(?:[A-Za-z_$]\w*(?:\s*:\s*[&\w<>\[\]]+)?)?$').hasMatch(firmas.single.$2)
        ? firmas.single.$1 : null;
    const texto = r'''("[^"\n]*"|'[^'\n]*')''';
    final out = <Caso>[];
    void anade(Match m, String llama, {bool supuesto = false}) {
      final da = _quiere(encargo, m, literal);
      if (da != null) out.add(Caso('ejemplo del encargo', const [], llama, da, delEncargo: true, supuesto: supuesto));
    }

    if (unica != null) {
      final sin = firmas.single.$2.isEmpty;
      for (final m in [
        ...RegExp('(?<![\\w(,=])$texto\\s*(?:=>|->|→|devuelve|da)\\s*$literal').allMatches(encargo),
        // Un número o una lista, solo tras puntuación: «… dos cifras: 3725 da '1:02:05'».
        ...RegExp('(?:^|[:;.(«])\\s*(-?\\d+(?:[.]\\d+)?|\\[[^\\]\\n]*\\])\\s*(?:=>|->|→|devuelve|da)\\s*'
                '($texto|\\[[^\\]\\n]*\\])', multiLine: true)
            .allMatches(encargo),
      ]) {
        anade(m, '$unica(${m[1]!})', supuesto: sin);
      }
    }
    for (final m in re.allMatches(encargo)) {
      anade(m, m[1]!);
    }
    // «'100' para metric(100, '', 1)».
    for (final m in RegExp('$literal' r'''`?\s+(?:para|for)\s+`?([A-Za-z_][\w.]*\((?:[^()\n]|\([^()\n]*\))*\))''').allMatches(encargo)) {
      if (!out.any((c) => c.llama == m[2])) {
        out.add(Caso('ejemplo del encargo', const [], m[2]!, m[1]!, delEncargo: true));
      }
    }
    return out;
  }

  /// Lo que el encargo quiere en el ejemplo [m], o `null` si no se sabe. «f(1) da 2 y
  /// debe dar 3» cuenta el fallo: lo que vale es 3. Y «f(a) da 1 si …» es la firma.
  static String? _quiere(String encargo, Match m, String literal) {
    final sigue = encargo.substring(m.end).replaceFirst(RegExp(r'^\s*`'), '');
    if (RegExp(r'^\s*,?\s*(?:si|cuando|if|when|para|o|or)\b', caseSensitive: false).hasMatch(sigue)) return null;
    final corrige = RegExp('^\\s*[,;]?\\s*(?:(?:y|e|pero|cuando|and|but)\\s+)?'
            '(?:deb(?:e|er[ií]a|[ií]a)(?:\\s+de)?|tiene que|tendr[ií]a que|ha de|should|must)\\s+'
            '(?:dar|devolver|ser|valer|salir|return|be|give)\\s*`?$literal', caseSensitive: false)
        .firstMatch(sigue);
    if (corrige != null) return corrige[1];
    String frase(String t, {bool fin = false}) {
      final partes = t.split(RegExp(r'\n|[.;](?=\s|$)'));
      return fin ? partes.last : partes.first;
    }

    final queja = RegExp(r'\b(?:en vez de|en lugar de|instead of|rather than|deb[eií]\w*|deber[ií]a\w*|tendr[ií]a|should|'
        r'y no|not|mal|error|fallo|bug|incorrect\w*|wrong|equivocad\w*)\b', caseSensitive: false);
    final hoy = RegExp(r'\b(?:ahora|hoy|actualmente|todav[ií]a|a[uú]n|sigue|currently|now|still)\b', caseSensitive: false);
    if (queja.hasMatch(frase(sigue)) || hoy.hasMatch(frase(sigue)) ||
        hoy.hasMatch(frase(encargo.substring(0, m.start), fin: true))) {
      return null;
    }
    return m[2];
  }

  static const _cifras = {'un': 1, 'uno': 1, 'dos': 2, 'tres': 3, 'cuatro': 4};
  static final _redondeo = RegExp(
      r'\bredonde\w+[^.\n]{0,20}?\b(un|uno|dos|tres|cuatro|[1-6])\s+(?:decimal(?:es)?|cifras? decimal(?:es)?)\b', caseSensitive: false);

  /// «Redondeado a un decimal»: lo que devuelve tiene que ser igual a sí mismo
  /// redondeado. No hace falta saber cuánto es, así que nadie se puede equivocar.
  /// De paso, un caso que esperaba más decimales se redondea también.
  static List<Caso> conReglas(List<Caso> casos, String ext, String encargo) {
    final m = _redondeo.firstMatch(encargo);
    if (m == null) return casos;
    final n = _cifras[m[1]!.toLowerCase()] ?? int.parse(m[1]!);
    String? redondo(String e) => switch (ext) {
          'rb' => '($e).round($n)',
          'py' || 'php' => 'round($e, $n)',
          'js' || 'ts' => 'Number(($e).toFixed($n))',
          'dart' || 'flutter' => 'double.parse(($e).toStringAsFixed($n))',
          _ => null
        };
    final numero = RegExp(r'^-?\d+(\.\d+)?$');
    String funcion(Caso c) => RegExp(r'(\w+[?!]?)\s*\([^()]*(?:\([^()]*\)[^()]*)*\)$').firstMatch(c.llama)?[1] ?? '';
    final numericos = casos.where((c) => numero.hasMatch(c.da) && funcion(c).isNotEmpty).toList();
    final cuales = numericos.map(funcion).toSet();
    // Con varias funciones, «redondeado» puede ser solo de una; «redondeados» es de todas.
    if (cuales.length > 1 && !RegExp(r'\bredondead[oa]s\b', caseSensitive: false).hasMatch(encargo)) return casos;
    final reglas = <Caso>[], vistas = <String>{};
    for (final c in numericos.reversed) {
      final r = redondo(c.llama);
      if (r == null || !vistas.add(funcion(c))) continue;
      reglas.add(Caso('${funcion(c)} da un resultado redondeado a $n decimales', c.usa, c.llama, r, regla: true));
    }
    return [
      ...reglas.reversed,
      for (final c in casos)
        if (!c.delEncargo && numericos.contains(c) && c.da.contains('.') && c.da.split('.').last.length > n)
          Caso(c.titulo, c.usa, c.llama, double.parse(c.da).toStringAsFixed(n))
        else c
    ];
  }

  /// Lo que se ve de fuera: cómo se llama cada cosa, sin cómo está hecha. Así
  /// los casos salen del encargo y no copian lo que hace el código.
  static String firmas(String ext, String codigo) {
    final re = switch (ext) {
      'py' => RegExp(r'^\s*(class|def)\s.*:'),
      'rb' => RegExp(r'^\s*(class|module|def)\s.*'),
      'go' => RegExp(r'^(func|type)\s.*'),
      'rs' => RegExp(r'^\s*pub\s.*'),
      'php' => RegExp(r'^\s*(((public|static|final|abstract)\s+)*function|class|namespace)\s.*'),
      'js' || 'ts' => RegExp(r'^\s*((export|class|function|async function|static)\s.*|module\.exports.*|(?!if|for|while|switch|catch|return)\w+\([^)]*\)[^;]*\{\s*$)'),
      _ => RegExp(r'^\s*(?!if|for|while|switch|else|return|catch)[\w:<>*&,\[\] ?]+\s[*&]?\w+\s*\([^;{]*\)[^;]*[{;=]?>?\s*$|^\s*(public\s|final\s|abstract\s)*(class|struct|enum|interface)\s.*'),
    };
    return codigo.split('\n').where((l) => re.hasMatch(l) && !_control.hasMatch(l)).map((l) => l.replaceFirst(RegExp(r'\s*\{\s*$'), '')).take(40).join('\n');
  }

  static final _control = RegExp(r'^\s*(\}\s*)?(if|for|while|switch|else|return|catch|do)\b');

  /// Nombres públicos que define [codigo] y usan los [casos].
  static List<String> _nombres(String codigo, List<Caso> casos) {
    final t = casos.map((c) => '${c.usa.join('\n')}\n${c.llama}\n${c.da}').join('\n');
    return {
      for (final m in RegExp(r'^\s*(?:export\s+)?(?:default\s+)?(?:async\s+)?(?:pub(?:\([^)]*\))?\s+)?(?:class|function|def|const|let|fn|struct|enum|module|interface|type|static)\s+([A-Za-z_]\w*)', multiLine: true)
          .allMatches(codigo))
        if (RegExp('\\b${m[1]}\\b').hasMatch(t)) m[1]!
    }.toList();
  }

  /// Cómo se trae a la prueba lo que usan los [casos] de un archivo de JavaScript
  /// o TypeScript: por su nombre o, si exporta una sola cosa, con el que le dan.
  static List<String> _importaJs(String ext, String ruta, String codigo, List<Caso> casos) {
    final usados = {
      for (final c in casos)
        for (final m in RegExp(r'(?<![.\w$])([A-Za-z_$][\w$]*)').allMatches('${c.usa.join('\n')}\n${c.llama}')) m[1]!
    };
    final desde = ext == 'ts' ? '../$ruta' : '../${ruta.replaceFirst(RegExp(r'\.js$'), '')}';
    final sola = (ext == 'ts' ? RegExp(r'^\s*export\s+default\s+(.*)', multiLine: true)
        : RegExp(r'^\s*module\.exports\s*=(?!\s*\{)\s*(.*)', multiLine: true)).firstMatch(codigo)?[1];
    if (sola != null) {
      final suyo = RegExp(r'^(?:async\s+)?(?:function\b\s*\*?|class\b)?\s*([A-Za-z_$][\w$]*)?').firstMatch(sola)?[1];
      final archivo = ruta.split('/').last.split('.').first;
      final alias = archivo.replaceAllMapped(RegExp(r'[-_](\w)'), (m) => m[1]!.toUpperCase());
      for (final n in [suyo, alias]) {
        if (n != null && usados.contains(n)) {
          return [ext == 'ts' ? "import $n from '$desde';" : "const $n = require('$desde');"];
        }
      }
    }
    final otros = {
      for (final m in RegExp(r'^\s*(?:module\.)?exports\.([A-Za-z_$][\w$]*)\s*=[^=]', multiLine: true).allMatches(codigo)) m[1]!,
      if (RegExp(r'module\.exports\s*=\s*\{').firstMatch(codigo) case final m?)
        for (final x in RegExp(r'(?:^|[{,\n])\s*(?:async\s+)?([A-Za-z_$][\w$]*)\s*(?=[:(,}\n])').allMatches(codigo.substring(m.end - 1))) x[1]!,
    };
    final l = {..._nombres(codigo, casos), ...otros.where(usados.contains)};
    return [
      if (l.isNotEmpty)
        ext == 'ts' ? "import { ${l.join(', ')} } from '$desde';" : "const { ${l.join(', ')} } = require('$desde');"
    ];
  }

  static String _punto(String s) => RegExp(r'[;{}]\s*$').hasMatch(s) ? s : '$s;';
  static String _limpio(String s) => s.replaceAll(RegExp(r'''["'\\`$*/\n%]'''), '').replaceAll(RegExp(r'\bcaso\b', caseSensitive: false), '').trim();

  /// El archivo de pruebas, o `null` si con esto no se puede escribir.
  static String? archivo(String ext, List<Caso> casos, Map<String, String> codigo) {
    if (ext == 'c') {
      casos = casos.where((c) => !c.esError).toList();
    }
    if (casos.isEmpty) return null;
    final todo = codigo.values.join('\n');
    String cada(String Function(int n, Caso c, String t) f) =>
        [for (final (i, c) in casos.indexed) f(i + 1, c, _limpio(c.titulo))].join('\n');
    String usa(Caso c, String sangria, {bool punto = true}) =>
        c.usa.map((u) => '$sangria${punto ? _punto(u) : u}\n').join();
    final decimal = RegExp(r'^-?\d+\.\d+$');
    switch (ext) {
      case 'py':
        // «src/» no es parte del nombre del paquete: es donde está.
        final conSrc = codigo.keys.any((r) => r.startsWith('src/'));
        final imports = [
          if (conSrc)
            'import os\nimport sys\n\n'
                "sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'src'))",
          for (final e in codigo.entries)
            'from ${e.key.replaceFirst(RegExp(r'^src/'), '').replaceFirst(RegExp(r'(?:/__init__)?\.py$'), '').replaceAll('/', '.')} import ${_nombres(e.value, casos).join(', ')}'
        ].where((l) => !l.endsWith('import ')).join('\n');
        return 'import unittest\n\n$imports\n\n\nclass PruebasNuevas(unittest.TestCase):\n'
            '${cada((n, c, t) => '    def test_caso_$n(self):\n        # $t\n${usa(c, '        ', punto: false)}'
                '${c.esError ? '        with self.assertRaises(Exception):\n            ${c.llama}\n' : decimal.hasMatch(c.da) || c.regla ? '        self.assertAlmostEqual(${c.llama}, ${c.da})\n' : '        self.assertEqual(${c.llama}, ${c.da})\n'}')}'
            '\n\nif __name__ == \'__main__\':\n    unittest.main()\n';
      case 'js' || 'ts':
        final imports = [
          for (final e in codigo.entries) ..._importaJs(ext, e.key, e.value, casos)
        ].join('\n');
        final any = ext == 'ts' ? ': any' : '';
        return "${ext == 'ts' ? "import test from 'node:test';\nimport assert from 'node:assert/strict';" : "const test = require('node:test');\nconst assert = require('node:assert/strict');"}\n$imports\n\n"
            'function igual(real$any, esperado$any) {\n'
            "  if (typeof real === 'number' && typeof esperado === 'number' && Math.abs(real - esperado) < 1e-6) return assert.ok(true);\n"
            '  assert.deepEqual(real, esperado);\n}\n\n'
            "${cada((n, c, t) => "test('caso $n: $t', () => {\n${usa(c, '  ')}  ${c.esError ? 'assert.throws(() => ${c.llama});' : 'igual(${c.llama}, ${c.da});'}\n});\n")}";
      case 'go':
        final paquete = RegExp(r'^package (\w+)', multiLine: true).firstMatch(todo)?[1] ?? 'proyecto';
        bool conError(Caso c) => RegExp(r'^(?:\w+\.)?(\w+)\(').firstMatch(c.llama)?[1] is String && RegExp(
                'func\\s*(?:\\([^)]*\\)\\s*)?${RegExp.escape(RegExp(r'^(?:\w+\.)?(\w+)\(').firstMatch(c.llama)![1]!)}\\([^)]*\\)\\s*\\([^)]*\\berror\\)')
            .hasMatch(todo);
        bool soloError(Caso c) {
          final f = RegExp(r'^(?:\w+\.)?(\w+)\(').firstMatch(c.llama)?[1];
          return f != null && RegExp('func\\s*(?:\\([^)]*\\)\\s*)?$f\\([^)]*\\)\\s*error\\b').hasMatch(todo);
        }
        return 'package $paquete\n\nimport (\n\t"fmt"\n\t"math"\n\t"testing"\n)\n\n'
            'func igual(real, esperado any) bool {\n\ta, b := fmt.Sprint(real), fmt.Sprint(esperado)\n\tif a == b {\n\t\treturn true\n\t}\n'
            '\tvar x, y float64\n\tif n, _ := fmt.Sscan(a, &x); n != 1 {\n\t\treturn false\n\t}\n\tif n, _ := fmt.Sscan(b, &y); n != 1 {\n\t\treturn false\n\t}\n\treturn math.Abs(x-y) < 1e-6\n}\n\n'
            '${cada((n, c, t) => 'func TestCaso$n(t *testing.T) {\n\t// $t\n${usa(c, '\t', punto: false)}'
                '${c.esError ? conError(c) ? '\tif _, err := ${c.llama}; err == nil {\n\t\tt.Fatal("tenía que dar un error")\n\t}\n' : soloError(c) ? '\tif err := ${c.llama}; err == nil {\n\t\tt.Fatal("tenía que dar un error")\n\t}\n' : '\tdefer func() {\n\t\tif recover() == null {\n\t\t\tt.Fatal("tenía que dar un error")\n\t\t}\n\t}()\n\t${c.llama}\n'.replaceAll('null', 'nil')
                    : conError(c) ? '\treal, err := ${c.llama}\n\tif err != nil {\n\t\tt.Fatal(err)\n\t}\n\tif !igual(real, ${c.da}) {\n\t\tt.Fatalf("esperado %v, obtenido %v", ${c.da}, real)\n\t}\n'
                        : '\tif real := ${c.llama}; !igual(real, ${c.da}) {\n\t\tt.Fatalf("esperado %v, obtenido %v", ${c.da}, real)\n\t}\n'}}\n')}';
      case 'rs':
        String firma(Caso c) {
          final f = RegExp(r'(\w+)\((?:[^()]|\([^()]*\))*\)$').firstMatch(c.llama)?[1];
          return f == null ? '' : RegExp('fn\\s+$f\\b[^{;]*').stringMatch(todo) ?? '';
        }
        return '${codigo.keys.any((k) => k.endsWith('main.rs')) ? '' : 'use proyecto::*;\n\n'}'
            '${cada((n, c, t) {
              final r = RegExp(r'->\s*(?:[\w:]*::)?(Result|Option)\b').firstMatch(firma(c))?[1];
              final entera = RegExp(r'^(Ok|Err|Some|None)\b').hasMatch(c.da) || c.llama.endsWith('unwrap()');
              final mal = c.esError || c.da.startsWith('Err(');
              final x = decimal.hasMatch(c.da) && r == null ? '    assert!(((${c.llama}) - (${c.da})).abs() < 1e-6, "obtenido {:?}", ${c.llama});\n'
                  : '    assert_eq!(${c.llama}${r != null && !entera ? '.unwrap()' : ''}, ${c.da});\n';
              return '${mal && r == null ? '#[test]\n#[should_panic]\n' : '#[test]\n'}fn caso_$n() {\n    // $t\n${usa(c, '    ')}'
                  '${mal ? r == 'Result' ? '    assert!((${c.llama}).is_err());\n' : r == 'Option' ? '    assert!((${c.llama}).is_none());\n' : '    let _ = ${c.llama};\n' : x}}\n';
            })}';
      case 'rb':
        return "require 'minitest/autorun'\n${codigo.keys.map((k) => "require_relative '../${k.replaceFirst('.rb', '')}'\n").join()}\n"
            'class PruebasNuevas < Minitest::Test\n'
            '${cada((n, c, t) => '  def test_caso_$n\n    # $t\n${usa(c, '    ', punto: false)}'
                '${c.esError ? '    assert_raises(StandardError) { ${c.llama} }\n' : c.da == 'nil' ? '    assert_nil(${c.llama})\n' : decimal.hasMatch(c.da) || c.regla ? '    assert_in_delta(${c.da}, ${c.llama}, 1e-6)\n' : '    assert_equal(${_llaves(c.da)}, ${c.llama})\n'}  end\n')}end\n';
      case 'php':
        return '<?php\n${codigo.keys.map((k) => "require_once __DIR__ . '/../$k';\n").join()}\n\$mal = 0;\n'
            'function igual(\$real, \$esperado) {\n    return \$real === \$esperado || (is_numeric(\$real) && is_numeric(\$esperado) && !is_string(\$real) && abs(\$real - \$esperado) < 1e-6);\n}\n\n'
            '${cada((n, c, t) => '// $t\ntry {\n${usa(c, '    ')}'
                '${c.esError ? '    \$real = ${c.llama};\n    fwrite(STDERR, "MAL caso $n: tenía que dar un error\\n");\n    \$mal++;\n} catch (Throwable \$e) {\n}\n'
                    : '    \$real = ${c.llama};\n    if (!igual(\$real, ${c.da})) {\n        fwrite(STDERR, "MAL caso $n: esperado " . var_export(${c.da}, true) . ", obtenido " . var_export(\$real, true) . "\\n");\n        \$mal++;\n    }\n'
                        '} catch (Throwable \$e) {\n    fwrite(STDERR, "MAL caso $n: " . \$e->getMessage() . "\\n");\n    \$mal++;\n}\n'}')}'
            'exit(\$mal > 0 ? 1 : 0);\n';
      case 'c':
        final cabeceras = codigo.keys.where((k) => k.endsWith('.h')).toList();
        if (cabeceras.isEmpty) return null;
        return '#include <assert.h>\n#include <math.h>\n#include <stdio.h>\n#include <stdlib.h>\n#include <string.h>\n'
            '${cabeceras.map((h) => '#include "../$h"\n').join()}\nint main(void) {\n    int mal = 0;\n'
            '${cada((n, c, t) => '    { /* $t */\n${usa(c, '        ')}        if (!(${c.da.startsWith('"') ? 'strcmp(${c.llama}, ${c.da}) == 0' : decimal.hasMatch(c.da) ? '(${c.llama}) - (${c.da}) < 1e-6 && (${c.da}) - (${c.llama}) < 1e-6' : '(${c.llama}) == (${c.da})'})) {\n'
                '            fprintf(stderr, "MAL caso $n: no da el valor esperado\\n");\n            mal++;\n        }\n    }')}\n'
            '    assert(mal == 0);\n    return 0;\n}\n';
      case 'cpp':
        final incluye = codigo.keys.where((k) => RegExp(r'\.h(pp)?$').hasMatch(k)).toList();
        if (incluye.isEmpty) return null;
        return '#include <cassert>\n#include <iostream>\n#include <map>\n#include <string>\n#include <vector>\n'
            '${incluye.map((h) => '#include "../$h"\n').join()}\nint main() {\n    int mal = 0;\n'
            '${cada((n, c, t) => '    try { // $t\n${usa(c, '        ')}'
                '${c.esError ? '        (void)(${c.llama});\n        std::cerr << "MAL caso $n: tenía que dar un error\\n";\n        mal++;\n    } catch (...) {\n    }'
                    : '        if (!((${c.llama}) == (${c.da}))) {\n            std::cerr << "MAL caso $n: no da el valor esperado\\n";\n            mal++;\n        }\n    } catch (...) {\n        std::cerr << "MAL caso $n: excepción\\n";\n        mal++;\n    }'}')}\n'
            '    assert(mal == 0);\n    return 0;\n}\n';
      case 'java':
        return 'import java.util.*;\n\npublic class NuevaTest {\n    static boolean igual(Object real, Object esperado) {\n'
            '        if (real instanceof Number && esperado instanceof Number) return Math.abs(((Number) real).doubleValue() - ((Number) esperado).doubleValue()) < 1e-6;\n'
            '        return Objects.equals(String.valueOf(real), String.valueOf(esperado));\n    }\n\n'
            '    public static void main(String[] args) {\n        int mal = 0;\n'
            '${cada((n, c, t) => '        try { // $t\n${usa(c, '            ')}'
                '${c.esError ? '            ${c.llama};\n            System.err.println("MAL caso $n: tenía que dar un error");\n            mal++;\n        } catch (Throwable e) {\n        }'
                    : '            Object real = ${c.llama};\n            if (!igual(real, ${c.da})) {\n                System.err.println("MAL caso $n: obtenido " + real);\n                mal++;\n            }\n        } catch (Throwable e) {\n            System.err.println("MAL caso $n: " + e);\n            mal++;\n        }'}')}\n'
            '        if (mal > 0) throw new AssertionError(mal + " casos");\n    }\n}\n';
      case 'flutter':
        return "import 'package:flutter_test/flutter_test.dart';\n${codigo.keys.map((k) => "import '../$k';\n").join()}\n"
            'void igual(Object? real, Object? esperado) => expect(real is num && esperado is num\n'
            "    ? (real - esperado).abs() < 1e-6 : '\$real' == '\$esperado', isTrue,\n    reason: 'esperado \$esperado, obtenido \$real');\n\nvoid main() {\n"
            "${cada((n, c, t) => "  test('caso $n: $t', () {\n${usa(c, '    ')}"
                "${c.esError ? '    expect(() => ${c.llama}, throwsA(anything));\n' : '    igual(${c.llama}, ${c.da});\n'}  });")}\n}\n";
      case 'dart':
        return '${codigo.keys.map((k) => "import '../$k';\n").join()}\n'
            'bool igual(Object? real, Object? esperado) => real is num && esperado is num\n'
            "    ? (real - esperado).abs() < 1e-6\n    : '\$real' == '\$esperado';\n\nvoid main() {\n  var mal = 0;\n"
            '${cada((n, c, t) => '  try { // $t\n${usa(c, '    ')}'
                '${c.esError ? "    ${c.llama};\n    print('MAL caso $n: tenía que dar un error');\n    mal++;\n  } catch (_) {}"
                    : "    final real = ${c.llama};\n    if (!igual(real, ${c.da})) {\n      print('MAL caso $n: obtenido \$real');\n      mal++;\n    }\n  } catch (e) {\n    print('MAL caso $n: \$e');\n    mal++;\n  }"}')}\n'
            "  if (mal > 0) throw StateError('\$mal casos');\n  print('TESTS_OK');\n}\n";
    }
    return null;
  }

  static String _llaves(String s) => s.startsWith('{') ? '($s)' : s;

  /// Casos que fallan según la salida, contando desde 0; `null` si no se
  /// ejecutaron (no compila o no carga).
  static Set<int>? fallan(String salida, int total) {
    final out = <int>{};
    for (final l in salida.split('\n')) {
      final m = RegExp(r'(?:\bMAL |FAIL: |ERROR: |not ok\b.*|#|\btest |-\d+: )(?:Test|test_)?caso[_ ]?(\d+)\b(.*)', caseSensitive: false).firstMatch(l);
      if (m == null || (l.startsWith('test ') && !m[2]!.contains('FAILED')) ||
          (RegExp(r'^\d\d:\d\d ').hasMatch(l) && !l.contains('[E]'))) {
        continue;
      }
      final n = int.parse(m[1]!);
      if (n >= 1 && n <= total) out.add(n - 1);
    }
    return out.isEmpty ? null : out;
  }
}
