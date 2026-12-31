// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/hueco_go.dart
//
// Go no tiene afirmaciones: una prueba es un «if» que acaba en t.Fatal. Aquí se
// encuentra qué valor espera, para poder cambiarlo o preguntar cuál da el programa.

class HuecoGo {
  /// El caso, con lo esperado siempre escrito: `if !F(1)` pasa a `if F(1) != true`.
  final String texto;

  /// El valor esperado, la condición y su «{», como posiciones de [texto].
  final int a, b, condicion, llave;
  final int cuerpo;

  /// Lo que se compara con el valor y el nombre de la variable de la prueba.
  final String dado, prueba;
  const HuecoGo._(this.texto, this.a, this.b, this.condicion, this.llave, this.cuerpo,
      this.dado, this.prueba);

  static final _func = RegExp(r'^func Test\w*\(\s*(\w+) \*testing\.T\s*\)\s*\{', multiLine: true);
  static final _simple = RegExp(r'^(?:_{4}|true|false|[-+]?\.?\d[\w.]*|\[\][\w.*]+\(nil\))$');
  static final _compuesto = RegExp(r'^&?(?:\[\d*\]|map\[|[A-Za-z_])[\w.*\[\]]*\{');

  /// ¿Es [e] un valor escrito, entero? `(Par{1, 2}).Suma()` no lo es.
  static bool _literal(String e) {
    if (e.isEmpty) return false;
    if (_simple.hasMatch(e)) return true;
    if ('"\'`'.contains(e[0])) return _finTexto(e, 0) == e.length;
    if (e[0] == '(') {
      return _hasta(e, 1, ')') == e.length - 1 && _literal(e.substring(1, e.length - 1).trim());
    }
    final m = _compuesto.firstMatch(e);
    return m != null && _hasta(e, m.end, '}') == e.length - 1;
  }

  static final _igual = RegExp(r'^!\s*(?:\w+\.)?\w*Equal\(');

  /// `null` si no hay exactamente una comparación con un valor escrito.
  static HuecoGo? de(String archivo) {
    final f = _func.firstMatch(archivo);
    if (f == null) return null;
    final sies = [
      for (final m in RegExp(r'(?<![\w.])if\s').allMatches(archivo, f.end))
        if (!_enTexto(archivo, f.end, m.start)) m.end
    ];
    HuecoGo? unico;
    for (final ini in sies) {
      final llave = _hasta(archivo, ini, '{');
      if (llave < 0) return null;
      // «if got := F(1); got != 2»: la condición es lo último.
      var c = ini;
      for (int i; (i = _hasta(archivo.substring(0, llave), c, ';')) >= 0;) {
        c = i + 1;
      }
      while (c < llave && archivo[c].trim().isEmpty) {
        c++;
      }
      final cond = archivo.substring(c, llave).trimRight();
      // Que haya o no haya error no es un valor.
      if (RegExp(r'\bnil\b').hasMatch(cond)) continue;
      if (unico != null) return null;
      unico = _lee(archivo, f, c, cond, llave);
      if (unico == null) return null;
    }
    return unico;
  }

  static HuecoGo? _lee(String s, Match f, int c, String cond, int llave) {
    if (['&&', '||', '==', '<', '>'].any((o) => _hasta(cond, 0, o) >= 0)) return null;
    final String x, y;
    final int ix, iy;
    if (_igual.firstMatch(cond) case final m?) {
      final coma = _hasta(cond, m.end, ','), fin = _hasta(cond, m.end, ')');
      if (coma < 0 || fin != cond.length - 1) return null;
      (x, ix) = _limpio(cond, m.end, coma);
      (y, iy) = _limpio(cond, coma + 1, fin);
    } else {
      final i = _hasta(cond, 0, '!=');
      if (i < 0) {
        // «if !Vale(3)» espera que sea cierto.
        final no = cond.startsWith('!');
        final expr = no ? cond.substring(1).trim() : cond;
        if (!RegExp(r'^[\w(][\s\S]*\)$|^\w+$').hasMatch(expr)) return null;
        final nueva = '$expr != ${!no ? 'false' : 'true'}';
        final t = s.replaceRange(c, c + cond.length, nueva);
        final b = c + nueva.length;
        return HuecoGo._(t, c + expr.length + 4, b, c, llave + nueva.length - cond.length,
            f.end, expr, f[1]!);
      }
      (x, ix) = _limpio(cond, 0, i);
      (y, iy) = _limpio(cond, i + 2, cond.length);
    }
    // El lado que está escrito, o la variable a la que se le dio un valor escrito.
    (int, int)? escrito(String e, int en) {
      if (_literal(e)) return (c + en, c + en + e.length);
      if (!RegExp(r'^\w+$').hasMatch(e)) return null;
      final d = RegExp('(?<![\\w.])$e(?:\\s*:=|[^\\n=(),]*=(?!=))[ \\t]*')
          .allMatches(s.substring(0, c), f.end)
          .toList();
      if (d.length != 1) return null;
      var fin = _hasta(s, d.single.end, '\n');
      final punto = _hasta(s, d.single.end, ';');
      if (punto >= 0 && punto < fin) fin = punto;
      final v = s.substring(d.single.end, fin).trimRight();
      return _literal(v) && !v.contains('//')
          ? (d.single.end, d.single.end + v.length)
          : null;
    }

    final p = escrito(x, ix), q = escrito(y, iy);
    if ((p == null) == (q == null)) return null;
    final (a, b) = p ?? q!;
    return HuecoGo._(s, a, b, c, llave, f.end, p == null ? x : y, f[1]!);
  }

  static (String, int) _limpio(String s, int a, int b) {
    final t = s.substring(a, b);
    return (t.trim(), a + t.length - t.trimLeft().length);
  }

  /// Primera aparición de [que] fuera de textos y paréntesis, o -1.
  static int _hasta(String s, int i, String que) {
    var nivel = 0;
    while (i < s.length) {
      if (nivel == 0 && s.startsWith(que, i)) return i;
      final c = s[i];
      if (c == '"' || c == "'" || c == '`') {
        i = _finTexto(s, i);
        continue;
      }
      if ('([{'.contains(c)) nivel++;
      if (')]}'.contains(c) && --nivel < 0) return -1;
      i++;
    }
    return -1;
  }

  static int _finTexto(String s, int i) {
    final q = s[i];
    for (i++; i < s.length && s[i] != q; i++) {
      if (s[i] == r'\' && q != '`') i++;
    }
    return i + 1;
  }

  static bool _enTexto(String s, int i, int en) {
    while (i < en) {
      if (s.startsWith('//', i)) {
        final fin = s.indexOf('\n', i);
        i = fin < 0 ? s.length : fin;
      } else if (s[i] == '"' || s[i] == "'" || s[i] == '`') {
        i = _finTexto(s, i);
      } else {
        i++;
      }
    }
    return i > en;
  }

  /// Dónde están los datos: antes y después del valor, sin salir de la condición.
  List<(int, int)> get zonas => [(cuerpo, a), if (b < llave) (b, llave)];

  /// Lo que distingue un caso de otro: ni su nombre ni sus mensajes.
  static String datos(String archivo) {
    if (de(archivo) case final g?) return g.texto.substring(g.cuerpo, g.llave);
    return archivo.substring(_func.firstMatch(archivo)?.end ?? 0);
  }

  /// El caso cambiado para que diga siempre qué da el programa.
  String get sonda {
    final cond = texto.substring(condicion, llave).trimRight();
    return '${texto.substring(0, condicion)}true || ($cond) {\n'
        '\t\t$prueba.Fatalf("expected \u00a7, got %#v", $dado)${texto.substring(llave + 1)}';
  }

  /// `[]main.Par{main.Par{A:1, B:2}}` es `[]Par{{1, 2}}`.
  static String llano(String v) => v
      .splitMapJoin(RegExp(r'"(?:[^"\\]|\\.)*"|`[^`]*`'),
          onNonMatch: (t) => t
              .replaceAll(RegExp(r'\s+'), '')
              .replaceAll(RegExp(r'(?<![\w.])[a-z]\w*\.(?=[A-Za-z_])'), '')
              .replaceAll(RegExp(r'(?<=[{,])(?!true|false)[A-Za-z_]\w*:'), '')
              .replaceAll(RegExp(r'(?<![\]\w])&?[A-Za-z_]\w*(?=\{)'), '')
              .replaceAll('(nil)', '{}')
              .replaceAll(RegExp(r',(?=\})'), '')
              .replaceAll(RegExp(r'(?<=\d)\.0+(?!\d)'), ''))
      .trim();
}
