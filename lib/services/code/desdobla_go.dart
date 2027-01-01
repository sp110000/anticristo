// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/desdobla_go.dart
//
// En Go lo normal es una prueba con una tabla, o con varios «if» seguidos. El contraste
// trabaja con un valor esperado por caso, así que aquí se convierte en casos sueltos:
// una fila, o una comparación, con solo lo que necesita. Lo que no se entiende entero no
// se toca: un caso mal partido diría algo que la prueba no dice.
import 'hueco_go.dart';

abstract final class DesdoblaGo {
  static const _tope = 24;
  static final _func = RegExp(r'^func (Test\w*)\(\s*(\w+) \*testing\.T\s*\)\s*\{', multiLine: true);
  static final _nombre = RegExp(r'(?<![\w.])[A-Za-z_]\w*');

  /// Los casos sueltos de [archivo], que tiene una sola prueba; `[archivo]` si no se sabe.
  static List<String> casos(String archivo) {
    final s = _sinComentarios(archivo);
    final f = _func.firstMatch(s);
    if (f == null) return [archivo];
    final fin = HuecoGo.hasta(s, f.end, '}');
    if (fin < 0) return [archivo];
    final cuerpo = s.substring(f.end, fin);
    final tablas = _tablas(cuerpo, f[2]!, s);
    final out = <String>[];
    var todo = tablas.entero;
    for (final c in tablas.cuerpos) {
      final r = _comparaciones(c);
      todo = todo && r.entero;
      out.addAll(r.cuerpos);
    }
    if (out.length < 2 && tablas.cuerpos.length < 2 && tablas.cuerpos.firstOrNull == cuerpo) return [archivo];
    String con(int i, String c) => '${s.substring(0, f.start)}func ${f[1]}_$i(${f[2]} *testing.T) {\n'
        '${c.replaceFirst(RegExp(r'^\n+'), '').trimRight()}\n}${s.substring(fin + 1)}';
    final sueltos = [for (final (i, c) in out.indexed) con(i + 1, c)].where((c) => HuecoGo.de(c) != null).take(_tope).toList();
    if (sueltos.isEmpty) return [archivo];
    // Lo que no ha quedado en ningún caso suelto sigue estando en la prueba entera.
    return [...sueltos, if (!todo || sueltos.length < out.length) archivo];
  }

  static String _sinComentarios(String s) {
    final b = StringBuffer();
    for (var i = 0; i < s.length;) {
      if ('"\'`'.contains(s[i])) {
        final fin = HuecoGo.finTexto(s, i).clamp(0, s.length);
        b.write(s.substring(i, fin));
        i = fin;
      } else if (s.startsWith('//', i)) {
        final fin = s.indexOf('\n', i);
        i = fin < 0 ? s.length : fin;
      } else if (s.startsWith('/*', i)) {
        final fin = s.indexOf('*/', i);
        i = fin < 0 ? s.length : fin + 2;
      } else {
        b.write(s[i++]);
      }
    }
    return '$b';
  }

  /// Las sentencias de [cuerpo], una a una; `null` si no cierran bien.
  static List<String>? _sentencias(String cuerpo) {
    final out = <String>[];
    for (var i = 0; i < cuerpo.length;) {
      // Un `;` dentro de la cabecera de un if, for o switch no separa sentencias.
      final resto = cuerpo.substring(i);
      var desde = i;
      if (RegExp(r'^\s*(?:if|for|switch)\b').hasMatch(resto)) {
        final llave = _llave(cuerpo, i);
        if (llave < 0) return null;
        desde = llave;
      }
      var fin = HuecoGo.hasta(cuerpo, desde, '\n');
      final punto = HuecoGo.hasta(cuerpo, desde, ';');
      if (punto >= 0 && (fin < 0 || punto < fin)) fin = punto;
      if (fin < 0) {
        fin = cuerpo.length;
        // Sin salto al final es lo último; con una llave de más, está roto.
        if (HuecoGo.hasta('$cuerpo\n', desde, '\n') != fin) return null;
      }
      final t = cuerpo.substring(i, fin);
      if (t.trim().isNotEmpty) out.add(t);
      i = fin + 1;
    }
    return out;
  }

  /// La llave que abre el cuerpo de un if o un for: la última suelta de su cabecera.
  /// `for _, c := range []T{{1, 2}} {` tiene otra antes.
  static int _llave(String s, int i) {
    var llave = HuecoGo.hasta(s, i, '{');
    while (llave >= 0) {
      final cierra = HuecoGo.hasta(s, llave + 1, '}');
      if (cierra < 0) return -1;
      final sigue = RegExp(r'^[ \t]*(?=\{|!=|==|\)|,|\.|;)').matchAsPrefix(s.substring(cierra + 1));
      if (sigue == null) return llave;
      llave = HuecoGo.hasta(s, cierra + 1, '{');
    }
    return -1;
  }

  // ─── Tablas ───────────────────────────────────────────────────────────

  static ({List<String> cuerpos, bool entero}) _tablas(String cuerpo, String t, String archivo) {
    final sueltas = _sentencias(cuerpo);
    final nada = (cuerpos: [cuerpo], entero: true);
    if (sueltas == null) return nada;
    final bucles = [for (final (i, x) in sueltas.indexed) if (RegExp(r'^\s*for\b').hasMatch(x)) i];
    if (bucles.length != 1) return nada;
    final n = bucles.single, bucle = sueltas[n];
    final llave = _llave(bucle, 0);
    final cabeza = RegExp(r'^\s*for\s+(\w+)(?:\s*,\s*(\w+))?\s*:=\s*range\s+([\s\S]+)$').firstMatch(bucle.substring(0, llave));
    if (cabeza == null || bucle.substring(llave).trimRight().length != HuecoGo.hasta(bucle, llave + 1, '}') - llave + 1) return nada;
    final antes = sueltas.take(n).toList(), despues = sueltas.skip(n + 1).toList();
    // La tabla, escrita ahí mismo o en la variable de antes.
    var tabla = cabeza[3]!.trim();
    if (RegExp(r'^\w+$').hasMatch(tabla)) {
      final d = [for (final (i, x) in antes.indexed) if (RegExp('^\\s*(?:var\\s+)?$tabla\\s*:?=').hasMatch(x)) i];
      if (d.length != 1) return nada;
      final usos = RegExp('(?<![\\w.])$tabla\\b').allMatches(sueltas.join('\n')).length;
      if (usos != 2) return nada;
      tabla = antes.removeAt(d.single).replaceFirst(RegExp(r'^\s*(?:var\s+)?\w+\s*:?=\s*'), '').trim();
    }
    // Si el bucle usa algo de antes, una fila puede depender de las anteriores.
    final dentroUsa = _nombres(bucle.substring(llave));
    if (antes.any((x) => _asigna(x).any(dentroUsa.contains))) return nada;
    final tipo = _tipo(tabla, archivo);
    if (tipo == null) return nada;
    final filas = _partes(tabla.substring(tipo.fin, tabla.length - 1));
    if (filas == null || filas.isEmpty) return nada;

    var dentro = bucle.substring(llave + 1, bucle.trimRight().length - 1);
    final ref = cabeza[2], clave = cabeza[1]!;
    if (ref != null) dentro = dentro.replaceAll(RegExp('^\\s*$ref\\s*:=\\s*$ref\\s*\$', multiLine: true), '');
    final sub = _sinRun(dentro, t);
    if (sub == null) return nada;
    dentro = sub;
    if (RegExp(r'(?<![\w.])(?:break|for|switch|select|goto|defer)\b').hasMatch(_sinTextos(dentro))) return nada;
    dentro = dentro.replaceAll(RegExp(r'(?<=^\s*)continue\b', multiLine: true), 'return');

    final cuerpos = <String>[];
    var entero = true;
    for (final (i, f) in filas.indexed) {
      if (cuerpos.length == _tope) {
        entero = false;
        break;
      }
      final c = _fila(dentro, f, i, clave, ref, tipo);
      if (c == null) {
        entero = false;
      } else {
        cuerpos.add([...antes, c, ...despues].join('\n'));
      }
    }
    return cuerpos.isEmpty ? nada : (cuerpos: cuerpos, entero: entero);
  }

  /// El cuerpo de `t.Run(nombre, func(t *testing.T) { … })`, que es todo lo que hay.
  static String? _sinRun(String dentro, String t) {
    final limpio = dentro.trim();
    if (!limpio.startsWith('$t.Run(')) return RegExp('\\b$t\\.Run\\(').hasMatch(dentro) ? null : dentro;
    final coma = HuecoGo.hasta(limpio, t.length + 5, ',');
    if (coma < 0) return null;
    final m = RegExp('^,\\s*func\\($t \\*testing\\.T\\)\\s*\\{').firstMatch(limpio.substring(coma));
    if (m == null) return null;
    final a = coma + m.end, b = HuecoGo.hasta(limpio, a, '}');
    if (b < 0 || limpio.substring(b + 1).trim() != ')') return null;
    return limpio.substring(a, b).replaceAll(RegExp('^\\s*$t\\.Parallel\\(\\)\\s*\$', multiLine: true), '');
  }

  static String? _fila(String dentro, String fila, int i, String clave, String? ref, _Tipo tipo) {
    var valor = fila.trim();
    String? suya;
    if (tipo.mapa) {
      final dos = HuecoGo.hasta(valor, 0, ':');
      if (dos < 0) return null;
      suya = valor.substring(0, dos).trim();
      valor = valor.substring(dos + 1).trim();
    }
    final cambia = <String, String>{};
    if (clave != '_') cambia[clave] = suya ?? '$i';
    if (tipo.campos case final campos?) {
      if (ref == null) return null;
      final abre = RegExp(r'^&?\w*\{').firstMatch(valor);
      if (abre == null || HuecoGo.hasta(valor, abre.end, '}') != valor.length - 1) return null;
      final ps = _partes(valor.substring(abre.end, valor.length - 1));
      if (ps == null) return null;
      final conNombre = ps.isEmpty || ps.every((p) => RegExp(r'^\w+\s*:').hasMatch(p));
      if (!conNombre && ps.length != campos.length) return null;
      final dados = {
        for (final (j, p) in ps.indexed)
          (conNombre ? p.substring(0, p.indexOf(':')).trim() : campos[j].$1):
              conNombre ? p.substring(p.indexOf(':') + 1).trim() : p
      };
      for (final (c, t) in campos) {
        final v = dados[c] ?? _cero(t);
        if (v == null) continue; // solo importa si se usa: entonces queda la referencia
        final x = _conTipo(v, t, dentro, '$ref.$c');
        if (x == null) return null;
        cambia['$ref.$c'] = x;
      }
    } else if (ref != null && ref != '_') {
      final x = _conTipo(valor, tipo.elemento, dentro, ref);
      if (x == null) return null;
      cambia[ref] = x;
    }
    final c = _doblaSi(_pon(dentro, cambia));
    // Si queda la fila por algún lado, no se ha entendido.
    if (c == null) return null;
    final libre = _sinTextos(c);
    for (final v in [if (ref != null && ref != '_') ref, if (clave != '_') clave]) {
      if (RegExp('(?<![\\w.])$v\\b').hasMatch(libre)) return null;
    }
    return c;
  }

  /// Un número suelto es `int` o `float64`: comparado con reflect.DeepEqual, o guardado en
  /// una variable, con otro tipo dejaría de ser el mismo.
  static String? _conTipo(String v, String tipo, String dentro, String ref) {
    final numero = RegExp(r'^[-+]?[\d.][\w.]*$').hasMatch(v);
    final suyo = numero ? (v.contains('.') ? 'float64' : 'int') : null;
    final r = RegExp.escape(ref);
    final importa = RegExp('Equal\\([^\\n]*(?<![\\w.])$r\\b|:?=\\s*$r\\s*(?:\$|;)', multiLine: true).hasMatch(dentro);
    if (importa && numero && tipo != suyo) return null;
    // `-1` o `&x` pegado a otro signo se leería mal.
    return RegExp(r'^[-+&*]').hasMatch(v) && !_solo(dentro, ref) ? '($v)' : v;
  }

  /// ¿Está siempre [ref] entre comas, paréntesis o a un lado de un `!=`?
  static bool _solo(String dentro, String ref) => RegExp('(?<![\\w.])${RegExp.escape(ref)}\\b')
      .allMatches(dentro)
      .every((m) =>
          RegExp(r'(?:[(,{;]|!=|==|=)\s*$').hasMatch(dentro.substring(0, m.start)) &&
          RegExp(r'^\s*(?:[),{;}]|!=|==|\n|$)').hasMatch(dentro.substring(m.end)));

  static String? _cero(String t) => switch (t) {
        'string' => '""',
        'bool' => 'false',
        'error' || 'any' || 'interface{}' => 'nil',
        _ when RegExp(r'^(?:u?int\d*|float\d+|byte|rune)$').hasMatch(t) => '0',
        _ when t.startsWith('[]') => '$t(nil)',
        _ => null,
      };

  static String _pon(String s, Map<String, String> cambia) {
    if (cambia.isEmpty) return s;
    final claves = cambia.keys.toList()..sort((a, b) => b.length - a.length);
    final r = RegExp('(?<![\\w.])(?:${claves.map(RegExp.escape).join('|')})\\b(?!\\s*:[^=])');
    return _fueraDeTextos(s, (t) => t.replaceAllMapped(r, (m) => cambia[m[0]]!));
  }

  static String _fueraDeTextos(String s, String Function(String) haz) => s.splitMapJoin(
      RegExp(r'"(?:[^"\\\n]|\\.)*"|`[^`]*`|' r"'(?:[^'\\\n]|\\.)+'"),
      onNonMatch: haz);
  static String _sinTextos(String s) =>
      s.replaceAll(RegExp(r'"(?:[^"\\\n]|\\.)*"|`[^`]*`|' r"'(?:[^'\\\n]|\\.)+'"), '""');

  /// `if false { … }` sobra y `if true { … }` es su contenido.
  static String? _doblaSi(String s) {
    final fijo = RegExp(r'(?<![\w.])if\s+(!?)\s*(true|false)\s*\{');
    for (Match? m; (m = fijo.firstMatch(s)) != null;) {
      final fin = HuecoGo.hasta(s, m!.end, '}');
      if (fin < 0 || RegExp(r'^\s*else\b').hasMatch(s.substring(fin + 1))) return null;
      final entra = (m[2] == 'true') != (m[1] == '!');
      final dentro = s.substring(m.end, fin);
      // Una fila que espera un error y se va: lo de después no se compara.
      if (entra && RegExp(r'(?<![\w.])return\b').hasMatch(dentro)) return null;
      s = s.replaceRange(m.start, fin + 1, entra ? dentro.trim() : '');
    }
    return s;
  }

  static List<String>? _partes(String s) {
    final out = <String>[];
    for (var i = 0; i < s.length;) {
      var fin = HuecoGo.hasta(s, i, ',');
      if (fin < 0) fin = s.length;
      final p = s.substring(i, fin).trim();
      if (p.isNotEmpty) out.add(p);
      i = fin + 1;
    }
    return out.length > 200 ? null : out;
  }

  static _Tipo? _tipo(String tabla, String archivo) {
    final m = RegExp(r'^(?:\[(?:\d*|\.\.\.)\]|map\[([\w.]+)\])(\*?)').firstMatch(tabla);
    if (m == null) return null;
    final mapa = tabla.startsWith('map');
    final resto = tabla.substring(m.end);
    List<(String, String)>? campos;
    final int fin;
    String elemento;
    final st = RegExp(r'^struct\s*\{').firstMatch(resto);
    if (st != null) {
      final cierra = HuecoGo.hasta(resto, st.end, '}');
      if (cierra < 0) return null;
      campos = _campos(resto.substring(st.end, cierra));
      if (campos == null) return null;
      elemento = 'struct';
      final abre = RegExp(r'^\s*\{').firstMatch(resto.substring(cierra + 1));
      if (abre == null) return null;
      fin = m.end + cierra + 1 + abre.end;
    } else {
      final abre = HuecoGo.hasta(resto, 0, '{');
      if (abre < 0) return null;
      elemento = resto.substring(0, abre).trim();
      if (!RegExp(r'^[\w.\[\]*]+$').hasMatch(elemento)) return null;
      fin = m.end + abre + 1;
      final d = RegExp('^\\s*type\\s+${RegExp.escape(elemento)}\\s+struct\\s*\\{', multiLine: true).firstMatch(archivo);
      if (d != null) {
        final cierra = HuecoGo.hasta(archivo, d.end, '}');
        campos = cierra < 0 ? null : _campos(archivo.substring(d.end, cierra));
        if (campos == null) return null;
      } else if (!RegExp(r'^(?:string|bool|u?int\d*|float\d+|byte|rune)$').hasMatch(elemento)) {
        return null;
      }
    }
    if (HuecoGo.hasta(tabla, fin, '}') != tabla.length - 1) return null;
    return (fin: fin, mapa: mapa, campos: campos, elemento: elemento);
  }

  static List<(String, String)>? _campos(String s) {
    final out = <(String, String)>[];
    for (final l in s.split(RegExp(r'[\n;]'))) {
      if (l.trim().isEmpty) continue;
      final m = RegExp(r'^\s*(\w+(?:\s*,\s*\w+)*)\s+(\S.*?)\s*$').firstMatch(l);
      if (m == null) return null;
      for (final n in m[1]!.split(',')) {
        out.add((n.trim(), m[2]!));
      }
    }
    return out;
  }

  // ─── Varias comparaciones ─────────────────────────────────────────────

  static ({List<String> cuerpos, bool entero}) _comparaciones(String cuerpo) {
    final nada = (cuerpos: [cuerpo], entero: true);
    final ss = _sentencias(cuerpo);
    if (ss == null) return nada;
    // Cada sentencia, y las comparaciones con un valor sacadas de su `if`.
    final pasos = <_Paso>[];
    for (final s in ss) {
      if (!RegExp(r'^\s*if\b').hasMatch(s)) {
        pasos.add(_Paso(s, _asigna(s)));
        continue;
      }
      final llave = _llave(s, 0), cierra = HuecoGo.hasta(s, llave + 1, '}');
      if (s.substring(cierra + 1).trim().isNotEmpty) return nada;
      final cola = s.substring(llave);
      if (RegExp(r'(?<![\w.])if\b').hasMatch(_sinTextos(cola))) return nada;
      var cond = s.substring(0, llave).trim().substring(2).trim();
      final previas = <String>[];
      for (int i; (i = HuecoGo.hasta(cond, 0, ';')) >= 0;) {
        previas.add(cond.substring(0, i).trim());
        cond = cond.substring(i + 1).trim();
      }
      if (HuecoGo.hasta(cond, 0, '&&') >= 0) return nada;
      final trozos = <String>[];
      for (int i; (i = HuecoGo.hasta(cond, 0, '||')) >= 0;) {
        trozos.add(cond.substring(0, i).trim());
        cond = cond.substring(i + 2).trim();
      }
      trozos.add(cond);
      if (trozos.every((c) => RegExp(r'\bnil\b').hasMatch(c))) {
        pasos.add(_Paso(s, const [], error: true, propia: previas.isNotEmpty));
        continue;
      }
      for (final p in previas) {
        pasos.add(_Paso('\t$p', _asigna(p)));
      }
      for (final c in trozos) {
        final nulo = RegExp(r'\bnil\b').hasMatch(c);
        pasos.add(_Paso('\tif $c $cola', const [], error: nulo, compara: !nulo));
      }
    }
    final metas = [for (final (i, p) in pasos.indexed) if (p.compara) i];
    if (metas.length < 2) return nada;
    final usados = <int>{};
    final cuerpos = [for (final m in metas) _solo1(pasos, m, usados)];
    return (cuerpos: cuerpos, entero: usados.length == pasos.length);
  }

  /// Variables a las que da valor una sentencia.
  static List<String> _asigna(String s) {
    final m = RegExp(r'^\s*(?:var\s+)?(\w+(?:\s*,\s*\w+)*)\s*(?:[\w\[\].*]+\s*)?:?=(?!=)').firstMatch(s);
    return m == null ? const [] : [for (final x in m[1]!.split(',')) x.trim()];
  }

  static Set<String> _nombres(String s) => {for (final m in _nombre.allMatches(_sinTextos(s))) m[0]!};

  /// Variables con las que [p] llama a algo: `c.Mete(n)`, `Llena(c)`.
  static Set<String> _tocados(_Paso p) {
    final t = _sinTextos(p.compara ? p.texto.substring(0, _llave(p.texto, 0)) : p.texto);
    return {
      for (final m in RegExp(r'(?<![\w.])(\w+)\.\w+\(').allMatches(t)) m[1]!,
      for (final m in RegExp(r'\w\(([^()]*)').allMatches(t)) ..._nombres(m[1]!),
    };
  }

  /// Solo la comparación [meta] y lo que necesita de antes.
  static String _solo1(List<_Paso> pasos, int meta, Set<int> usados) {
    final vivas = _nombres(pasos[meta].texto);
    final quedan = <int>[meta];
    // Lo que se quita puede cambiar un objeto que se sigue usando (`c.Saca() != 1`): la
    // llamada se hace igual, sin mirar qué da.
    final sueltas = <int, String>{};
    for (var i = meta - 1; i >= 0; i--) {
      final p = pasos[i];
      final toca = _tocados(p).any(vivas.contains);
      if (p.compara || p.propia) {
        if (!toca) continue;
        if (p.compara) sueltas[i] = '\t_ = ${p.texto.substring(0, _llave(p.texto, 0)).trim().substring(2).trim()}';
      } else if (p.error) {
        // La comprobación del error va con la llamada que lo devuelve.
        final suyas = _nombres(p.texto);
        final j = pasos.lastIndexWhere((x) => x.da.any(suyas.contains), i);
        if (j < 0 || !pasos[j].da.any((v) => v != '_' && vivas.contains(v))) continue;
      } else if (p.da.isNotEmpty && !toca && !p.da.any(vivas.contains)) {
        continue;
      }
      quedan.add(i);
      vivas
        ..removeAll(p.da)
        ..addAll(_nombres(p.texto.replaceFirst(RegExp(r'^[^=\n]*?:?=(?!=)'), '')));
      if (p.da.isEmpty) vivas.addAll(_nombres(p.texto));
    }
    usados.addAll(quedan.where((i) => !sueltas.containsKey(i)));
    final orden = quedan.reversed.toList();
    final declaradas = <String>{};
    final out = <String>[];
    for (final (k, i) in orden.indexed) {
      final p = pasos[i];
      var t = sueltas[i] ?? p.texto;
      if (p.da.isNotEmpty && !RegExp(r'^\s*var\b').hasMatch(t)) {
        final luego = {for (final j in orden.skip(k + 1)) ..._nombres(pasos[j].texto)};
        final da = [for (final v in p.da) luego.contains(v) ? v : '_'];
        final m = RegExp(r'^(\s*)[\w\s,]+?\s*:?=(?!=)').firstMatch(t);
        if (m != null) {
          final nuevas = da.any((v) => v != '_' && !declaradas.contains(v));
          t = '${m[1]}${da.join(', ')} ${nuevas ? ':=' : '='}${t.substring(m.end)}';
        }
      }
      declaradas.addAll(p.da);
      out.add(t);
    }
    return out.join('\n');
  }
}

typedef _Tipo = ({int fin, bool mapa, List<(String, String)>? campos, String elemento});

class _Paso {
  final String texto;
  final List<String> da;

  /// Mira si hay error; [propia] si además hace ella la llamada.
  final bool error, propia, compara;
  const _Paso(this.texto, this.da, {this.error = false, this.propia = false, this.compara = false});
}
