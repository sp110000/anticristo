// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/cura.dart
//
// Arreglos mecánicos: los que siempre son iguales los escribe el código, no el
// modelo (medido: Qwen2.5-Coder 3B no acierta a proteger `"wc -l < " + ruta`).
// Aquí solo se PROPONE el archivo nuevo; darlo por bueno es cosa de repetir la
// demostración y pasar las pruebas. Ante la duda devuelve `null` y lo intenta el
// modelo.

import 'hallazgo.dart';

/// Trozo de un texto que se monta con datos: literal, o expresión del programa.
class _Trozo {
  final String texto;
  final bool dato;

  /// La expresión ya es un texto (venía de una suma).
  final bool esTexto;
  const _Trozo(this.texto) : dato = false, esTexto = true;
  const _Trozo.dato(this.texto, {this.esTexto = false}) : dato = true;
}

class Cura {
  /// El archivo de [h] ya arreglado, o `null` si no hay un arreglo mecánico.
  static String? proponer(Hallazgo h, String codigo) {
    final py = h.archivo.endsWith('.py');
    if (!py && !RegExp(r'\.[cm]?js$').hasMatch(h.archivo)) return null;
    final c = Cura._(codigo, h.linea, py);
    final r = switch (h.cwe) {
      'CWE-78' => c._shell(),
      'CWE-89' => c._sql(),
      'CWE-95' => c._eval(),
      'CWE-79' => py ? null : c._html(),
      'CWE-20' => py ? c._yaml() : null,
      _ => null,
    };
    return r == codigo ? null : r;
  }

  final String t;
  final int linea;
  final bool py;
  late final int _ini, _fin; // la línea del hallazgo
  Cura._(this.t, this.linea, this.py) {
    var i = 0;
    for (var k = 1; k < linea && i >= 0; k++) {
      final j = t.indexOf('\n', i);
      i = j < 0 ? t.length : j + 1;
    }
    _ini = i;
    final f = t.indexOf('\n', i);
    _fin = f < 0 ? t.length : f;
  }

  // ─────────────────────────────── Curas ───────────────────────────────

  static final _llamadaPy = RegExp(
      r'\b(?:run|call|Popen|check_output|check_call|getoutput|getstatusoutput|system|popen)\s*\(');
  static final _llamadaJs = RegExp(r'\b(?:exec|execSync)\s*\(');

  String? _shell() {
    // Estas comillas son de la shell de Linux y macOS: `cmd` no las respeta.
    if (RegExp(r'\bcmd(?:\.exe)?\b|\bpowershell\b|\bwin32\b', caseSensitive: false).hasMatch(t)) return null;
    // Puede haber varias en la línea: de una en una hasta que no quede ninguna.
    for (var n = 0; n < 5; n++) {
      final sitio = _argumento(py ? _llamadaPy : _llamadaJs, salto: n);
      if (sitio == null) return null;
      final trozos = _leer(sitio.$1, sitio.$2);
      if (trozos == null || trozos.every((x) => !x.dato || _protegido.hasMatch(x.texto))) continue;
      final r = _protegerOrden(sitio, trozos);
      if (r == null) return null;
      final movidas = _saltos(r.$1) - _saltos(r.$2);
      return Cura._(r.$1, linea + movidas, py)._shell() ?? r.$1;
    }
    return null;
  }

  static final _protegido = RegExp(r'^(?:shlex\.quote|entreComillas|int|Number)\(.*\)$');
  static int _saltos(String s) => '\n'.allMatches(s).length;

  /// El archivo arreglado, y el mismo sin las líneas añadidas arriba.
  (String, String)? _protegerOrden((int, int, int) sitio, List<_Trozo> trozos) {
    final out = <_Trozo>[];
    final bien = _porComillas(trozos, out, escapes: true, (partes, entrecomillado) {
      if (entrecomillado && partes.any((p) => !p.dato && RegExp(r'[$`\\]').hasMatch(p.texto))) {
        return null;
      }
      final x = _unir(partes, soloTexto: py);
      return _Trozo.dato(py ? 'shlex.quote($x)' : 'entreComillas($x)', esTexto: true);
    });
    if (!bien) return null;
    final nuevo = t.replaceRange(sitio.$1, sitio.$2, _escribir(out, t.substring(sitio.$1, sitio.$2)));
    return (
      py
          ? _importar(nuevo, 'shlex')
          : _ayuda(nuevo, 'entreComillas',
              r"""const entreComillas = (s) => "'" + String(s).replace(/'/g, "'\\''") + "'";"""),
      nuevo
    );
  }

  String? _html() {
    final m = RegExp(r'\.(?:inner|outer)HTML\s*\+?=\s*').firstMatch(t.substring(_ini, _fin));
    if (m == null) return null;
    final desde = _ini + m.end, hasta = _finExpresion(desde);
    final trozos = _leer(desde, hasta);
    if (trozos == null || !trozos.any((x) => x.dato)) return null;
    // Dentro de <script>, de un estilo o de un atributo sin comillas no basta.
    final fijo = trozos.map((x) => x.dato ? '\u0000' : x.texto).join();
    if (RegExp('<(?:script|style)|=\\s*\u0000|(?:href|src|on\\w+)\\s*=\\s*["\'][^"\']*\u0000',
        caseSensitive: false).hasMatch(fijo)) {
      return null;
    }
    final nuevo = t.replaceRange(desde, hasta, _escribir([
      for (final x in trozos) x.dato ? _Trozo.dato('escaparHtml(${x.texto})', esTexto: true) : x
    ], t.substring(desde, hasta)));
    return _ayuda(nuevo, 'escaparHtml',
        r"""const escaparHtml = (s) => String(s).replace(/[&<>"']/g, (c) => '&#' + c.charCodeAt(0) + ';');""");
  }

  String? _sql() {
    // Estas reciben los datos de otra forma.
    if (!py && RegExp(r'sequelize|prisma', caseSensitive: false).hasMatch(t)) return null;
    // La consulta va en la propia llamada o en una variable que se pasa después.
    final re = RegExp(r'\.(?:execute|query|all|get|run|each|raw)\s*\(');
    final dentro = _argumento(re, porVariable: true);
    if (dentro == null) return null;
    final (desde, hasta, finPrimero) = dentro;
    final trozos = _leer(desde, hasta);
    if (trozos == null || !trozos.any((x) => x.dato)) return null;

    final porciento = py && RegExp(r'\b(?:psycopg2?|pymysql|MySQLdb|mysql|django)\b').hasMatch(t);
    final dolar = !py && RegExp('''['"](?:pg|pg-promise|postgres)['"]''').hasMatch(t);
    final params = <String>[];
    final out = <_Trozo>[];
    final bien = _porComillas(trozos, out, escapes: false, (partes, entrecomillado) {
      final previo = out.map((x) => x.texto).join();
      // Un nombre de tabla o de columna no puede ir como parámetro.
      if (!entrecomillado &&
          !RegExp(r'(?:[=<>(,]|\b(?:limit|offset|like|in|values|and|or|between|then|else|when))\s*$',
              caseSensitive: false).hasMatch(previo)) {
        return null;
      }
      if (!entrecomillado && RegExp(r'\b(?:order|group)\s+by\b[^()]*$', caseSensitive: false).hasMatch(previo)) {
        return null;
      }
      params.add(entrecomillado ? _unir(partes, soloTexto: py) : partes.single.texto);
      return _Trozo(porciento ? '%s' : dolar ? '\$${params.length}' : '?');
    });
    if (!bien || params.isEmpty) return null;
    if (porciento && trozos.any((x) => !x.dato && x.texto.contains('%'))) return null;

    // Tras la consulta: nada, o solo la función que recibe el resultado.
    var i = finPrimero;
    while (i < t.length && ' \n\t\r'.contains(t[i])) {
      i++;
    }
    final resto = t.substring(i);
    if (!(resto.startsWith(')') ||
        RegExp(py ? r'^,\s*\)' : r'^,\s*(?:\)|(?:async\s*)?(?:\(|function\b|[\w$]+\s*=>))').hasMatch(resto))) {
      return null;
    }
    final lista = py
        ? ', (${params.join(', ')}${params.length == 1 ? ',' : ''})'
        : ', [${params.join(', ')}]';
    // De atrás adelante para no mover las posiciones.
    final conParams = t.replaceRange(finPrimero, finPrimero, lista);
    return conParams.replaceRange(desde, hasta, _escribir(out, t.substring(desde, hasta)));
  }

  String? _eval() {
    final l = t.substring(_ini, _fin);
    if (py) {
      final m = RegExp(r'(?<![\w.])eval\s*\(').allMatches(l).toList();
      if (m.length != 1) return null;
      return _importar(
          t.replaceRange(_ini + m.single.start, _ini + m.single.end, 'ast.literal_eval('), 'ast');
    }
    final m = RegExp(r'(?<![\w.])eval\s*\(').allMatches(l).toList();
    if (m.length != 1) return null;
    return t.replaceRange(_ini + m.single.start, _ini + m.single.end, 'JSON.parse(');
  }

  String? _yaml() {
    final m = RegExp(r'\byaml\.load\s*\(').firstMatch(t.substring(_ini, _fin));
    if (m == null) return null;
    final abre = _ini + m.end, a = _finArgumento(abre), cierra = _cierre(abre);
    if (a == null || cierra == null) return null;
    return t.replaceRange(_ini + m.start, cierra + 1,
        'yaml.safe_load(${t.substring(abre, a).trim()})');
  }

  // ───────────────────────────── Localizar ─────────────────────────────

  /// Tramo de la expresión que se le pasa a la llamada, y dónde acaba su primer
  /// argumento. Si es una variable, el tramo es lo que se le asignó.
  (int, int, int)? _argumento(RegExp llamada, {bool porVariable = false, int salto = 0}) {
    // La llamada que contiene la línea: puede empezar antes.
    final cerca = t.lastIndexOf('\n', _ini - 2 < 0 ? 0 : _ini - 2);
    var desdeBusca = cerca < 0 ? 0 : cerca;
    for (var k = 0; k < 4 && desdeBusca > 0; k++) {
      desdeBusca = t.lastIndexOf('\n', desdeBusca - 1);
      if (desdeBusca < 0) desdeBusca = 0;
    }
    for (final m in llamada.allMatches(t.substring(desdeBusca, _fin)).toList().reversed) {
      final abre = desdeBusca + m.end;
      final cierra = _cierre(abre);
      if (cierra == null || cierra < _ini || salto-- > 0) continue;
      return _resolver(abre);
    }
    if (!porVariable) return null;
    // `sql = "…" + x` y, más abajo, `con.execute(sql)`.
    final a = RegExp(r'^\s*(?:const |let |var )?([\w$]+)\s*=(?!=)\s*').firstMatch(t.substring(_ini, _fin));
    if (a == null) return null;
    final usos = [
      for (final m in llamada.allMatches(t, _fin))
        if (RegExp('^\\s*${RegExp.escape(a[1]!)}\\s*[,)]').hasMatch(t.substring(m.end))) m
    ];
    if (usos.isEmpty) return null;
    final abre = usos.first.end;
    if ('\n'.allMatches(t.substring(_fin, abre)).length > 40) return null;
    return _resolver(abre);
  }

  (int, int, int)? _resolver(int abre) {
    final fin = _finArgumento(abre);
    if (fin == null) return null;
    final arg = t.substring(abre, fin).trim();
    if (!RegExp(r'^[A-Za-z_$][\w$]*$').hasMatch(arg)) {
      final a = abre + t.substring(abre, fin).indexOf(arg);
      return (a, a + arg.length, a + arg.length);
    }
    // Una variable: lo último que se le asignó, si se le asigna una sola vez.
    final inicio = _inicioFuncion(abre);
    final previas = RegExp('^[ \\t]*(?:const |let |var )?${RegExp.escape(arg)}\\s*(\\+?=)(?!=)\\s*', multiLine: true)
        .allMatches(t.substring(inicio, abre)).toList();
    if (previas.length != 1 || previas.single[1] != '=') return null;
    final d = inicio + previas.single.end;
    return (d, _finExpresion(d), abre + t.substring(abre, fin).trimRight().length);
  }

  int _inicioFuncion(int i) {
    final re = py
        ? RegExp(r'^[ \t]*(?:async )?def ', multiLine: true)
        : RegExp(r'^.*(?:\bfunction\b|=>\s*\{|^\s*(?:async\s+)?[\w$]+\s*\([^)]*\)\s*\{)', multiLine: true);
    return re.allMatches(t.substring(0, i)).lastOrNull?.start ?? 0;
  }

  /// Salta el texto o comentario que empieza en [i]; [i] si no empieza ninguno.
  int _saltar(int i) {
    final c = t[i];
    if (py && c == '#' || !py && t.startsWith('//', i)) {
      final f = t.indexOf('\n', i);
      return f < 0 ? t.length : f;
    }
    if (c != '"' && c != "'" && (py || c != '`')) return i;
    final triple = py && t.startsWith(c * 3, i);
    final q = triple ? c * 3 : c;
    for (var k = i + q.length; k < t.length; k++) {
      if (t[k] == r'\') {
        k++;
      } else if (t.startsWith(q, k)) {
        return k + q.length;
      }
    }
    return t.length;
  }

  /// Primera posición fuera de textos y paréntesis donde [parar] es cierto.
  int? _recorrer(int i, bool Function(int i, int hondo) parar) {
    var hondo = 0;
    while (i < t.length) {
      final s = _saltar(i);
      if (s != i) {
        i = s;
        continue;
      }
      if (parar(i, hondo)) return i;
      if ('([{'.contains(t[i])) hondo++;
      if (')]}'.contains(t[i]) && --hondo < 0) return null;
      i++;
    }
    return null;
  }

  int? _cierre(int abre) => _recorrer(abre, (i, h) => h == 0 && t[i] == ')');
  int? _finArgumento(int abre) => _recorrer(abre, (i, h) => h == 0 && (t[i] == ',' || t[i] == ')'));

  /// Fin de una expresión suelta: el final de su sentencia.
  int _finExpresion(int desde) {
    final f = _recorrer(desde, (i, h) {
          if (h != 0) return false;
          if (t[i] == ';' || !py && t[i] == '}') return true;
          if (t[i] != '\n') return false;
          // Una línea que acaba en operador, o la siguiente que empieza por él, sigue.
          return !RegExp(r'[+%,(\\]\s*$').hasMatch(t.substring(desde, i)) &&
              !RegExp(r'^\s*[+.]').hasMatch(t.substring(i + 1));
        }) ??
        t.length;
    return desde + t.substring(desde, f).trimRight().length;
  }

  // ───────────────────────────── Leer y escribir ───────────────────────

  static final _literalPy = RegExp(r'''^([rbuf]{0,2})("""|\'\'\'|"|')''', caseSensitive: false);

  /// Separa `"a" + x`, f-strings, plantillas, `%` y `.format()`. `null` si hay
  /// algo que no entiende.
  List<_Trozo>? _leer(int desde, int hasta) {
    var i = desde, fin = hasta;
    void espacios() {
      while (i < fin && (' \t\n\r'.contains(t[i]) || t[i] == r'\' && t[i + 1] == '\n')) {
        i++;
      }
    }

    // Un paréntesis que lo envuelve todo no aporta nada.
    while (t[i] == '(' && _cierre(i + 1) == fin - 1) {
      i++;
      fin--;
      espacios();
    }
    final out = <_Trozo>[];
    var haySuma = false;
    while (true) {
      espacios();
      if (i >= fin) return null;
      final lit = _literal(i, fin);
      if (lit != null) {
        if (lit.trozos == null) return null;
        var trozos = lit.trozos!;
        i = lit.fin;
        espacios();
        // Textos seguidos sin operador (Python los junta).
        while (py && i < fin && _literal(i, fin) != null) {
          final otro = _literal(i, fin)!;
          if (otro.trozos == null) return null;
          trozos = [...trozos, ...otro.trozos!];
          i = otro.fin;
          espacios();
        }
        if (py && i < fin && t[i] == '%') {
          i++;
          espacios();
          final r = _porciento(trozos, t.substring(i, fin).trim());
          if (r == null) return null;
          out.addAll(r);
          return out;
        }
        if (py && t.startsWith('.format(', i)) {
          final cierra = _cierre(i + 8);
          if (cierra == null) return null;
          final r = _format(trozos, _argumentos(i + 8, cierra));
          if (r == null) return null;
          out.addAll(r);
          i = cierra + 1;
          espacios();
        } else {
          out.addAll(trozos);
        }
      } else {
        final f = _recorrer(i, (k, h) => k >= fin || h == 0 && t[k] == '+') ?? fin;
        final e = t.substring(i, f > fin ? fin : f).trim();
        if (e.isEmpty || RegExp(r'\s(?:if|or|and|%)\s|\?|\|\||&&').hasMatch(e)) return null;
        out.add(_Trozo.dato(e, esTexto: true));
        i = f > fin ? fin : f;
      }
      if (i >= fin) break;
      if (t[i] != '+') return null;
      haySuma = true;
      i++;
    }
    return haySuma || out.length > 1 || out.any((x) => !x.dato) ? out : null;
  }

  /// Texto literal en [i]; `trozos` es nulo si no se entiende su contenido.
  ({List<_Trozo>? trozos, int fin})? _literal(int i, int fin) {
    if (py) {
      final m = _literalPy.firstMatch(t.substring(i, i + 6 > t.length ? t.length : i + 6));
      if (m == null) return null;
      final pre = m[1]!.toLowerCase(), q = m[2]!;
      final cierra = _saltar(i + pre.length);
      if (cierra > fin || pre.contains('b')) return (trozos: null, fin: cierra);
      final dentro = t.substring(i + m.end, cierra - q.length);
      if (!pre.contains('f')) {
        final d = pre.contains('r') ? dentro : _decodificar(dentro);
        return (trozos: d == null ? null : [_Trozo(d)], fin: cierra);
      }
      return (trozos: _huecos(dentro, '{', crudo: pre.contains('r')), fin: cierra);
    }
    final c = t[i];
    if (c != '"' && c != "'" && c != '`') return null;
    final cierra = _saltar(i);
    if (cierra > fin) return (trozos: null, fin: cierra);
    final dentro = t.substring(i + 1, cierra - 1);
    if (c == '`') return (trozos: _huecos(dentro, r'${'), fin: cierra);
    final d = _decodificar(dentro);
    return (trozos: d == null ? null : [_Trozo(d)], fin: cierra);
  }

  /// `{x}` de una f-string o `${x}` de una plantilla.
  List<_Trozo>? _huecos(String s, String abre, {bool crudo = false}) {
    final out = <_Trozo>[];
    final b = StringBuffer();
    bool volcar() {
      final d = crudo ? '$b' : _decodificar('$b');
      if (d == null) return false;
      if (d.isNotEmpty) out.add(_Trozo(d));
      b.clear();
      return true;
    }

    for (var i = 0; i < s.length; i++) {
      if (py && (s.startsWith('{{', i) || s.startsWith('}}', i))) {
        b.write(s[i++]);
      } else if (s[i] == r'\' && i + 1 < s.length && !crudo) {
        b.write(s.substring(i, i + 2));
        i++;
      } else if (s.startsWith(abre, i)) {
        var hondo = 1, k = i + abre.length;
        for (; k < s.length && hondo > 0; k++) {
          if (s[k] == '{') hondo++;
          if (s[k] == '}') hondo--;
        }
        var e = s.substring(i + abre.length, k - 1).trim();
        if (hondo > 0 || !volcar()) return null;
        if (py) {
          // Un formato numérico no deja pasar texto; otro no se sabe repetir.
          final f = RegExp(r'^(.*?)(![rsa])?(?::([^:\]\)]*))?$').firstMatch(e)!;
          if (f[2] != null || (f[3] ?? '').isNotEmpty || e.endsWith('=')) return null;
          e = f[1]!.trim();
        }
        if (e.contains('`') || e.isEmpty) return null;
        out.add(_Trozo.dato(e));
        i = k - 1;
      } else {
        b.write(s[i]);
      }
    }
    return volcar() ? out : null;
  }

  List<String> _argumentos(int desde, int hasta) {
    final out = <String>[];
    var i = desde;
    while (i < hasta) {
      final f = _finArgumento(i) ?? hasta;
      final a = t.substring(i, f).trim();
      if (a.isNotEmpty) out.add(a);
      i = f + 1;
    }
    return out;
  }

  List<_Trozo>? _porciento(List<_Trozo> trozos, String op) {
    if (trozos.length != 1 || trozos.single.dato) return null;
    final args = <String>[];
    if (op.startsWith('(') && op.endsWith(')')) {
      final i = t.indexOf(op);
      args.addAll(_argumentos(i + 1, i + op.length - 1));
    } else if (op.startsWith('{') || op.contains('+')) {
      return null;
    } else {
      args.add(op);
    }
    final out = <_Trozo>[];
    var n = 0, fin = 0;
    final s = trozos.single.texto;
    for (final m in RegExp(r'%(.)').allMatches(s)) {
      if (m.start > fin) out.add(_Trozo(s.substring(fin, m.start)));
      fin = m.end;
      if (m[1] == '%') {
        out.add(const _Trozo('%'));
      } else if (n < args.length && m[1] == 's') {
        out.add(_Trozo.dato(args[n++]));
      } else if (n < args.length && m[1] == 'd') {
        out.add(_Trozo.dato('int(${args[n++]})'));
      } else {
        return null;
      }
    }
    if (fin < s.length) out.add(_Trozo(s.substring(fin)));
    return n == args.length ? out : null;
  }

  List<_Trozo>? _format(List<_Trozo> trozos, List<String> args) {
    if (trozos.length != 1 || trozos.single.dato) return null;
    final porNombre = <String, String>{};
    final orden = <String>[];
    for (final a in args) {
      if (a.startsWith('*')) return null;
      final m = RegExp(r'^(\w+)\s*=(?!=)\s*([\s\S]+)$').firstMatch(a);
      m == null ? orden.add(a) : porNombre[m[1]!] = m[2]!;
    }
    final out = <_Trozo>[];
    var n = 0, fin = 0;
    final s = trozos.single.texto;
    for (final m in RegExp(r'\{\{|\}\}|\{([^{}]*)\}').allMatches(s)) {
      if (m.start > fin) out.add(_Trozo(s.substring(fin, m.start)));
      fin = m.end;
      if (m[1] == null) {
        out.add(_Trozo(m[0]![0]));
        continue;
      }
      final i = m[1]!.isEmpty ? n++ : int.tryParse(m[1]!);
      final e = i == null ? porNombre[m[1]!] : orden.elementAtOrNull(i);
      if (e == null) return null;
      out.add(_Trozo.dato(e));
    }
    if (fin < s.length) out.add(_Trozo(s.substring(fin)));
    return out;
  }

  static String? _decodificar(String s) {
    if (!s.contains(r'\')) return s;
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (s[i] != r'\') {
        b.write(s[i]);
        continue;
      }
      if (++i >= s.length) return null;
      final c = const {'n': '\n', 't': '\t', r'\': r'\', "'": "'", '"': '"', '`': '`', r'$': r'$', '\n': ''}[s[i]];
      if (c == null) return null;
      b.write(c);
    }
    return '$b';
  }

  /// Recorre el texto siguiendo sus comillas. Cada dato, o cada tramo
  /// entrecomillado que lleve alguno, pasa por [cambiar]; las comillas de ese
  /// tramo se quitan. `false` si [cambiar] no sabe o quedan comillas abiertas.
  bool _porComillas(List<_Trozo> trozos, List<_Trozo> out,
      _Trozo? Function(List<_Trozo> partes, bool entrecomillado) cambiar, {required bool escapes}) {
    var q = '';
    var dentro = <_Trozo>[];
    final b = StringBuffer();
    void volcar(List<_Trozo> a) {
      if (b.isNotEmpty) a.add(_Trozo('$b'));
      b.clear();
    }

    for (final x in trozos) {
      if (x.dato) {
        volcar(q.isEmpty ? out : dentro);
        if (q.isEmpty) {
          final n = cambiar([x], false);
          if (n == null) return false;
          out.add(n);
        } else {
          dentro.add(x);
        }
        continue;
      }
      for (var i = 0; i < x.texto.length; i++) {
        final c = x.texto[i];
        if (escapes && c == r'\' && q != "'" && i + 1 < x.texto.length) {
          b.write(x.texto.substring(i, i + 2));
          i++;
        } else if (q.isEmpty && (c == "'" || c == '"')) {
          volcar(out);
          q = c;
        } else if (q.isNotEmpty && c == q) {
          if (!escapes && i + 1 < x.texto.length && x.texto[i + 1] == q) {
            b.write(c); // '' dentro de un texto de SQL
            i++;
            continue;
          }
          volcar(dentro);
          if (dentro.any((p) => p.dato)) {
            final n = cambiar(dentro, true);
            if (n == null) return false;
            out.add(n);
          } else {
            final literal = dentro.map((p) => p.texto).join();
            out.add(_Trozo('$q${escapes ? literal : literal.replaceAll(q, q * 2)}$q'));
          }
          dentro = [];
          q = '';
        } else {
          b.write(c);
        }
      }
      volcar(q.isEmpty ? out : dentro);
    }
    return q.isEmpty;
  }

  String _texto(String s, String q) {
    final e = s.replaceAll(r'\', r'\\').replaceAll('\n', r'\n').replaceAll('\t', r'\t').replaceAll(q, '\\$q');
    return '$q$e$q';
  }

  /// Una expresión con varios trozos, para pasarla entera a una función.
  String _unir(List<_Trozo> partes, {bool soloTexto = false}) => [
        for (final x in partes)
          !x.dato
              ? _texto(x.texto, "'")
              : soloTexto && !x.esTexto || partes.length > 1 && !py
                  ? '${py ? 'str' : 'String'}(${x.texto})'
                  : x.texto
      ].join(' + ');

  /// Vuelve a escribir la expresión con el estilo de [antes].
  String _escribir(List<_Trozo> trozos, String antes) {
    final juntos = <_Trozo>[];
    for (final x in trozos) {
      if (!x.dato && juntos.isNotEmpty && !juntos.last.dato) {
        juntos.last = _Trozo(juntos.last.texto + x.texto);
      } else {
        juntos.add(x);
      }
    }
    if (!py && antes.contains('`')) {
      return '`${juntos.map((x) => x.dato ? '\${${x.texto}}' : x.texto.replaceAll(r'\', r'\\').replaceAll('`', r'\`').replaceAll(r'${', r'\${')).join()}`';
    }
    final q = RegExp('["\']').firstMatch(antes)?[0] ?? "'";
    if (juntos.first.dato && !juntos.first.esTexto) juntos.insert(0, const _Trozo(''));
    return juntos.map((x) => !x.dato ? _texto(x.texto, q)
        : x.esTexto ? x.texto : py ? 'str(${x.texto})' : x.texto).join(' + ');
  }

  /// Añade `import [modulo]` junto a los que ya hay.
  static String _importar(String s, String modulo) {
    if (RegExp('^import (?:.*,\\s*)?$modulo\\b(?! as)', multiLine: true).hasMatch(s)) return s;
    final m = RegExp(r'^(?:import|from) (?!__future__)', multiLine: true).firstMatch(s);
    if (m != null) return s.replaceRange(m.start, m.start, 'import $modulo\n');
    // Sin imports: tras la cabecera, el docstring y los `from __future__`.
    final cab = RegExp(r'^(?:#[^\n]*\n)*\s*(?:"""[\s\S]*?"""[^\n]*\n|' "'''[\\s\\S]*?'''[^\\n]*\\n)?"
            r'\s*(?:from __future__[^\n]*\n)*').firstMatch(s)!;
    return s.replaceRange(cab.end, cab.end, 'import $modulo\n\n');
  }

  /// Añade una función de apoyo tras los `require`/`import` de la cabecera.
  static String _ayuda(String s, String nombre, String codigo) {
    if (RegExp('\\b(?:const|let|var|function)\\s+$nombre\\b').hasMatch(s)) return s;
    final cab = RegExp(r'''^(?:#![^\n]*\n)?(?:\s*(?://[^\n]*|/\*[\s\S]*?\*/|['"]use strict['"];?)[ \t]*\n)*'''
            r'''(?:\s*(?:import\b[^;]*?['"][^'"]+['"]|(?:const|let|var)\s+[\w$\s{},:]+=\s*require\([^)\n]*\)[\w.]*)[ \t]*;?[ \t]*\n)*''')
        .firstMatch(s)!;
    final sep = cab.end == 0 ? '' : '\n';
    return s.replaceRange(cab.end, cab.end, '$sep$codigo\n${s.substring(cab.end).startsWith('\n') ? '' : '\n'}');
  }
}
