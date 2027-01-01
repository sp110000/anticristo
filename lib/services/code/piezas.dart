// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/piezas.dart
//
// Un archivo largo, partido por su estructura: funciones, ramas, tablas. Un modelo
// pequeño no puede devolver mil líneas ni copiar de memoria un texto exacto, pero sí
// reescribir una pieza que tiene delante. Aquí se parte, se elige qué enseñar y se
// pone en su sitio lo que devuelve, por posición y no buscando el texto viejo.
//
// La sangría dice la estructura en todos los lenguajes que tratamos; solo hay que no
// confundirla con la de un texto de varias líneas.
import 'dart:math' as math;

import 'indice_proyecto.dart';

class Pieza {
  final String ruta;

  /// Líneas de [fuente], desde 0; [hasta] no entra.
  final int desde, hasta;
  final String fuente;

  /// Dónde está: la clase y la función que la contienen, si no es una entera.
  final List<String> dentro;
  const Pieza(this.ruta, this.desde, this.hasta, this.fuente, this.dentro);

  List<String> get lineas => fuente.split('\n').sublist(desde, hasta);
  String get texto => lineas.join('\n');

  @override
  bool operator ==(Object other) =>
      other is Pieza && other.ruta == ruta && other.desde == desde && other.hasta == hasta && other.fuente == fuente;
  @override
  int get hashCode => Object.hash(ruta, desde, hasta);
}

abstract final class Piezas {
  /// Una pieza mayor se parte; las vecinas menores se juntan hasta aquí.
  static const tope = 48, _junta = 24;

  static final _sigue = RegExp(r'^\s*(?:[)\]}]|(?:else|elif|except|finally|catch|rescue|ensure|case|default|when|end)\b)');
  static final _rama = RegExp(r'^\s*(?:[}]\s*)?(?:else|elif|except|finally|catch|rescue|ensure|case|default|when)\b');
  static final _prefijo = RegExp(r'^\s*(?:@|#|//|/\*|\*|--|"""\s*$)');
  static final _abre = RegExp(r'^\s*(?:(?:export|default|public|private|protected|internal|static|abstract|final|async|sealed|data|open|override|pub|suspend)\s+)*'
      r'(?:class|def|func|fn|fun|function\*?|interface|struct|enum|mixin|extension|impl|trait|object|module|type|namespace)\b');

  /// Todas las piezas, en orden. Cada línea está en una y solo una.
  static List<Pieza> de(String ruta, String fuente) {
    final l = fuente.split('\n');
    final sangrias = _sangrias(l, ruta);
    final out = <Pieza>[];
    void parte(int a, int b, List<String> dentro) {
      if (b - a <= tope) {
        if (b > a) out.add(Pieza(ruta, a, b, fuente, dentro));
        return;
      }
      for (final (x, y, nombre) in _trozos(l, sangrias, a, b)) {
        final en = nombre == null ? dentro : [...dentro, nombre];
        if (x == a && y == b) {
          // No hay por dónde partirla con sentido.
          for (var i = a; i < b; i += tope) {
            out.add(Pieza(ruta, i, math.min(b, i + tope), fuente, en));
          }
        } else if (y - x <= tope) {
          out.add(Pieza(ruta, x, y, fuente, en));
        } else {
          parte(x, y, en);
        }
      }
    }

    parte(0, l.length, const []);
    return out;
  }

  /// Sangría de cada línea; -1 en las vacías y en lo que va dentro de un texto.
  static List<int> _sangrias(List<String> l, String ruta) {
    final py = ruta.endsWith('.py');
    final almohadilla = RegExp(r'\.(?:py|rb|sh|ya?ml|toml|pl|r)$').hasMatch(ruta);
    final out = List.filled(l.length, -1);
    String? cierre;
    for (var i = 0; i < l.length; i++) {
      final s = l[i];
      if (cierre == null && s.trim().isNotEmpty) {
        var n = 0;
        for (final c in s.codeUnits) {
          if (c == 32) {
            n++;
          } else if (c == 9) {
            n += 4;
          } else {
            break;
          }
        }
        out[i] = n;
      }
      for (var c = 0; c < s.length; c++) {
        if (cierre != null) {
          if (s[c] == r'\' && cierre != '*/') {
            c++;
          } else if (s.startsWith(cierre, c)) {
            c += cierre.length - 1;
            cierre = null;
          }
          continue;
        }
        if (s.startsWith('//', c) && !py || s[c] == '#' && almohadilla) break;
        if (s.startsWith('/*', c) && !almohadilla) {
          cierre = '*/';
          c++;
        } else if (s.startsWith('"""', c) || s.startsWith("'''", c)) {
          cierre = s.substring(c, c + 3);
          c += 2;
        } else if (s[c] == '`' && !almohadilla) {
          cierre = '`';
        } else if (s[c] == '"' || s[c] == "'") {
          // Un texto normal acaba en su línea; un apóstrofo suelto no abre nada.
          final q = s[c];
          var k = c + 1;
          while (k < s.length && s[k] != q) {
            k += s[k] == r'\' ? 2 : 1;
          }
          if (k < s.length) c = k;
        }
      }
    }
    return out;
  }

  /// Parte [a, b) por las líneas menos sangradas. Una definición va con sus
  /// comentarios; el nombre es la línea que abre el trozo, si es mayor que ella.
  static List<(int, int, String?)> _trozos(List<String> l, List<int> s, int a, int b) {
    final cabeza = [for (var i = a; i < b; i++) if (s[i] >= 0) i].firstOrNull;
    if (cabeza == null) return [(a, b, null)];
    List<int> cortes(int menor, bool Function(int) vale) => [
          for (var i = a; i < b; i++)
            if (s[i] >= 0 && s[i] <= menor && vale(i)) i
        ];
    final minima = [for (var i = a; i < b; i++) if (s[i] >= 0) s[i]].reduce(math.min);
    var inicios = cortes(minima, (i) => !_sigue.hasMatch(l[i]));
    String? nombre;
    if (inicios.length < 2 || inicios.every((i) => i <= _tras(l, s, a, b))) {
      // Es una sola cosa: se abre. Primero por sus ramas, si tiene; si no, por dentro.
      final ramas = cortes(minima, (i) => i > cabeza && _rama.hasMatch(l[i]));
      final principal = _tras(l, s, a, b);
      nombre = l[principal].trim();
      if (ramas.isNotEmpty) {
        inicios = [a, ...ramas];
      } else {
        final dentro = [for (var i = principal + 1; i < b; i++) if (s[i] > minima) s[i]];
        if (dentro.isEmpty) return [(a, b, null)];
        final m = dentro.reduce(math.min);
        inicios = [a, ...[for (var i = principal + 1; i < b; i++) if (s[i] == m && !_sigue.hasMatch(l[i])) i]];
      }
    }
    // Los comentarios y decoradores de encima van con lo que anuncian.
    final puntos = <int>{a};
    for (var i in inicios) {
      while (i > a && _prefijo.hasMatch(l[i - 1]) && s[i - 1] == s[i]) {
        i--;
      }
      puntos.add(i);
    }
    final p = [...puntos.toList()..sort(), b];
    final trozos = [for (var i = 0; i + 1 < p.length; i++) (p[i], p[i + 1])];
    // Juntar las instrucciones cortas; una función no se junta con otra.
    final out = <(int, int, String?)>[];
    bool define(int x, int y) => [for (var i = x; i < y; i++) if (s[i] >= 0) l[i]]
        .where((t) => !_prefijo.hasMatch(t)).take(1).any(_abre.hasMatch);
    for (final (x, y) in trozos) {
      final u = out.lastOrNull;
      if (u != null && y - u.$1 <= _junta && !define(x, y) && !define(u.$1, u.$2)) {
        out.last = (u.$1, y, null);
      } else {
        out.add((x, y, null));
      }
    }
    return [for (final t in out) (t.$1, t.$2, nombre)];
  }

  /// Primera línea que no es un comentario ni un decorador.
  static int _tras(List<String> l, List<int> s, int a, int b) {
    for (var i = a; i < b; i++) {
      if (s[i] >= 0 && !_prefijo.hasMatch(l[i])) return i;
    }
    return a;
  }

  // ───────────────────────────── Localizar ─────────────────────────────

  static final _nombre = RegExp(r'[A-Za-z_][A-Za-z0-9_]*');
  static final _signo = RegExp(r'%[A-Za-z]|\{:?[^{}\s]{1,12}\}');

  /// Algo con nombre que no es una función, fuera de todas ellas.
  static final _constante = RegExp(r'^(?:export\s+)?(?:(?:const|let|var|final|static|val|pub|readonly)\s+)*([A-Za-z_]\w{2,})\b[^=(]*=(?!=)');

  static Map<String, int> _cuenta(String t) {
    final m = <String, int>{};
    void suma(String x) => m[x] = (m[x] ?? 0) + 1;
    for (final w in _nombre.allMatches(t)) {
      if (w[0]!.length > 2) suma('=${w[0]}');
    }
    for (final w in _signo.allMatches(t)) {
      suma('%${w[0]}');
    }
    for (final w in ProjectIndex.terms(t)) {
      suma(ProjectIndex.raiz(w));
    }
    return m;
  }

  /// Lo que define la pieza o la función en la que está.
  static bool _define(Pieza p, Set<String> nombres) => [...p.dentro, ...p.lineas]
      .where(_abre.hasMatch)
      .any((l) => _nombre.allMatches(l.split(RegExp(r'[({:]\s*$|\(self')).first).any((m) => nombres.contains(m[0])));

  /// Las piezas de [fuentes] (ruta → texto), de más a menos relacionadas con [encargo].
  /// [calor]: lo que dice la ejecución de cada línea (ver `traza.dart`). Se juntan por
  /// puestos y no por puntos, que no se pueden comparar entre sí.
  static List<Pieza> ordenar(String encargo, Map<String, String> fuentes,
      {Map<String, Map<String, double>> calor = const {}}) {
    final todas = [for (final e in fuentes.entries) ...de(e.key, e.value)];
    if (todas.length < 2) return todas;
    final n = todas.length;
    final pide = _cuenta(encargo);
    final nombra = {for (final m in _nombre.allMatches(encargo)) if (m[0]!.length > 1) m[0]!};
    final fichas = [for (final p in todas) _cuenta('${p.dentro.join('\n')}\n${p.texto}')];
    final medio = [for (final p in todas) p.hasta - p.desde].reduce((a, b) => a + b) / n;
    final letra = List.filled(n, 0.0);
    for (final t in pide.keys) {
      final df = fichas.where((f) => f.containsKey(t)).length;
      if (df == 0) continue;
      final idf = math.log(1 + (n - df + .5) / (df + .5));
      for (final (i, f) in fichas.indexed) {
        final tf = f[t];
        if (tf == null) continue;
        final largo = todas[i].hasta - todas[i].desde;
        letra[i] += idf * tf * 2.2 / (tf + 1.2 * (.25 + .75 * largo / medio));
      }
    }
    final ejecuta = [
      for (final p in todas)
        p.lineas.fold(0.0, (m, l) => math.max(m, calor[p.ruta]?[l.trim()] ?? 0))
    ];
    final define = [for (final p in todas) _define(p, nombra) ? 1.0 : 0.0];
    final nota = List.filled(n, 0.0);
    for (final voto in [letra, ejecuta, define]) {
      final orden = List.generate(n, (i) => i)..sort((a, b) => voto[b].compareTo(voto[a]));
      for (var k = 0, fin = 0; k < n && voto[orden[k]] > 0; k = fin) {
        // Los empates comparten el puesto medio: muchas líneas se ejecutan siempre juntas.
        for (fin = k; fin < n && voto[orden[fin]] == voto[orden[k]]; fin++) {}
        for (var i = k; i < fin; i++) {
          nota[orden[i]] += 1 / (8 + (k + fin - 1) / 2);
        }
      }
    }
    // Una tabla o una constante no se ejecuta al probar: vale lo que quien la usa.
    final tablas = <int, RegExp>{};
    for (final (i, p) in todas.indexed) {
      final nombres = {
        for (final l in p.lineas)
          if (_constante.firstMatch(l) case final m?) m[1]!
      };
      if (p.dentro.length < 2 && nombres.isNotEmpty) {
        tablas[i] = RegExp('\\b(?:${nombres.map(RegExp.escape).join('|')})\\b');
      }
    }
    for (var vuelta = 0; vuelta < 2; vuelta++) {
      final antes = [...nota];
      tablas.forEach((i, re) {
        final usan = [
          for (final (k, p) in todas.indexed)
            if (k != i && p.ruta == todas[i].ruta && re.hasMatch(p.texto)) antes[k]
        ]..sort((a, b) => b.compareTo(a));
        if (usan.isNotEmpty) nota[i] = math.max(nota[i], antes[i] * .5 + usan.first / math.sqrt(1 + usan.length / 2));
      });
    }
    final orden = List.generate(n, (i) => i)
      ..sort((a, b) => nota[a] != nota[b] ? nota[b].compareTo(nota[a]) : a - b);
    return [for (final i in orden) todas[i]];
  }

  // ─────────────────────────────── Poner ───────────────────────────────

  static String _sangria(String l) => l.substring(0, l.length - l.trimLeft().length);

  static final _textos = RegExp(r'"(?:\\.|[^"\\\n])*"|' "'(?:\\\\.|[^'\\\\\\n])*'" r'|//.*');

  /// Lo que queda abierto en [l]: llaves, paréntesis y corchetes, sin los de los textos.
  static int _abiertas(Iterable<String> l) {
    var n = 0;
    for (final c in l.map((x) => x.replaceAll(_textos, '')).join().codeUnits) {
      if (c == 0x7B || c == 0x28 || c == 0x5B) n++;
      if (c == 0x7D || c == 0x29 || c == 0x5D) n--;
    }
    return n;
  }

  /// Un modelo pequeño dice que cambia hasta el final y se deja sin copiar el final, o
  /// cierra de más. Si recuperar esas líneas vuelve a cuadrar las llaves, era eso.
  static List<String> _cuadra(List<String> viejas, List<String> l) {
    final debe = _abiertas(viejas);
    if (_abiertas(l) > debe) {
      final suyas = {for (final x in l) if (x.trim().length > 3) x.trim()};
      final j = viejas.lastIndexWhere((x) => suyas.contains(x.trim()));
      if (j < 0) return l;
      final todo = [...l, ...viejas.skip(j + 1)];
      return _abiertas(todo) == debe ? todo : l;
    }
    final menos = [...l];
    while (_abiertas(menos) < debe && menos.length > 1 && RegExp(r'^[\s})\];,]+$').hasMatch(menos.last)) {
      menos.removeLast();
    }
    return _abiertas(menos) == debe ? menos : l;
  }

  /// El archivo con [nuevo] en el sitio de [p]. Corrige lo que un modelo pequeño hace
  /// al copiar: perder la sangría o repetir las líneas de alrededor.
  static String poner(Pieza p, String nuevo) {
    final todo = p.fuente.split('\n');
    var l = nuevo.replaceAll('\r\n', '\n').split('\n');
    while (l.isNotEmpty && l.last.trim().isEmpty) {
      l.removeLast();
    }
    while (l.isNotEmpty && l.first.trim().isEmpty) {
      l.removeAt(0);
    }
    final viejas = p.lineas;
    final llenas = [for (final x in viejas) if (x.trim().isNotEmpty) x];
    if (l.isNotEmpty && llenas.isNotEmpty) {
      // Las líneas de alrededor que ha copiado de más.
      bool igual(List<String> a, List<String> b) =>
          a.length == b.length && [for (var i = 0; i < a.length; i++) a[i].trim() == b[i].trim()].every((x) => x);
      for (var k = math.min(l.length - 1, p.desde); k > 0; k--) {
        final antes = todo.sublist(p.desde - k, p.desde);
        if (antes.any((x) => x.trim().length > 3) && igual(l.sublist(0, k), antes)) {
          l = l.sublist(k);
          break;
        }
      }
      for (var k = math.min(l.length - 1, todo.length - p.hasta); k > 0; k--) {
        final tras = todo.sublist(p.hasta, p.hasta + k);
        if (tras.any((x) => x.trim().length > 3) && igual(l.sublist(l.length - k), tras)) {
          l = l.sublist(0, l.length - k);
          break;
        }
      }
      l = _cuadra(viejas, l);
      final quiere = _sangria(llenas.first), tiene = _sangria(l.first);
      // Si otra línea ya está donde estaba, solo se ha comido la de la primera.
      final resto = l.skip(1).where((x) => x.trim().isNotEmpty);
      final bien = resto.any((x) => _sangria(x).isNotEmpty && llenas.skip(1).contains(x));
      if (quiere.length > tiene.length) {
        final falta = quiere.substring(tiene.length);
        l = [
          for (final (i, x) in l.indexed)
            if (x.trim().isEmpty || i > 0 && bien) x else '$falta$x'
        ];
      } else if (tiene.length > quiere.length && resto.every((x) => x.startsWith(tiene)) && !bien) {
        final sobra = tiene.length - quiere.length;
        l = [for (final x in l) x.length >= sobra ? x.substring(sobra) : x];
      }
    }
    // Si se lleva la línea que abre un bloque y deja dentro su contenido, no era suya.
    final tras = todo.skip(p.hasta).where((x) => x.trim().isNotEmpty).firstOrNull;
    if (l.isNotEmpty && llenas.length > 1 && tras != null && l.length < viejas.length) {
      final abre = llenas.last, dentro = _sangria(tras).length;
      if (dentro > _sangria(abre).length && dentro > _sangria(l.last).length &&
          !RegExp(r'[:{(\[]\s*$|=>\s*$').hasMatch(l.last)) {
        l = [...l, abre];
      }
    }
    // Las líneas vacías de los bordes separan piezas: se quedan como estaban.
    final cabeza = viejas.takeWhile((x) => x.trim().isEmpty).toList();
    final cola = viejas.reversed.takeWhile((x) => x.trim().isEmpty).toList();
    return [
      ...todo.take(p.desde),
      ...cabeza,
      ...l,
      if (cabeza.length < viejas.length) ...cola,
      ...todo.skip(p.hasta),
    ].join('\n');
  }
}
