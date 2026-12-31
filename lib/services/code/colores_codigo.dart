// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/colores_codigo.dart
//
// Qué es cada trozo de un código: función, variable, tipo, texto… en cualquier
// lenguaje. Dos pasos: la gramática del paquete `highlight` separa textos,
// comentarios y palabras propias; lo que deja sin nombre se lee aquí palabra a
// palabra, por lo que tiene alrededor. No es un compilador: no sabe de otros
// archivos, y a cambio vale para todos los lenguajes y mientras se escribe.
//
// Sin colores ni Flutter: eso es de `lib/widgets/code_block.dart`.

import 'dart:math' as math;

import 'package:highlight/highlight_core.dart' show Highlight, Node;
import 'package:highlight/languages/all.dart' show allLanguages;

enum ClaseCodigo {
  texto,
  clave,
  tipo,
  funcion,
  variable,
  propiedad,
  constante,
  cadena,
  comentario,
  meta,
  etiqueta,
}

/// De [ini] a [fin], sin incluirlo, todo es de la misma [clase].
class TramoCodigo {
  final int ini, fin;
  final ClaseCodigo clase;
  const TramoCodigo(this.ini, this.fin, this.clase);

  @override
  bool operator ==(Object other) =>
      other is TramoCodigo &&
      other.ini == ini &&
      other.fin == fin &&
      other.clase == clase;
  @override
  int get hashCode => Object.hash(ini, fin, clase);
  @override
  String toString() => '$ini-$fin ${clase.name}';
}

abstract final class ColoresCodigo {
  static final Highlight _gramaticas = Highlight()
    ..registerLanguages(allLanguages);

  /// Extensión o alias → lenguaje, con los alias que declara cada uno.
  static final _porAlias = {
    for (final e in allLanguages.entries)
      for (final a in e.value.aliases ?? const <String>[])
        a.toLowerCase(): e.key,
  };

  static const _alias = {
    'sh': 'bash', 'shell': 'bash', 'zsh': 'bash', 'bashrc': 'bash', //
    'c': 'cpp', 'c++': 'cpp', 'h': 'cpp', 'cc': 'cpp', 'cxx': 'cpp',
    'hh': 'cpp', 'hxx': 'cpp', 'ino': 'cpp', 'cu': 'cpp', 'metal': 'cpp',
    'csharp': 'cs', 'c#': 'cs',
    'js': 'javascript', 'jsx': 'javascript', 'mjs': 'javascript',
    'cjs': 'javascript',
    'ts': 'typescript', 'tsx': 'typescript', 'mts': 'typescript',
    'cts': 'typescript',
    'py': 'python', 'pyi': 'python', 'kt': 'kotlin', 'kts': 'kotlin',
    'rs': 'rust', 'html': 'xml', 'vue': 'xml', 'svelte': 'xml', 'astro': 'xml',
    'yml': 'yaml', 'ps1': 'powershell', 'docker': 'dockerfile',
    'ex': 'elixir', 'exs': 'elixir', 'jl': 'julia', 'ml': 'ocaml',
    'mli': 'ocaml', 'f90': 'fortran', 'pas': 'delphi', 'asm': 'x86asm',
    's': 'x86asm', 'sv': 'verilog', 'toml': 'ini', 'arb': 'json',
    'frag': 'glsl', 'vert': 'glsl', 'comp': 'glsl', 'cmakelists.txt': 'cmake',
  };

  /// Sin gramática en el paquete: se leen enteros aquí.
  static const _sueltos = {
    'zig', 'v', 'gleam', 'odin', 'sol', 'wgsl', 'hlsl', 'tf', 'hcl', //
    'graphql', 'gql', 'prisma', 'nix', 'mojo', 'cairo', 'move',
  };

  /// Prosa y datos: sus palabras no son nombres de nada.
  static const _sinNombres = {
    'markdown', 'plaintext', 'xml', 'json', 'yaml', 'ini', 'diff', 'tex', //
    'css', 'http', 'properties', 'accesslog', 'asciidoc', 'bash', 'shell',
    'dos', 'dockerfile', 'makefile', 'htmlbars', 'handlebars', 'django',
    'twig', 'erb', 'haml', 'apache', 'nginx', 'gherkin', 'vim', 'scss',
    'less', 'stylus', 'pgn', 'dns', 'tap', 'ldif', 'x86asm', 'armasm',
    'avrasm', 'mipsasm', 'brainfuck', 'cos', 'dust', 'jboss-cli', 'crmsh',
  };

  /// Aquí la mayúscula no quiere decir «tipo» cuando va delante de un paréntesis.
  static const _funcionConMayuscula = {
    'go', 'cs', 'delphi', 'powershell', 'vbnet', 'vbscript', 'matlab', 'r', //
    'fortran', 'sql', 'pgsql', 'excel',
  };

  /// Palabras del lenguaje que su gramática no trae.
  static const _faltan = {
    'dart': {'required', 'late', 'sealed', 'final'},
    'javascript': {'async', 'await', 'of', 'static', 'get', 'set', 'from'},
    'typescript': {'async', 'await', 'of', 'readonly', 'keyof', 'satisfies'},
    'java': {'record', 'var', 'sealed', 'permits', 'yield'},
    'cs': {'record', 'init', 'required', 'var'},
    'rust': {'async', 'await', 'dyn'},
    'python': {'match', 'case', 'async', 'await'},
    'cpp': {'concept', 'requires', 'co_await', 'co_return', 'co_yield'},
  };

  static const _clavesComunes = {
    'fn', 'func', 'function', 'def', 'let', 'var', 'const', 'mut', 'pub', //
    'public', 'private', 'internal', 'external', 'if', 'else', 'elif', 'for',
    'while', 'loop', 'match', 'switch', 'case', 'break', 'continue', 'return',
    'struct', 'enum', 'union', 'type', 'interface', 'trait', 'impl', 'class',
    'contract', 'module', 'package', 'import', 'export', 'use', 'using',
    'from', 'as', 'in', 'is', 'and', 'or', 'not', 'try', 'catch', 'defer',
    'errdefer', 'throw', 'async', 'await', 'comptime', 'inline', 'static',
    'extern', 'with', 'then', 'inherit', 'rec', 'resource', 'variable',
    'output', 'provider', 'data', 'locals', 'model', 'mutation', 'query',
    'input', 'scalar', 'fragment', 'implements', 'extends', 'event', 'emit',
    'mapping', 'modifier', 'require', 'orelse', 'unreachable', 'assert',
  };

  static const _valores = {
    'true', 'false', 'null', 'nil', 'none', 'undefined', 'nan', 'infinity', //
    'nullptr',
  };

  static const _tipoBasico = {
    'int', 'double', 'bool', 'num', 'dynamic', 'void', 'char', 'float', //
    'long', 'short', 'byte', 'string', 'boolean', 'unsigned', 'signed',
    'str', 'usize', 'isize', 'u8', 'u16', 'u32', 'u64', 'i8', 'i16', 'i32',
    'i64', 'f32', 'f64', 'uint', 'uint8', 'uint16', 'uint32', 'uint64',
    'int8', 'int16', 'int32', 'int64', 'float32', 'float64', 'error', 'rune',
    'decimal', 'object', 'any', 'never', 'unknown', 'number', 'symbol',
    'size_t', 'auto', 'address', 'uint256', 'list', 'dict', 'set', 'tuple',
  };

  /// El lenguaje de una etiqueta (```dart), una extensión o un alias.
  static String? lenguaje(String? etiqueta) {
    if (etiqueta == null || etiqueta.isEmpty) return null;
    final l = etiqueta.toLowerCase();
    final n = _alias[l] ??
        (allLanguages.containsKey(l) ? l : _porAlias[l] ?? l);
    return allLanguages.containsKey(n) || _sueltos.contains(n) ? n : null;
  }

  /// El de un archivo: por su extensión o, si no tiene, por su nombre.
  static String? deRuta(String ruta) {
    final n = ruta.split(RegExp(r'[/\\]')).last.toLowerCase();
    if (_alias[n] case final l?) return l;
    final i = n.lastIndexOf('.');
    if (i >= 0) return lenguaje(n.substring(i + 1));
    return const {'dockerfile', 'makefile', 'gemfile', 'rakefile', 'podfile'}
            .contains(n)
        ? lenguaje(n)
        : null;
  }

  static final _vistos = <(String, String), List<TramoCodigo>>{};

  /// Los tramos de [codigo], en orden y sin huecos. [lenguaje] es uno de los que
  /// devuelve [lenguaje] o [deRuta]; sin él, todo es texto.
  static List<TramoCodigo> de(String codigo, String? lenguaje) {
    if (codigo.isEmpty) return const [];
    if (lenguaje == null) {
      return [TramoCodigo(0, codigo.length, ClaseCodigo.texto)];
    }
    final clave = (lenguaje, codigo);
    // Las listas se vuelven a dibujar con el mismo texto muchas veces.
    final t = _vistos.remove(clave) ?? _Lectura(codigo, lenguaje).tramos();
    _vistos[clave] = t;
    if (_vistos.length > 24) _vistos.remove(_vistos.keys.first);
    return t;
  }

  /// Los mismos tramos, línea a línea y contados desde el principio de cada una.
  static List<List<TramoCodigo>> porLineas(String codigo, String? lenguaje) =>
      reparte(codigo, de(codigo, lenguaje));

  /// [tramos] de [codigo], repartidos en sus líneas.
  static List<List<TramoCodigo>> reparte(
      String codigo, List<TramoCodigo> tramos) {
    final out = <List<TramoCodigo>>[[]];
    var base = 0;
    for (final t in tramos) {
      var a = t.ini;
      while (true) {
        final n = codigo.indexOf('\n', a);
        final corte = n < 0 || n >= t.fin ? t.fin : n;
        if (corte > a) {
          out.last.add(TramoCodigo(a - base, corte - base, t.clase));
        }
        if (corte == t.fin) break;
        base = a = corte + 1;
        out.add([]);
      }
    }
    return out;
  }

  /// [tramos] de [antes] puestos sobre [ahora]: lo de alrededor de lo escrito
  /// conserva su color mientras se vuelve a leer el archivo.
  static List<TramoCodigo> mueve(
      List<TramoCodigo> tramos, String antes, String ahora) {
    if (tramos.isEmpty || ahora.isEmpty) {
      return [
        if (ahora.isNotEmpty) TramoCodigo(0, ahora.length, ClaseCodigo.texto)
      ];
    }
    final tope = math.min(antes.length, ahora.length);
    var p = 0;
    while (p < tope && antes.codeUnitAt(p) == ahora.codeUnitAt(p)) {
      p++;
    }
    var s = 0;
    while (s < tope - p &&
        antes.codeUnitAt(antes.length - 1 - s) ==
            ahora.codeUnitAt(ahora.length - 1 - s)) {
      s++;
    }
    final fin = antes.length - s, d = ahora.length - antes.length;
    final j = _Junta();
    // Lo nuevo toma la clase de lo que tiene a la izquierda.
    var clase = tramos.first.clase;
    for (final t in tramos) {
      if (t.ini >= p) break;
      clase = t.clase;
      j.pon(t.ini, math.min(t.fin, p), clase);
    }
    j.pon(p, fin + d, clase);
    for (final t in tramos) {
      if (t.fin > fin) j.pon(math.max(t.ini, fin) + d, t.fin + d, t.clase);
    }
    return j.tramos;
  }
}

/// Une los tramos seguidos de la misma clase.
class _Junta {
  final tramos = <TramoCodigo>[];
  void pon(int a, int b, ClaseCodigo c) {
    if (b <= a) return;
    if (tramos.isNotEmpty && tramos.last.clase == c && tramos.last.fin == a) {
      tramos.last = TramoCodigo(tramos.last.ini, b, c);
    } else {
      tramos.add(TramoCodigo(a, b, c));
    }
  }
}

class _Lectura {
  final String codigo, lenguaje;
  _Lectura(this.codigo, this.lenguaje);
  final _j = _Junta();
  int _aqui = 0;

  List<TramoCodigo> tramos() {
    if (allLanguages.containsKey(lenguaje)) {
      try {
        final nodos =
            ColoresCodigo._gramaticas.parse(codigo, language: lenguaje).nodes ??
                const <Node>[];
        _nodos(nodos, null, lenguaje, null);
        if (_aqui == codigo.length) return _j.tramos;
      } catch (_) {
        // Una gramática que se atasca no deja el archivo sin colores.
      }
      _j.tramos.clear();
    }
    _aqui = 0;
    _entero();
    return _j.tramos;
  }

  void _nodos(
      List<Node> nodos, ClaseCodigo? fija, String lengua, String? padre) {
    for (final n in nodos) {
      final nombre = n.className;
      // El guion de una página: la gramática adivina su lenguaje y en los cortos falla.
      if (lengua == 'xml' && _enGuion()) {
        final t = _de(n), base = _aqui;
        if (!codigo.startsWith(t, base)) throw StateError('texto cambiado');
        for (final x in _Lectura(t, 'javascript').tramos()) {
          _j.pon(base + x.ini, base + x.fin, x.clase);
        }
        _aqui += t.length;
        continue;
      }
      if (n.value case final v?) {
        final b = _aqui + v.length;
        // Los colores valen si el texto es el mismo, letra a letra.
        if (b > codigo.length || !codigo.startsWith(v, _aqui)) {
          throw StateError('la gramática ha cambiado el texto');
        }
        final c = _clase(nombre, lengua, padre, v, b) ?? fija;
        c == null ? _palabras(_aqui, b, lengua) : _j.pon(_aqui, b, c);
        _aqui = b;
      } else if (n.children case final hijos?) {
        // Un lenguaje dentro de otro, como el guion de una página.
        if (fija == null && nombre != null && allLanguages.containsKey(nombre)) {
          _nodos(hijos, null, nombre, null);
        } else if (nombre == 'subst' ||
            const {'function', 'class', 'params'}.contains(nombre)) {
          // Dentro de un texto, `${…}` vuelve a ser código.
          _nodos(hijos, fija == ClaseCodigo.comentario ? fija : null, lengua,
              nombre == 'params' ? padre : nombre);
        } else {
          final t = _de(n);
          final dentro = fija == ClaseCodigo.comentario
              ? fija
              : _clase(nombre, lengua, padre, t, _aqui + t.length) ?? fija;
          _nodos(hijos, dentro, lengua, nombre ?? padre);
        }
      }
    }
  }

  static final _abreGuion = RegExp(r'^<script\b[^>]*>$', caseSensitive: false);
  bool _enGuion() {
    if (_aqui == 0 || _letra(_aqui - 1) != 0x3e) return false;
    final i = codigo.lastIndexOf('<', _aqui - 1);
    return i >= 0 && _abreGuion.hasMatch(codigo.substring(i, _aqui));
  }

  static String _de(Node n) =>
      n.value ?? (n.children ?? const []).map(_de).join();

  ClaseCodigo? _clase(
      String? nombre, String lengua, String? padre, String texto, int fin) {
    switch (nombre) {
      case 'comment' || 'quote' || 'doctag':
        return ClaseCodigo.comentario;
      case 'string' || 'regexp' || 'link' || 'char' || 'character' || 'code':
        return ClaseCodigo.cadena;
      case 'number' || 'literal' || 'symbol' || 'bullet':
        return ClaseCodigo.constante;
      case 'keyword' || 'meta-keyword' || 'operator' || 'selector-pseudo':
        final t = texto.toLowerCase();
        return ColoresCodigo._valores.contains(t)
            ? ClaseCodigo.constante
            : ColoresCodigo._tipoBasico.contains(t) && lengua != 'python'
                ? ClaseCodigo.tipo
                : ClaseCodigo.clave;
      case 'built_in' || 'builtin-name':
        if (ColoresCodigo._valores.contains(texto.toLowerCase())) {
          return ClaseCodigo.constante;
        }
        return lengua == 'bash' ||
                texto.endsWith('!') ||
                _llama(fin, lengua) && !_mayuscula(texto)
            ? ClaseCodigo.funcion
            : ClaseCodigo.tipo;
      case 'type' || 'class' || 'constructor' || 'module':
        return ClaseCodigo.tipo;
      case 'title':
        return padre == 'class' ||
                _mayuscula(texto) && !_llama(fin, lengua)
            ? ClaseCodigo.tipo
            : ClaseCodigo.funcion;
      case 'section' || 'tag' || 'selector-tag' || 'template-tag' || 'strong':
        return ClaseCodigo.etiqueta;
      case 'name':
        return ColoresCodigo._sinNombres.contains(lengua)
            ? ClaseCodigo.etiqueta
            : ClaseCodigo.funcion;
      case 'attr' || 'attribute' || 'selector-attr':
        return ClaseCodigo.propiedad;
      case 'variable' || 'template-variable':
        return ClaseCodigo.variable;
      case 'selector-class' || 'selector-id':
        return ClaseCodigo.funcion;
      case 'meta' || 'meta-string':
        return ClaseCodigo.meta;
      case 'addition':
        return ClaseCodigo.cadena;
      case 'deletion':
        return ClaseCodigo.etiqueta;
      default:
        return null;
    }
  }

  static final _palabra = RegExp(r'[\p{L}_$][\p{L}\p{N}_$]*', unicode: true);
  static final _tipos = RegExp(r'\s*(::)?<[\p{L}\p{N}_\s,.<>?&\[\]]{0,80}>\s*\(',
      unicode: true);
  static final _constante = RegExp(r'^[A-Z][A-Z0-9_]+$');
  static final _letraMayor = RegExp(r'^[_$]*\p{Lu}', unicode: true);

  static bool _mayuscula(String p) => _letraMayor.hasMatch(p);

  int _letra(int i) => i < 0 || i >= codigo.length ? 0 : codigo.codeUnitAt(i);
  static bool _hueco(int c) => c == 32 || c == 9;

  /// Lo que sigue a [fin] es una llamada: `f(`, `f<T>(` o `f!(`.
  bool _llama(int fin, String lengua) {
    var i = fin;
    if (lengua == 'rust' && _letra(i) == 0x21) return true;
    while (_hueco(_letra(i))) {
      i++;
    }
    final c = _letra(i);
    if (c == 0x28) return true;
    return (c == 0x3c || c == 0x3a) && _tipos.matchAsPrefix(codigo, fin) != null;
  }

  void _palabras(int a, int b, String lengua) {
    if (ColoresCodigo._sinNombres.contains(lengua)) {
      return _j.pon(a, b, ClaseCodigo.texto);
    }
    var i = a;
    for (final m in _palabra.allMatches(codigo.substring(a, b))) {
      final ini = a + m.start, fin = a + m.end;
      _j.pon(i, ini, ClaseCodigo.texto);
      _j.pon(ini, fin, _nombre(m[0]!, ini, fin, lengua));
      i = fin;
    }
    _j.pon(i, b, ClaseCodigo.texto);
  }

  ClaseCodigo _nombre(String p, int ini, int fin, String lengua) {
    var k = ini - 1;
    while (_hueco(_letra(k))) {
      k--;
    }
    final c = _letra(k), d = _letra(k - 1);
    // `a.b`, `a->b` y `a::b`; `0..n` no, y `..b` solo en Dart.
    final miembro = c == 0x2e && (d != 0x2e || lengua == 'dart' && _letra(k - 2) != 0x2e) ||
        c == 0x3e && d == 0x2d && const {'cpp', 'php', 'perl'}.contains(lengua) ||
        c == 0x3a && d == 0x3a;
    if (!miembro) {
      if (ColoresCodigo._faltan[lengua]?.contains(p) ?? false) {
        if (!_llama(fin, lengua) && _letra(fin) != 0x2e) return ClaseCodigo.clave;
      }
      if (ColoresCodigo._valores.contains(p.toLowerCase())) {
        return ClaseCodigo.constante;
      }
    }
    final grande = _mayuscula(p);
    if (_llama(fin, lengua)) {
      final funcion = !grande ||
          ColoresCodigo._funcionConMayuscula.contains(lengua) ||
          miembro && c == 0x2e;
      return funcion ? ClaseCodigo.funcion : ClaseCodigo.tipo;
    }
    if (_constante.hasMatch(p)) return ClaseCodigo.constante;
    if (grande && !(miembro && lengua == 'go')) return ClaseCodigo.tipo;
    if (miembro) return ClaseCodigo.propiedad;
    // `{nombre: valor}` y `f(nombre: valor)`.
    var s = fin;
    while (_hueco(_letra(s))) {
      s++;
    }
    if (_letra(s) == 0x3a && _letra(s + 1) != 0x3a && !_firma.contains(lengua)) {
      while (const {32, 9, 10, 13}.contains(_letra(k))) {
        k--;
      }
      if (const {0x7b, 0x2c, 0x28}.contains(_letra(k))) {
        return ClaseCodigo.propiedad;
      }
    }
    return ClaseCodigo.variable;
  }

  /// Aquí `a: b` declara `a` con su tipo.
  static const _firma = {'python', 'kotlin', 'typescript', 'scala', 'delphi'};

  static final _piezas = RegExp(
      r'(?<c>/\*[\s\S]*?(?:\*/|$)|//[^\n]*|#(?![\[{(])[^\n]*)'
      '|(?<s>"(?:\\\\.|[^"\\\\\n])*"?|\'(?:\\\\.|[^\'\\\\\n])*\'?|`[^`]*`?)'
      r'|(?<n>\b\d[\w.]*)'
      r'|(?<m>@\w+)'
      r'|(?<p>[\p{L}_$][\p{L}\p{N}_$]*)',
      unicode: true);

  /// Un lenguaje sin gramática: lo que casi todos escriben igual.
  void _entero() {
    var i = 0;
    for (final m in _piezas.allMatches(codigo)) {
      _j.pon(i, m.start, ClaseCodigo.texto);
      final p = m.namedGroup('p');
      _j.pon(
          m.start,
          m.end,
          p != null
              ? _suelta(p, m.start, m.end)
              : m.namedGroup('c') != null
                  ? ClaseCodigo.comentario
                  : m.namedGroup('s') != null
                      ? ClaseCodigo.cadena
                      : m.namedGroup('n') != null
                          ? ClaseCodigo.constante
                          : ClaseCodigo.meta);
      i = m.end;
    }
    _j.pon(i, codigo.length, ClaseCodigo.texto);
  }

  ClaseCodigo _suelta(String p, int ini, int fin) =>
      _letra(ini - 1) == 0x2e
          ? _nombre(p, ini, fin, lenguaje)
          : ColoresCodigo._clavesComunes.contains(p)
              ? ClaseCodigo.clave
              : ColoresCodigo._tipoBasico.contains(p)
                  ? ClaseCodigo.tipo
                  : _nombre(p, ini, fin, lenguaje);
}
