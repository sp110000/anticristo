// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/injerto.dart
//
// Un modelo pequeño devuelve a menudo solo la función que ha cambiado, aunque
// se le pida el archivo. Aquí se coloca esa función en su sitio por el nombre.
// Si hay la menor duda (nombre repetido, código suelto) no se hace nada.

class _Def {
  final String nombre;
  final int desde, hasta; // líneas, `hasta` excluida
  final int sangria;
  const _Def(this.nombre, this.desde, this.hasta, this.sangria);
}

class Injerto {
  static final _llaves = RegExp(
      r'^([ \t]*)(?:(?:export|default|async|static|abstract|final|public|private|'
      r'protected|override|pub|suspend|get|set)\s+)*'
      r'(?:(?:class|function\*?|enum|mixin|extension|interface|struct|impl|trait|fn|func|fun|object)\s+(?:\([^)]*\)\s*)?(\w+)|'
      r'(?:const|let|var)\s+(\w+)\s*=\s*(?:async\s*)?(?:function\b|\([^)]*\)\s*=>|\w+\s*=>)|'
      r'(?!if\b|for\b|while\b|switch\b|catch\b|return\b|else\b|do\b|try\b|new\b|throw\b|await\b)'
      r'(?:[\w<>?,\[\]]+\s+)*(\w+)\s*\([^;{}]*\)\s*(?:async\*?\s*|:\s*[\w<>\[\]| ]+)?(?:\{|=>))');
  static final _python = RegExp(r'^([ \t]*)(?:async\s+)?(?:def|class)\s+(\w+)');

  static List<_Def> _definiciones(List<String> l, bool python) {
    final out = <_Def>[];
    for (var i = 0; i < l.length; i++) {
      final m = (python ? _python : _llaves).firstMatch(l[i]);
      if (m == null) continue;
      final nombre = python ? m[2]! : (m[2] ?? m[3] ?? m[4])!;
      final fin = python ? _finSangria(l, i, m[1]!.length) : _finLlaves(l, i);
      if (fin != null) out.add(_Def(nombre, i, fin, m[1]!.length));
    }
    return out;
  }

  /// El texto de cada función, por su nombre. Los nombres repetidos no están.
  static Map<String, String> funciones(String codigo, {required bool python}) {
    final l = codigo.split('\n');
    final defs = _definiciones(l, python);
    return {
      for (final d in defs)
        if (defs.where((x) => x.nombre == d.nombre).length == 1)
          d.nombre: l.sublist(d.desde, d.hasta).join('\n')
    };
  }

  static int _finSangria(List<String> l, int i, int sangria) {
    var fin = i + 1;
    for (var k = i + 1; k < l.length; k++) {
      if (l[k].trim().isEmpty) continue;
      if (l[k].length - l[k].trimLeft().length <= sangria) break;
      fin = k + 1;
    }
    return fin;
  }

  /// Línea siguiente a la llave que cierra la definición de la línea [i].
  static int? _finLlaves(List<String> l, int i) {
    var nivel = 0, parentesis = 0;
    var abierta = false;
    String? cadena;
    var bloque = false;
    for (var k = i; k < l.length; k++) {
      final s = l[k];
      for (var c = 0; c < s.length; c++) {
        final x = s[c];
        if (bloque) {
          if (s.startsWith('*/', c)) {
            bloque = false;
            c++;
          }
        } else if (cadena != null) {
          if (x == r'\') {
            c++;
          } else if (x == cadena) {
            cadena = null;
          }
        } else if (s.startsWith('//', c)) {
          break;
        } else if (s.startsWith('/*', c)) {
          bloque = true;
          c++;
        } else if (x == '"' || x == "'" || x == '`') {
          cadena = x;
        } else if (x == '(' || x == '[') {
          parentesis++;
        } else if (x == ')' || x == ']') {
          parentesis--;
        } else if (x == '{') {
          nivel++;
          if (parentesis == 0) abierta = true;
        } else if (x == '}') {
          if (--nivel == 0 && abierta) return k + 1;
        } else if (x == ';' && nivel == 0 && parentesis == 0) {
          return k + 1; // cuerpo de flecha
        }
      }
      if (cadena != '`') cadena = null;
    }
    return null;
  }

  /// [original] con las funciones de [trozo] en su sitio, o `null` si no se
  /// puede hacer sin adivinar.
  static String? aplicar(String original, String trozo, {required bool python}) {
    var lineas = original.split('\n');
    final t = trozo.trimRight().split('\n');
    final nuevas = _raices(_definiciones(t, python));
    if (nuevas.isEmpty) return null;
    // Lo que quede fuera de las definiciones tiene que estar ya en el archivo.
    final fuera = [
      for (var i = 0; i < t.length; i++)
        if (!nuevas.any((d) => i >= d.desde && i < d.hasta)) t[i].trim()
    ].where((x) => x.isNotEmpty);
    final propias = {for (final x in lineas) x.trim()};
    if (!fuera.every(propias.contains)) return null;

    var cambios = 0;
    bool poner(_Def d) {
      final actuales = _definiciones(lineas, python);
      final iguales = actuales.where((x) => x.nombre == d.nombre).toList();
      if (iguales.length != 1) return false;
      final viejo = iguales.single;
      List<_Def> dentro(List<_Def> l, _Def c) =>
          l.where((x) => x.desde > c.desde && x.hasta <= c.hasta).toList();
      final tiene = {for (final x in dentro(actuales, viejo)) x.nombre};
      final trae = dentro(_definiciones(t, python), d);
      if (tiene.difference({for (final x in trae) x.nombre}).isNotEmpty) {
        // Clase a medias: se colocan sus métodos, no la clase.
        final hijos = _raices(trae);
        return hijos.isNotEmpty && hijos.every(poner);
      }
      final base = lineas[viejo.desde].substring(0, viejo.sangria);
      final cuerpo = [
        for (var i = d.desde; i < d.hasta; i++)
          t[i].trim().isEmpty
              ? ''
              : base + t[i].substring(_comun(t[i], d.sangria))
      ];
      // Un método de clase no lleva `function` delante.
      final fn = RegExp(r'^(\s*(?:async\s+)?)function\s+');
      if (!fn.hasMatch(lineas[viejo.desde]) && viejo.sangria > 0) {
        cuerpo[0] = cuerpo[0].replaceFirstMapped(fn, (m) => m[1]!);
      }
      lineas = [
        ...lineas.take(viejo.desde),
        ...cuerpo,
        ...lineas.skip(viejo.hasta),
      ];
      cambios++;
      return true;
    }

    if (!nuevas.every(poner) || cambios == 0) return null;
    final r = lineas.join('\n');
    return r == original ? null : r;
  }

  static int _comun(String linea, int max) {
    var n = 0;
    while (n < max && n < linea.length && (linea[n] == ' ' || linea[n] == '\t')) {
      n++;
    }
    return n;
  }

  static List<_Def> _raices(List<_Def> l) => [
        for (final d in l)
          if (!l.any((x) => x != d && x.desde <= d.desde && x.hasta >= d.hasta && x.desde < d.desde))
            d
      ];
}
