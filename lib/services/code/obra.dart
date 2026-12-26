// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/obra.dart
//
// Proyecto nuevo en cualquier lenguaje: qué lenguaje pide el encargo, dónde va
// cada archivo y qué configuración necesita. Lo fijo lo pone el código; el
// modelo escribe un archivo cada vez.

import 'app_datos_piezas.dart';
import 'lenguajes.dart';

class Obra {
  final String nombre, extension;

  /// Carpeta de los archivos de código y archivo si el encargo no pide varios.
  final String carpeta, principal;
  final Map<String, String> configuracion;

  /// Cómo se reparte el código en este lenguaje, para el modelo.
  final String regla;
  final int maximo;

  /// Dónde va su prueba; vacío: `tests/test_nueva.<ext>`.
  final String prueba;
  const Obra(this.nombre, this.extension, this.principal,
      {this.carpeta = '', this.configuracion = const {}, this.regla = '', this.maximo = 4,
      this.prueba = ''});

  String get rutaPrueba => prueba.isEmpty ? 'tests/test_nueva.$extension' : prueba;

  bool get esFlutter => identical(this, flutter);
  static final pideFlutter = RegExp(r'\bflutter\b', caseSensitive: false);

  /// App de Flutter: la lógica en su archivo, sin interfaz, para poder probarla.
  static final flutter = Obra('Flutter', 'dart', 'lib/main.dart',
      prueba: 'test/logica_test.dart',
      carpeta: 'lib/',
      maximo: 3,
      configuracion: {
        'pubspec.yaml': PiezasApp.pubspec('mi_app'),
        'web/index.html': PiezasApp.indice.replaceFirst('@@titulo@@', 'Mi app'),
      },
      regla: 'Material 3, sin paquetes externos. Importa los otros archivos por su nombre, sin carpeta. Textos en español.');

  static const _propias = {
    'py': Obra('Python', 'py', 'principal.py',
        prueba: 'tests/test_nueva.py',
        regla: 'Solo la biblioteca estándar. Importa los otros archivos por su nombre.'),
    'js': Obra('JavaScript', 'js', 'src/index.js',
        prueba: 'test/nueva.test.js',
        carpeta: 'src/',
        configuracion: {'package.json': '{\n  "name": "proyecto",\n  "version": "1.0.0"\n}\n'},
        regla: 'CommonJS: exporta con module.exports = { … } e importa con require. Sin paquetes externos.'),
    'ts': Obra('TypeScript', 'ts', 'src/index.ts',
        prueba: 'test/nueva.test.ts',
        carpeta: 'src/',
        configuracion: {'package.json': '{\n  "name": "proyecto",\n  "version": "1.0.0",\n  "type": "module"\n}\n'},
        regla: 'Exporta con export e importa con la extensión .ts. Sin enum ni paquetes externos.'),
    'go': Obra('Go', 'go', 'principal.go',
        prueba: 'nueva_test.go',
        configuracion: {'go.mod': 'module proyecto\n\ngo 1.21\n'},
        regla: 'Todos los archivos empiezan por «package proyecto», salvo que se pida un programa '
            'ejecutable: entonces todos «package main». Solo la biblioteca estándar. No dejes imports sin usar.'),
    'rs': Obra('Rust', 'rs', 'src/lib.rs',
        prueba: 'tests/nueva.rs',
        carpeta: 'src/',
        maximo: 1,
        configuracion: {
          'Cargo.toml': '[package]\nname = "proyecto"\nversion = "0.1.0"\nedition = "2021"\n\n[dependencies]\n'
        },
        regla: 'Las funciones y tipos que usan otros llevan pub. Sin crates externos.'),
    'rb': Obra('Ruby', 'rb', 'lib/principal.rb',
        prueba: 'test/nueva_test.rb', carpeta: 'lib/', regla: 'Sin gemas.'),
    'php': Obra('PHP', 'php', 'src/principal.php', carpeta: 'src/', regla: 'Sin Composer.'),
    'c': Obra('C', 'c', 'src/principal.c', carpeta: 'src/', maximo: 1,
        regla: 'C11 y la biblioteca estándar. Sin función main, salvo que se pida un programa ejecutable.'),
    'cpp': Obra('C++', 'cpp', 'src/principal.cpp', carpeta: 'src/', maximo: 1,
        regla: 'C++17 y la biblioteca estándar. Sin función main, salvo que se pida un programa ejecutable.'),
    'java': Obra('Java', 'java', 'src/Principal.java',
        prueba: 'test/NuevaTest.java', carpeta: 'src/',
        regla: 'Sin package ni bibliotecas externas. El archivo se llama como su clase pública.'),
    'cs': Obra('C#', 'cs', 'src/Principal.cs', carpeta: 'src/',
        regla: 'Sin paquetes NuGet. Sin función Main, salvo que se pida un programa ejecutable.'),
    'dart': Obra('Dart', 'dart', 'lib/principal.dart',
        // Sin package:test: se prueba con solo tener Dart.
        prueba: 'test/run.dart',
        carpeta: 'lib/',
        configuracion: {'pubspec.yaml': 'name: proyecto\nenvironment:\n  sdk: ^3.0.0\n'},
        regla: 'Solo bibliotecas dart:.'),
  };

  /// Nombre como lo escribe la gente → extensión.
  static const _alias = {
    'python': 'py', 'javascript': 'js', 'js': 'js', 'node': 'js', 'nodejs': 'js', 'node.js': 'js',
    'typescript': 'ts', 'ts': 'ts', 'golang': 'go', 'go': 'go', 'rust': 'rs', 'ruby': 'rb', 'php': 'php',
    'c': 'c', 'c++': 'cpp', 'cpp': 'cpp', 'java': 'java', 'dart': 'dart', 'bash': 'sh', 'shell': 'sh',
    'c#': 'cs', 'csharp': 'cs', 'kotlin': 'kt',
  };

  /// Nombres que también son palabras corrientes o letras: solo cuentan tras «en».
  static const _ambiguos = {'c', 'd', 'r', 'v', 'go', 'js', 'ts', 'node', 'dart', 'shell', 'bash', 'io', 'raku',
      'swift', 'scheme', 'crystal', 'factor', 'red', 'processing', 'ada', 'icon', 'logo', 'pascal', 'rust', 'ruby', 'java', 'lua', 'perl', 'nim', 'zig'};

  static final Map<String, String> _nombres = {
    for (final l in Lenguaje.todos) l.nombre.toLowerCase(): l.extensiones.first,
    ..._alias,
  };

  static final _crear = RegExp(
      r'\b(cre[ae]\w*|escrib\w+|haz\w*|hacer|constru\w+|desarroll\w+|gener\w+|program\w+|implement\w+|quiero|necesito|create|write|build|make)\b',
      caseSensitive: false);
  static final ruta = RegExp(r'(?<![\w./-])((?:[\w-]+/)*[\w-]+\.([A-Za-z][A-Za-z0-9+]{0,5}))(?![\w/])');

  /// Cómo carga el código una prueba en este lenguaje.
  String get pista => switch (extension) {
        'py' => 'Usa unittest e importa el código por su nombre de módulo, sin carpeta.',
        'js' => "Usa node:test y node:assert/strict con require('../src/…').",
        'go' => 'Mismo paquete que el código. Usa solo testing.',
        'rs' => 'Es una prueba de integración: empieza por «use proyecto::…;» y usa #[test].',
        'rb' => "Usa minitest/autorun y require_relative '../lib/…'.",
        'php' => 'Es un programa sin PHPUnit: carga el código con require_once y acaba con exit(1) si algo no se cumple.',
        'dart' => "Es un programa con main, sin package:test: importa '../lib/…', lanza StateError si algo no "
            "se cumple y al final hace print('TESTS_OK').",
        _ => '',
      };

  /// Lo que hay que construir, o `null` si el encargo no pide crear código.
  /// [porDefecto]: extensión si no dice con qué lenguaje.
  static Obra? para(String encargo, {String? porDefecto}) {
    if (!_crear.hasMatch(encargo)) return null;
    if (pideFlutter.hasMatch(encargo)) return flutter;
    final e = _extension(encargo) ?? porDefecto;
    if (e == null) return null;
    return _propias[e] ?? _general(e);
  }

  static Obra? _general(String e) {
    final l = Lenguaje.de('x.$e');
    return l == null ? null : Obra(l.nombre, e, 'src/principal.$e', carpeta: 'src/', maximo: 1, prueba: l.archivo ?? '',
        regla: 'Solo lo que trae ${l.nombre}, sin bibliotecas externas.');
  }

  static String? _extension(String encargo) {
    final t = encargo.toLowerCase();
    // Un nombre de archivo es lo más claro.
    for (final r in rutas(encargo)) {
      final e = Lenguaje.extension(r);
      if (_propias.containsKey(e) || Lenguaje.de(r) != null) return e;
    }
    String? mejor;
    var largo = 0;
    _nombres.forEach((n, e) {
      if (n.length <= largo) return;
      final x = RegExp.escape(n);
      final re = _ambiguos.contains(n) || n.length < 4
          ? RegExp('(?:\\ben|\\bcon|\\bin|\\busando|lenguaje|proyecto|programa|app|aplicaci[oó]n)\\s+(?:de\\s+)?$x(?![\\w+#])')
          : RegExp('(?<![\\w.])$x(?![\\w+#])');
      if (re.hasMatch(t)) (mejor, largo) = (e, n.length);
    });
    return mejor;
  }

  static bool esCodigo(String r) =>
      _propias.containsKey(Lenguaje.extension(r)) ||
      const {'h', 'hpp', 'html', 'css'}.contains(Lenguaje.extension(r)) ||
      Lenguaje.de(r) != null;

  /// Archivos de código que nombra el encargo.
  static List<String> rutas(String encargo) => {
        for (final m in ruta.allMatches(encargo))
          if (esCodigo(m[1]!) && m[1]!.toLowerCase() != 'node.js') m[1]!
      }.toList();

  /// Lista de archivos que propuso el modelo («nombre.ext: qué hace»).
  List<(String, String)> leer(String texto) {
    final out = <String, String>{};
    for (final m in RegExp('^[\\s*`\\-\\d.]*([\\w/-]+\\.${RegExp.escape(extension)})`?\\s*[:—-]\\s*(.+)\$', multiLine: true)
        .allMatches(texto)) {
      final base = m[1]!.split('/').last;
      if (RegExp(r'test|prueba|spec', caseSensitive: false).hasMatch(base)) continue;
      out.putIfAbsent('$carpeta$base', () => m[2]!.trim());
      if (out.length == maximo) break;
    }
    return [for (final e in out.entries) (e.key, e.value)];
  }

  /// Primer problema de estructura, sin compilador: llaves que no casan, cadena
  /// sin cerrar… `null` si no se ve ninguno. Solo para lenguajes de llaves.
  static String? estructura(String ext, String t) {
    if (!const {'js', 'mjs', 'cjs', 'ts', 'go', 'rs', 'c', 'cpp', 'cc', 'h', 'java', 'kt', 'cs', 'swift', 'dart', 'php', 'py', 'json', 'scala', 'zig'}
        .contains(ext)) {
      return null;
    }
    const cierra = {')': '(', ']': '[', '}': '{'};
    final pila = <(String, int)>[];
    final almohadilla = ext == 'py' || ext == 'php';
    var linea = 1;
    for (var i = 0; i < t.length; i++) {
      final c = t[i];
      if (c == '\n') {
        linea++;
      } else if ((almohadilla && c == '#') || (ext != 'py' && t.startsWith('//', i))) {
        final f = t.indexOf('\n', i);
        if (f < 0) break;
        i = f - 1;
      } else if (ext != 'py' && t.startsWith('/*', i)) {
        final f = t.indexOf('*/', i + 2);
        if (f < 0) return 'línea $linea: comentario sin cerrar';
        linea += '\n'.allMatches(t.substring(i, f)).length;
        i = f + 1;
      } else if (c == '"' || c == '`' || c == "'") {
        // En Rust, 'a también es un tiempo de vida.
        if (c == "'" && ext == 'rs' && !RegExp(r"'(\\.[^']*|[^\\'])'").matchAsPrefix(t, i).existe) continue;
        final triple = t.startsWith(c * 3, i) && const {'py', 'dart', 'java', 'kt', 'swift', 'scala'}.contains(ext);
        final fin = triple ? c * 3 : c;
        var j = i + fin.length;
        while (j < t.length && !t.startsWith(fin, j)) {
          if (t[j] == r'\' && !(c == '`' && ext == 'go')) j++;
          if (j < t.length && t[j] == '\n') linea++;
          j++;
        }
        if (j >= t.length) return 'línea $linea: cadena sin cerrar';
        i = j + fin.length - 1;
      } else if ('([{'.contains(c)) {
        pila.add((c, linea));
      } else if (cierra[c] case final a?) {
        if (pila.isEmpty || pila.removeLast().$1 != a) return 'línea $linea: sobra «$c» o no casa con lo que abre';
      }
    }
    return pila.isEmpty ? null : 'línea ${pila.last.$2}: «${pila.last.$1}» sin cerrar';
  }
}

extension on Match? {
  bool get existe => this != null;
}
