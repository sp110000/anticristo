// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/rejilla.dart
//
// Cómo se guarda una hoja grande sin que pese: los textos, solo
// donde los hay ([Celdas]); lo que se repite, por tramos ([Tramos] y [Capa]). Nada
// cambia en su sitio: cada cambio da otra hoja que comparte con la anterior lo que no
// se ha tocado, y así deshacer no cuesta memoria.

import 'dart:math' as math;

import 'formato_numero.dart';
import 'formula.dart';

/// Un valor para cada puesto de 0 a [largo] − 1, guardado por tramos iguales.
class Tramos<T> {
  final int largo;
  final List<int> _d;
  final List<T> _v;
  const Tramos._(this.largo, this._d, this._v);
  Tramos.todo(this.largo, T v)
      : _d = [0],
        _v = [v];

  static Tramos<T> _hace<T>(int largo, void Function(void Function(int, T)) f) {
    final d = <int>[], v = <T>[];
    f((en, x) {
      if (en >= largo) return;
      if (d.isNotEmpty && d.last == en) {
        d.removeLast();
        v.removeLast();
      }
      if (v.isNotEmpty && (identical(v.last, x) || v.last == x)) return;
      d.add(en);
      v.add(x);
    });
    return Tramos._(largo, d, v);
  }

  /// De unos tramos en orden, con [vacio] en lo que falte.
  factory Tramos.de(int largo, T vacio, Iterable<(int, int, T)> que) =>
      _hace(largo, (pon) {
        pon(0, vacio);
        for (final (a, b, v) in que) {
          pon(a, v);
          if (b + 1 < largo) pon(b + 1, vacio);
        }
      });

  int _en(int i) {
    var a = 0, b = _d.length - 1;
    while (a < b) {
      final m = (a + b + 1) ~/ 2;
      _d[m] <= i ? a = m : b = m - 1;
    }
    return a;
  }

  T operator [](int i) => _v[_en(i)];
  T get ultimo => _v.last;
  Iterable<T> get valores => _v;

  /// El mismo valor en todas partes.
  bool get uniforme => _d.length == 1;
  bool igualEntre(int a, int b) => _en(a) == _en(b);

  /// Los tramos que tocan de [a] a [b], recortados a ese hueco.
  Iterable<(int, int, T)> entre(int a, int b) sync* {
    b = math.min(b, largo - 1);
    for (var k = _en(a); k < _d.length && _d[k] <= b; k++) {
      final fin = k + 1 < _d.length ? _d[k + 1] - 1 : largo - 1;
      yield (math.max(a, _d[k]), math.min(b, fin), _v[k]);
    }
  }

  Iterable<(int, int, T)> get todos => entre(0, largo - 1);

  /// Cambia lo que hay de [a] a [b], los dos incluidos.
  Tramos<T> cambia(int a, int b, T Function(T) f) {
    b = math.min(b, largo - 1);
    if (a > b) return this;
    return _hace(largo, (pon) {
      for (var k = 0; k < _d.length; k++) {
        final d = _d[k], fin = k + 1 < _d.length ? _d[k + 1] : largo;
        if (fin <= a || d > b) {
          pon(d, _v[k]);
          continue;
        }
        if (d < a) pon(d, _v[k]);
        pon(math.max(d, a), f(_v[k]));
        if (fin > b + 1) pon(b + 1, _v[k]);
      }
    });
  }

  Tramos<T> pon(int a, int b, T v) => cambia(a, b, (_) => v);

  /// Cambia puestos sueltos, todos de una vez.
  Tramos<T> con(Map<int, T> que) {
    if (que.isEmpty) return this;
    final c = que.keys.where((k) => k >= 0 && k < largo).toList()..sort();
    return _hace(largo, (pon) {
      var i = 0;
      for (var k = 0; k < _d.length; k++) {
        final fin = k + 1 < _d.length ? _d[k + 1] : largo;
        pon(_d[k], _v[k]);
        while (i < c.length && c[i] < fin) {
          pon(c[i], que[c[i]] as T);
          if (c[i] + 1 < fin) pon(c[i] + 1, _v[k]);
          i++;
        }
      }
    });
  }

  /// Junta dos: en cada puesto, [f] de lo que hay en cada uno.
  static Tramos<R> junta<A, B, R>(
          Tramos<A> a, Tramos<B> b, R Function(A, B) f) =>
      _hace(a.largo, (pon) {
        var i = 0, j = 0;
        while (i < a._d.length && j < b._d.length) {
          pon(math.max(a._d[i], b._d[j]), f(a._v[i], b._v[j]));
          final x = i + 1 < a._d.length ? a._d[i + 1] : a.largo,
              y = j + 1 < b._d.length ? b._d[j + 1] : a.largo;
          if (x <= y) i++;
          if (y <= x) j++;
        }
      });

  Tramos<R> como<R>(R Function(T) f) => _hace(largo, (pon) {
        for (var k = 0; k < _d.length; k++) {
          pon(_d[k], f(_v[k]));
        }
      });

  /// Hace sitio para [n] puestos en [en]; lo que se sale por el final se pierde.
  Tramos<T> mete(int en, int n, T nuevo) => _hace(largo, (pon) {
        for (final (a, b, v) in todos) {
          if (a < en) pon(a, v);
          if (a <= en && en <= b) pon(en, nuevo);
          if (b >= en && math.max(a, en) + n < largo) {
            pon(math.max(a, en) + n, v);
          }
        }
      });

  /// Quita [n] puestos desde [en]; por el final entra [nuevo].
  Tramos<T> quita(int en, int n, T nuevo) => _hace(largo, (pon) {
        for (final (a, b, v) in todos) {
          if (a < en) pon(a, v);
          if (b >= en + n) pon(math.max(a - n, en), v);
        }
        pon(math.max(en, largo - n), nuevo);
      });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! Tramos<T> || other._d.length != _d.length) return false;
    for (var i = 0; i < _d.length; i++) {
      if (_d[i] != other._d[i] || _v[i] != other._v[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(_d.length, _v.first, _v.last);
}

/// Un valor para cada celda, por tramos de columnas y dentro por tramos de filas: dar
/// formato a una columna entera, a una fila o a toda la hoja cuesta lo mismo que a una celda.
class Capa<T> {
  final Tramos<Tramos<T>> columnas;
  final T vacio;
  const Capa._(this.columnas, this.vacio);
  Capa(this.vacio)
      : columnas =
            Tramos.todo(maxColumnasHoja, Tramos.todo(maxFilasHoja, vacio));

  /// Por columnas, cada una con sus filas.
  Capa.por(this.columnas, this.vacio);

  T en(int f, int c) => columnas[c][f];
  bool get lisa => columnas.uniforme && columnas.ultimo.uniforme;

  Capa<T> cambia(Zona z, T Function(T) f) => Capa._(
      columnas.cambia(z.c1, z.c2, (x) => x.cambia(z.f1, z.f2, f)), vacio);

  /// Cambia celdas sueltas, por su clave.
  Capa<T> con(Map<int, T> que) {
    if (que.isEmpty) return this;
    final por = <int, Map<int, T>>{};
    que.forEach(
        (k, v) => (por[k % maxColumnasHoja] ??= {})[k ~/ maxColumnasHoja] = v);
    return Capa._(
        columnas.con(
            {for (final e in por.entries) e.key: columnas[e.key].con(e.value)}),
        vacio);
  }

  /// Los rectángulos de un mismo valor que caen en [z].
  Iterable<(Zona, T)> trozos(Zona z) sync* {
    for (final (c1, c2, x) in columnas.entre(z.c1, z.c2)) {
      for (final (f1, f2, v) in x.entre(z.f1, z.f2)) {
        yield (Zona(f1, c1, f2, c2), v);
      }
    }
  }

  /// Pone muchos rectángulos. Los pequeños, todos juntos; los grandes, uno a uno.
  Capa<T> conTrozos(Iterable<(Zona, T)> que) {
    var r = this;
    final sueltas = <int, T>{};
    void suelta() {
      r = r.con(sueltas);
      sueltas.clear();
    }

    for (final (z, v) in que) {
      if (z.alto * z.ancho > 4000) {
        suelta();
        r = r.cambia(z, (_) => v);
      } else {
        for (final (f, c) in z.celdas) {
          sueltas[claveCelda(f, c)] = v;
        }
      }
    }
    suelta();
    return r;
  }

  /// Hace sitio (o quita, si [n] es negativo). Lo nuevo copia de [como], si se da.
  Capa<T> lineas(bool filas, int en, int n, {int? como}) {
    if (filas) {
      return Capa._(
          columnas.como((x) => n > 0
              ? x.mete(en, n, como == null ? vacio : x[como])
              : x.quita(en, -n, x.ultimo)),
          vacio);
    }
    final liso = Tramos.todo(maxFilasHoja, vacio);
    return Capa._(
        n > 0
            ? columnas.mete(en, n, como == null ? liso : columnas[como])
            : columnas.quita(en, -n, columnas.ultimo),
        vacio);
  }

  @override
  bool operator ==(Object other) =>
      other is Capa<T> && columnas == other.columnas;
  @override
  int get hashCode => columnas.hashCode;
}

int claveCelda(int f, int c) => f * maxColumnasHoja + c;

/// Lo escrito en una fila. Seguida desde la primera columna, o con sus columnas si hay huecos.
class FilaCeldas {
  static final vacia = FilaCeldas._(null, const []);
  final List<int>? _c;
  final List<String> _t;
  FilaCeldas._(this._c, this._t);

  factory FilaCeldas(List<String> textos) {
    var n = textos.length, llenas = 0;
    while (n > 0 && textos[n - 1].isEmpty) {
      n--;
    }
    for (var i = 0; i < n; i++) {
      if (textos[i].isNotEmpty) llenas++;
    }
    if (n == 0) return vacia;
    if (llenas * 2 >= n) {
      return FilaCeldas._(
          null, n == textos.length ? textos : textos.sublist(0, n));
    }
    return FilaCeldas._([
      for (var i = 0; i < n; i++)
        if (textos[i].isNotEmpty) i
    ], [
      for (var i = 0; i < n; i++)
        if (textos[i].isNotEmpty) textos[i]
    ]);
  }

  factory FilaCeldas.de(Iterable<(int, String)> celdas) {
    final v = [
      for (final e in celdas)
        if (e.$2.isNotEmpty) e
    ]..sort((a, b) => a.$1 - b.$1);
    if (v.isEmpty) return vacia;
    final n = v.last.$1 + 1;
    if (v.length * 2 < n) {
      return FilaCeldas._([for (final e in v) e.$1], [for (final e in v) e.$2]);
    }
    final t = List.filled(n, '');
    for (final (c, x) in v) {
      t[c] = x;
    }
    return FilaCeldas._(null, t);
  }

  int _puesto(int c) {
    final k = _c;
    if (k == null) return c < _t.length ? c : -1;
    var a = 0, b = k.length - 1;
    while (a <= b) {
      final m = (a + b) ~/ 2;
      if (k[m] == c) return m;
      k[m] < c ? a = m + 1 : b = m - 1;
    }
    return -1;
  }

  String operator [](int c) {
    final i = _puesto(c);
    return i < 0 ? '' : _t[i];
  }

  bool get esVacia => _t.isEmpty;

  /// La primera columna que ya no tiene nada.
  int get fin => _t.isEmpty ? 0 : (_c?.last ?? _t.length - 1) + 1;
  int get cuantas =>
      _c == null ? _t.where((t) => t.isNotEmpty).length : _t.length;

  /// Lo escrito de [a] a [b], de izquierda a derecha.
  Iterable<(int, String)> entre(int a, int b) sync* {
    final k = _c;
    if (k == null) {
      for (var c = a; c <= b && c < _t.length; c++) {
        if (_t[c].isNotEmpty) yield (c, _t[c]);
      }
      return;
    }
    for (var i = _desde(a); i < k.length && k[i] <= b; i++) {
      yield (k[i], _t[i]);
    }
  }

  Iterable<(int, String)> get todas => entre(0, maxColumnasHoja - 1);

  int _desde(int c) {
    final k = _c!;
    var a = 0, b = k.length;
    while (a < b) {
      final m = (a + b) ~/ 2;
      k[m] < c ? a = m + 1 : b = m;
    }
    return a;
  }

  bool algoEntre(int a, int b) => entre(a, b).isNotEmpty;

  /// La columna escrita más cercana antes de [c], o −1.
  int anterior(int c) {
    final k = _c;
    if (k != null) {
      final i = _desde(c) - 1;
      return i < 0 ? -1 : k[i];
    }
    var i = math.min(c, _t.length) - 1;
    while (i >= 0 && _t[i].isEmpty) {
      i--;
    }
    return i;
  }

  FilaCeldas con(Map<int, String> que) {
    if (_c == null) {
      final n = que.keys.fold(_t.length, (a, c) => math.max(a, c + 1));
      if (n <= _t.length + 16) {
        final t = [..._t, for (var i = _t.length; i < n; i++) ''];
        que.forEach((c, x) => t[c] = x);
        return FilaCeldas(t);
      }
    }
    return FilaCeldas.de({for (final (c, t) in todas) c: t, ...que}
        .entries
        .map((e) => (e.key, e.value)));
  }

  // ── Lo ya leído. La fila no cambia, así que vale para todas las hojas que la usan. ──

  List<Object?>? _leidas;
  static const _sin = Object();

  late final bool tieneFormulas = _t.any((t) => t.startsWith('='));

  /// Lo que vale lo escrito en [c], si no es una fórmula; de una fórmula, su [Nodo].
  Object? leida(int c) {
    final i = _puesto(c);
    if (i < 0 || _t[i].isEmpty) return null;
    final l = _leidas ??= List.filled(_t.length, _sin);
    final ya = l[i];
    return identical(ya, _sin) ? l[i] = _lee(_t[i]) : ya;
  }

  static Object? _lee(String t) {
    if (t.startsWith('=')) return Nodo.lee(t) ?? ErrorHoja.formula;
    // «'007» se queda como está.
    if (t.startsWith("'")) return t.substring(1);
    return switch (t.toUpperCase()) {
      'VERDADERO' => true,
      'FALSO' => false,
      _ => leerNumero(t)?.valor ?? leerFecha(t)?.valor ?? t
    };
  }
}

/// Un grupo de filas seguidas y lo que se sabe de ellas.
class BloqueFilas {
  final List<FilaCeldas> filas;
  BloqueFilas(this.filas);
  late final int columnas = filas.fold(0, (a, f) => math.max(a, f.fin));
  late final int ultima = filas.lastIndexWhere((f) => !f.esVacia);
  late final int cuantas = filas.fold(0, (a, f) => a + f.cuantas);
  late final bool tieneFormulas = filas.any((f) => f.tieneFormulas);

  /// Los altos calculados y con qué se calcularon.
  List<Object?>? claveAltos;
  Map<int, double> altos = const {};
}

/// Los textos de una hoja.
class Celdas {
  static const porBloque = 1024;
  final List<BloqueFilas?> bloques;
  Celdas._(this.bloques);
  Celdas() : bloques = const [];

  /// Las filas en orden, cada una con su puesto.
  factory Celdas.de(Iterable<(int, FilaCeldas)> filas) {
    final b = <BloqueFilas?>[];
    List<FilaCeldas>? abierto;
    var cual = -1;
    void cierra() {
      if (abierto == null) return;
      while (b.length < cual) {
        b.add(null);
      }
      b.add(BloqueFilas(abierto!));
      abierto = null;
    }

    for (final (f, x) in filas) {
      if (x.esVacia || f >= maxFilasHoja) continue;
      final k = f ~/ porBloque;
      if (k != cual || abierto == null) {
        cierra();
        cual = k;
        abierto = List.filled(porBloque, FilaCeldas.vacia);
      }
      abierto![f % porBloque] = x;
    }
    cierra();
    return Celdas._(b);
  }

  FilaCeldas fila(int f) {
    final k = f ~/ porBloque;
    return k < bloques.length
        ? bloques[k]?.filas[f % porBloque] ?? FilaCeldas.vacia
        : FilaCeldas.vacia;
  }

  String en(int f, int c) => fila(f)[c];

  /// Hasta dónde hay algo escrito.
  late final int filas = () {
    for (var k = bloques.length - 1; k >= 0; k--) {
      final u = bloques[k]?.ultima ?? -1;
      if (u >= 0) return k * porBloque + u + 1;
    }
    return 0;
  }();
  late final int columnas =
      bloques.fold(0, (a, b) => math.max(a, b?.columnas ?? 0));
  late final int cuantas = bloques.fold(0, (a, b) => a + (b?.cuantas ?? 0));
  late final bool tieneFormulas = bloques.any((b) => b?.tieneFormulas ?? false);

  /// Las filas con algo de [a] a [b].
  Iterable<(int, FilaCeldas)> entre(int a, int b) sync* {
    b = math.min(b, filas - 1);
    for (var f = a; f <= b; f++) {
      final k = f ~/ porBloque, bl = bloques[k];
      if (bl == null) {
        f = (k + 1) * porBloque - 1;
        continue;
      }
      final x = bl.filas[f % porBloque];
      if (!x.esVacia) yield (f, x);
    }
  }

  Iterable<(int, FilaCeldas)> get todas => entre(0, maxFilasHoja - 1);

  /// Lo escrito en [z], fila a fila.
  Iterable<(int, int, String)> zona(Zona z) sync* {
    for (final (f, x) in entre(z.f1, z.f2)) {
      for (final (c, t) in x.entre(z.c1, z.c2)) {
        yield (f, c, t);
      }
    }
  }

  /// La celda escrita más cercana en la columna [c] desde [f] (sin contarla), o `null`.
  int? cercana(int f, int c, int paso) {
    for (var i = f + paso; i >= 0 && i < filas; i += paso) {
      final k = i ~/ porBloque;
      if (bloques[k] == null) {
        i = paso > 0 ? (k + 1) * porBloque - 1 : k * porBloque;
        continue;
      }
      if (en(i, c).isNotEmpty) return i;
    }
    return null;
  }

  /// Escribe: por filas, y en cada una por columnas. Solo se copia lo que se toca.
  Celdas con(Map<int, Map<int, String>> que) {
    final b = [...bloques];
    final suyos = <int, List<FilaCeldas>>{};
    que.forEach((f, m) {
      if (f < 0 || f >= maxFilasHoja || m.isEmpty) return;
      final k = f ~/ porBloque;
      final l = suyos[k] ??= k < b.length && b[k] != null
          ? [...b[k]!.filas]
          : List.filled(porBloque, FilaCeldas.vacia);
      l[f % porBloque] = l[f % porBloque].con(m);
    });
    suyos.forEach((k, l) {
      while (b.length <= k) {
        b.add(null);
      }
      b[k] = l.every((f) => f.esVacia) ? null : BloqueFilas(l);
    });
    return Celdas._(b);
  }

  /// Cambia el texto de las fórmulas; lo demás se queda como está.
  Celdas conFormulas(String Function(String) f) {
    if (!tieneFormulas) return this;
    return Celdas._([
      for (final b in bloques)
        b == null || !b.tieneFormulas
            ? b
            : BloqueFilas([for (final x in b.filas) _formulas(x, f)])
    ]);
  }

  static FilaCeldas _formulas(FilaCeldas x, String Function(String) f) {
    if (!x.tieneFormulas) return x;
    var otra = false;
    final m = <(int, String)>[];
    for (final (c, t) in x.todas) {
      final n = t.startsWith('=') ? f(t) : t;
      if (n != t) otra = true;
      m.add((c, n));
    }
    return otra ? FilaCeldas.de(m) : x;
  }

  /// Hace sitio, o quita si [n] es negativo.
  Celdas lineas(bool deFilas, int en, int n) => Celdas.de(deFilas
      ? n > 0
          ? todas.map((e) => (e.$1 >= en ? e.$1 + n : e.$1, e.$2))
          : todas
              .where((e) => e.$1 < en || e.$1 >= en - n)
              .map((e) => (e.$1 >= en ? e.$1 + n : e.$1, e.$2))
      : todas.map((e) => e.$2.fin <= en
          ? e
          : (
              e.$1,
              FilaCeldas.de([
                for (final (c, t) in e.$2.todas)
                  if (c < en || n > 0 || c >= en - n) (c >= en ? c + n : c, t)
              ])
            )));

  /// Como tabla: para comprobar y para hojas pequeñas.
  List<List<String>> get tabla => [
        for (var f = 0; f < filas; f++)
          [for (var c = 0; c < columnas; c++) en(f, c)]
      ];
}

/// Un rectángulo de celdas, con los bordes dentro.
class Zona {
  final int f1, c1, f2, c2;
  const Zona(this.f1, this.c1, this.f2, this.c2);
  factory Zona.entre(int fa, int ca, int fb, int cb) => Zona(
      math.min(fa, fb), math.min(ca, cb), math.max(fa, fb), math.max(ca, cb));
  const Zona.celda(int f, int c) : this(f, c, f, c);
  static const toda = Zona(0, 0, maxFilasHoja - 1, maxColumnasHoja - 1);
  int get alto => f2 - f1 + 1;
  int get ancho => c2 - c1 + 1;
  bool get unica => alto == 1 && ancho == 1;

  /// Columnas enteras, o filas enteras.
  bool get deColumnas => f1 == 0 && f2 == maxFilasHoja - 1;
  bool get deFilas => c1 == 0 && c2 == maxColumnasHoja - 1;
  bool tiene(int f, int c) => f >= f1 && f <= f2 && c >= c1 && c <= c2;
  bool toca(Zona o) => f1 <= o.f2 && o.f1 <= f2 && c1 <= o.c2 && o.c1 <= c2;
  Zona con(Zona o) => Zona(math.min(f1, o.f1), math.min(c1, o.c1),
      math.max(f2, o.f2), math.max(c2, o.c2));

  /// Lo que tiene en común con [o], que la toca.
  Zona dentroDe(Zona o) => Zona(math.max(f1, o.f1), math.max(c1, o.c1),
      math.min(f2, o.f2), math.min(c2, o.c2));

  /// Una a una. Una columna entera son muchas: para lo escrito, `Hoja.escritas`.
  Iterable<(int, int)> get celdas sync* {
    for (var f = f1; f <= f2; f++) {
      for (var c = c1; c <= c2; c++) {
        yield (f, c);
      }
    }
  }

  String get texto => unica
      ? '${letraColumna(c1)}${f1 + 1}'
      : '${letraColumna(c1)}${f1 + 1}:${letraColumna(c2)}${f2 + 1}';

  /// Como se enseña: «B:C» y «3:5» si son columnas o filas enteras.
  String get nombre => deColumnas && !deFilas
      ? '${letraColumna(c1)}:${letraColumna(c2)}'
      : deFilas && !deColumnas
          ? '${f1 + 1}:${f2 + 1}'
          : texto;

  /// Una zona escrita, recortada a la hoja. `null` si no es una o cae fuera.
  static Zona? lee(String s) {
    final n = Nodo.lee(s.replaceAll(r'$', ''));
    final z = switch (n) {
      Ref r => Zona.celda(r.fila, r.columna),
      Rango r => Zona.entre(r.a.fila, r.a.columna, r.b.fila, r.b.columna),
      _ => null
    };
    return z != null && z.toca(toda) ? z.dentroDe(toda) : null;
  }

  @override
  bool operator ==(Object other) =>
      other is Zona &&
      f1 == other.f1 &&
      c1 == other.c1 &&
      f2 == other.f2 &&
      c2 == other.c2;
  @override
  int get hashCode => Object.hash(f1, c1, f2, c2);
}

/// Dónde empieza y acaba cada fila (o columna), con el tamaño de cada una; las
/// escondidas miden 0.
class Sitios {
  final Tramos<double> tamanos;
  final List<double> _p = [];
  Sitios(this.tamanos) {
    var a = 0.0;
    for (final (d, b, w) in tamanos.todos) {
      _p.add(a);
      a += (b - d + 1) * w;
    }
    total = a;
  }
  late final double total;
  int get largo => tamanos.largo;

  double inicio(int i) {
    if (i >= largo) return total;
    final k = tamanos._en(i);
    return _p[k] + (i - tamanos._d[k]) * tamanos._v[k];
  }

  double fin(int i) => inicio(i) + tamanos[i];
  bool visible(int i) => tamanos[i] > 0;

  /// La que hay en el punto [p].
  int en(double p) {
    var a = 0, b = _p.length - 1;
    while (a < b) {
      final m = (a + b + 1) ~/ 2;
      _p[m] <= p ? a = m : b = m - 1;
    }
    while (a > 0 && tamanos._v[a] == 0) {
      a--;
    }
    final w = tamanos._v[a], d = tamanos._d[a];
    final fin = a + 1 < _p.length ? tamanos._d[a + 1] : largo;
    return w == 0
        ? d
        : (d + ((p - _p[a]) / w).floor()).clamp(d, fin - 1).toInt();
  }

  /// La siguiente a la vista hacia [paso] (1 o −1); si no hay más, la misma.
  int otra(int i, int paso) {
    var j = i + paso;
    while (j >= 0 && j < largo) {
      if (visible(j)) return j;
      final k = tamanos._en(j);
      j = paso > 0
          ? (k + 1 < _p.length ? tamanos._d[k + 1] : largo)
          : tamanos._d[k] - 1;
    }
    return i;
  }

  /// Las que se ven de [a] a [b].
  Iterable<int> vistas(int a, int b) sync* {
    for (final (d, h, w) in tamanos.entre(a, b)) {
      for (var i = d; w > 0 && i <= h; i++) {
        yield i;
      }
    }
  }
}
