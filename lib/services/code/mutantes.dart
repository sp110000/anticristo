// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/mutantes.dart
//
// Copias del programa con un solo cambio mecánico (`>=` por `>`, una llamada o
// una condición de menos…). Sirven para saber qué comprueba de verdad cada
// prueba. Pedirle al modelo que estropee el programa no basta: los pequeños lo
// devuelven intacto (medido con Qwen 3B: 5 de 5 en los encargos correctos).

class Mutantes {
  static const _parejas = {
    '===': '!==', '!==': '===', '==': '!=', '!=': '==',
    '>=': '>', '<=': '<', '>': '>=', '<': '<=',
    '&&': '||', '||': '&&', '+': '-', '-': '+', '*': '/', '/': '*',
  };
  static final _operador = RegExp(
      r'(?<=[\w)\]}"' "'" r'] ?)(===|!==|==|!=|>=|<=|&&|\|\||(?<![=<>-])>(?![>=])|<(?![<=])|'
      r'(?<![+*])\+(?![+=])|(?<!-)-(?![-=>])|(?<!\*)\*(?![*=])|/(?![/=*]))(?= ?[\w(\["' "'" r'`$!-])');
  static const _palabras = {
    'and': 'or', 'or': 'and', 'true': 'false', 'false': 'true',
    'True': 'False', 'False': 'True', 'ceil': 'floor', 'floor': 'ceil',
    'min': 'max', 'max': 'min',
  };
  static final _palabra = RegExp('(?<!\\w)(${_palabras.keys.join('|')})(?!\\w)');
  static final _numero = RegExp(r'(?<![\w.])\d+(?![\w.])');
  static final _llamada = RegExp(r'\.\w+[!?]?\(');
  static final _envuelve = RegExp(r'(?<!\w|(?<!\.\.)\.|new )(?:new )?(?:[A-Za-z_]\w*\.)?[A-Za-z_]\w*\(');
  static final _si = RegExp(r'(?<!\w)if ?\(');
  static final _siPy = RegExp(r'^(\s*)(el)?if (.+):(\s.*)?$');
  static const _noFuncion = {'if', 'for', 'while', 'switch', 'catch', 'return', 'function'};

  /// Los mutantes de [codigo] en las líneas que [antes] no tenía; las demás no
  /// son del encargo.
  static List<String> de(String codigo, String antes, String ruta, {int max = 80}) {
    final viejas = antes.split('\n').map((l) => l.trim()).toSet();
    final lineas = codigo.split('\n');
    final sangria = RegExp(r'\.(py|rb)$').hasMatch(ruta);
    final out = <String>{};
    for (var i = 0; i < lineas.length; i++) {
      final l = lineas[i];
      if (l.trim().isEmpty || viejas.contains(l.trim()) ||
          RegExp(r'^\s*(?:import|from|require|module\.exports|export \{|//|#|\*)').hasMatch(l)) {
        continue;
      }
      for (final n in _linea(l, sangria)) {
        if (n != l) out.add([...lineas.take(i), n, ...lineas.skip(i + 1)].join('\n'));
      }
    }
    if (out.length <= max) return out.toList();
    // Repartidos por todo el cambio, no solo por el principio.
    final todos = out.toList();
    return [for (var i = 0; i < max; i++) todos[i * todos.length ~/ max]];
  }

  static final _nombre = RegExp(r'\.\s*([A-Za-z_]\w*)|(?<!\w)([A-Za-z_]\w*)[!?]?\(');

  /// Funciones y propiedades que nombra [codigo].
  static Set<String> usa(String codigo) => {
        for (final l in codigo.split('\n'))
          for (final m in _nombre.allMatches(_tapado(l))) m[1] ?? m[2]!
      }..removeAll(_noFuncion);

  /// ¿Usa [defecto] algo que [codigo] no usa? Estropear es quitar o cambiar lo que hay.
  /// Un «defecto» que trae algo nuevo intenta cumplir la exigencia que al programa le
  /// falta: si una prueba lo nota, no demuestra que el programa la cumpla.
  static bool anade(String codigo, String defecto) {
    final hay = usa(codigo);
    return usa(defecto).any((n) => !hay.contains(n) && !hay.contains(_palabras[n]));
  }

  /// Los límites del código nuevo: cada número, el anterior y el siguiente.
  static Set<int> limites(String codigo, String antes) {
    final viejas = antes.split('\n').map((l) => l.trim()).toSet();
    return {
      for (final l in codigo.split('\n'))
        if (!viejas.contains(l.trim()))
          for (final n in _numero.allMatches(_tapado(l)))
            if (n[0]!.length < 6)
              for (final d in const [-1, 0, 1]) int.parse(n[0]!) + d
    };
  }

  /// La línea que cambia entre el código y su mutante.
  static String linea(String codigo, String mutante) {
    final a = codigo.split('\n'), b = mutante.split('\n');
    for (var i = 0; i < a.length && i < b.length; i++) {
      if (a[i] != b[i]) return b[i].trim();
    }
    return '';
  }

  static Iterable<String> _linea(String l, bool sangria) sync* {
    final m = _tapado(l);
    String con(int a, int b, String x) => l.replaceRange(a, b, x);
    for (final o in _operador.allMatches(m)) {
      yield con(o.start, o.end, _parejas[o[0]!]!);
    }
    for (final p in _palabra.allMatches(m)) {
      yield con(p.start, p.end, _palabras[p[0]!]!);
    }
    for (final n in _numero.allMatches(m)) {
      yield con(n.start, n.end, '${int.parse(n[0]!.length > 15 ? '0' : n[0]!) + 1}');
      if (n[0]!.length < 16) yield con(n.start, n.end, '${int.parse(n[0]!) - 1}');
    }
    // Una llamada menos en una cadena: x.trim().split() → x.split()
    for (final c in _llamada.allMatches(m)) {
      final f = _cierre(m, c.end - 1);
      if (f != null) yield con(c.start, f + 1, '');
    }
    // El argumento sin la función: sorted(x) → (x)
    for (final c in _envuelve.allMatches(m)) {
      final f = _cierre(m, c.end - 1);
      if (f == null || f == c.end || _noFuncion.contains(c[0]!.replaceAll('(', ''))) continue;
      if (RegExp(r'\b(?:def|function)\s*$').hasMatch(m.substring(0, c.start))) continue;
      if (RegExp(r'^\s*\{').hasMatch(m.substring(f + 1))) continue; // un método
      yield con(c.start, c.end - 1, '');
    }
    for (final s in _si.allMatches(m)) {
      final f = _cierre(m, s.end - 1);
      if (f != null) yield con(s.end - 1, f + 1, '(false)');
    }
    if (sangria) {
      if (_siPy.firstMatch(l) case final s?) {
        yield '${s[1]}${s[2] ?? ''}if False:${s[4] ?? ''}';
      }
    }
    // Solo por un lado: strip → lstrip, trim → trimEnd, /^-|-$/ → /^-/
    for (final t in RegExp(r'\.(strip|trim)(?=\W|$)').allMatches(m)) {
      for (final x in t[1] == 'strip'
          ? const ['lstrip', 'rstrip']
          : const ['trimStart', 'trimEnd']) {
        yield con(t.start + 1, t.end, x);
      }
    }
    for (final a in RegExp(r'\(?(\^[^\s|/()]+)\|([^\s|/()]+\$)\)?').allMatches(l)) {
      yield con(a.start, a.end, a[1]!);
      yield con(a.start, a.end, a[2]!);
    }
    // «Uno o más» por «uno»: \s+ → \s
    for (final q in RegExp(r'(?<=\\[swd]|\])[+*](?=[^\s\d(])').allMatches(l)) {
      yield con(q.start, q.end, '');
    }
    for (final t in RegExp(r'''(['"`])\1?''').allMatches(l)) {
      final f = l.indexOf(t[1]!, t.start + 1);
      if (f > t.start + 1 && f - t.start < 12 && m[t.start + 1] == '\u0000') {
        yield con(t.start + 1, f, '');
      }
    }
  }

  /// Los textos y los comentarios, tapados: ahí no se cambia nada.
  static String _tapado(String l) {
    final b = StringBuffer();
    String? comilla;
    for (var i = 0; i < l.length; i++) {
      final c = l[i];
      if (comilla != null) {
        if (c == comilla) {
          comilla = null;
          b.write(c);
        } else {
          b.write('\u0000');
          if (c == r'\' && i + 1 < l.length) {
            b.write('\u0000');
            i++;
          }
        }
      } else if (c == '"' || c == "'" || c == '`') {
        comilla = c;
        b.write(c);
      } else if (l.startsWith('//', i) || c == '#' && (i == 0 || l[i - 1] == ' ')) {
        b.write('\u0000' * (l.length - i));
        break;
      } else {
        b.write(c);
      }
    }
    return b.toString();
  }

  /// Dónde se cierra el paréntesis abierto en [i].
  static int? _cierre(String m, int i) {
    var nivel = 0;
    for (var j = i; j < m.length; j++) {
      if (m[j] == '(') nivel++;
      if (m[j] == ')' && --nivel == 0) return j;
    }
    return null;
  }
}
