// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/estilo.dart
//
// La letra y el texto con formato, comunes a los tres editores. Todo inmutable:
// deshacer es volver a la versión anterior.

const _no = Object();

enum Alinea {
  izquierda('Izquierda', 'left', 'l'),
  centro('Centro', 'center', 'ctr'),
  derecha('Derecha', 'right', 'r'),
  justificado('Justificado', 'both', 'just');

  const Alinea(this.nombre, this.w, this.a);

  /// Cómo se llama en un DOCX y en un PPTX.
  final String nombre, w, a;
}

/// Colores que se ofrecen, por filas de tono. El gris de la primera columna es la tinta.
const coloresPaleta = <int>[
  0x111111, 0x444444, 0x888888, 0xBBBBBB, 0xE8E8E8, 0xFFFFFF, //
  0x7F1D1D, 0xC62828, 0xE57373, 0xF9C9C9, 0xFDECEC, 0x9A3412,
  0xE65100, 0xFB8C00, 0xFFCC80, 0xFFF3E0, 0x8D6E00, 0xFBC02D,
  0xFFF176, 0xFFFDE7, 0x1B5E20, 0x2E7D32, 0x81C784, 0xD5EFD7,
  0x004D40, 0x00897B, 0x80CBC4, 0x0D3B66, 0x1565C0, 0x64B5F6,
  0xD6E9FB, 0x311B92, 0x5E35B1, 0xB39DDB, 0x880E4F, 0xD81B60, 0xF48FB1,
];

/// Los de las series de un gráfico, distinguibles también sin ver bien el color.
const coloresSerie = <int>[
  0x257DE0, 0xF47230, 0x00B894, 0xF2A600, 0xEE7FAC, 0x008A17, //
  0x6A4CE2, 0xEC4647,
];

String hex(int c) =>
    (c & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
int? deHex(String? s) =>
    s == null || !RegExp(r'^([0-9a-fA-F]{2})?[0-9a-fA-F]{6}$').hasMatch(s)
        ? null
        : int.parse(s.substring(s.length - 6), radix: 16);

/// Tinta que se lee sobre [fondo].
int tintaSobre(int fondo) {
  final r = fondo >> 16 & 255, g = fondo >> 8 & 255, b = fondo & 255;
  return r * .299 + g * .587 + b * .114 > 150 ? 0x111111 : 0xFFFFFF;
}

int mezcla(int a, int b, double t) {
  int c(int d) =>
      ((a >> d & 255) + ((b >> d & 255) - (a >> d & 255)) * t).round() << d;
  return c(16) | c(8) | c(0);
}

/// Los rasgos de una letra. Lo que es `null` lo decide el párrafo o la página.
class Letra {
  final bool? negrita;
  final bool cursiva, subrayado, tachado;
  final int? color, resalte;
  final String? familia;
  final double? cuerpo;

  /// 1, superíndice; -1, subíndice.
  final int altura;
  final String? enlace;
  const Letra(
      {this.negrita,
      this.cursiva = false,
      this.subrayado = false,
      this.tachado = false,
      this.color,
      this.resalte,
      this.familia,
      this.cuerpo,
      this.altura = 0,
      this.enlace});

  bool get esNegrita => negrita ?? false;

  Letra con(
          {Object? negrita = _no,
          bool? cursiva,
          bool? subrayado,
          bool? tachado,
          Object? color = _no,
          Object? resalte = _no,
          Object? familia = _no,
          Object? cuerpo = _no,
          int? altura,
          Object? enlace = _no}) =>
      Letra(
          negrita: identical(negrita, _no) ? this.negrita : negrita as bool?,
          cursiva: cursiva ?? this.cursiva,
          subrayado: subrayado ?? this.subrayado,
          tachado: tachado ?? this.tachado,
          color: identical(color, _no) ? this.color : color as int?,
          resalte: identical(resalte, _no) ? this.resalte : resalte as int?,
          familia: identical(familia, _no) ? this.familia : familia as String?,
          cuerpo: identical(cuerpo, _no) ? this.cuerpo : cuerpo as double?,
          altura: altura ?? this.altura,
          enlace: identical(enlace, _no) ? this.enlace : enlace as String?);

  /// Esta letra con lo que le falte tomado de [base].
  Letra sobre(Letra base) => Letra(
      negrita: negrita ?? base.negrita,
      cursiva: cursiva || base.cursiva,
      subrayado: subrayado || base.subrayado,
      tachado: tachado || base.tachado,
      color: color ?? base.color,
      resalte: resalte ?? base.resalte,
      familia: familia ?? base.familia,
      cuerpo: cuerpo ?? base.cuerpo,
      altura: altura,
      enlace: enlace);

  /// Lo que esta letra dice distinto de [b]: `sobre` al revés.
  Letra menos(Letra b) => Letra(
      negrita: esNegrita == b.esNegrita ? null : esNegrita,
      cursiva: cursiva && !b.cursiva,
      subrayado: subrayado && !b.subrayado,
      tachado: tachado && !b.tachado,
      color: color == b.color ? null : color ?? 0x111111,
      resalte: resalte,
      familia: familia == b.familia ? null : familia,
      cuerpo: cuerpo == b.cuerpo ? null : cuerpo,
      altura: altura,
      enlace: enlace);

  List<Object?> get _todo => [
        negrita, cursiva, subrayado, tachado, color, resalte, familia,
        cuerpo, //
        altura, enlace
      ];
  @override
  bool operator ==(Object other) {
    if (other is! Letra) return false;
    final a = _todo, b = other._todo;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(_todo);
}

class Tramo {
  final String t;
  final Letra letra;
  const Tramo(this.t, [this.letra = const Letra()]);
}

/// Texto con formato: tramos seguidos, sin tramos vacíos ni dos iguales juntos.
class Rico {
  final List<Tramo> tramos;
  const Rico._(this.tramos);
  static const vacio = Rico._([]);
  factory Rico(Iterable<Tramo> tramos) {
    final r = <Tramo>[];
    for (final t in tramos) {
      if (t.t.isEmpty) continue;
      if (r.isNotEmpty && r.last.letra == t.letra) {
        r.last = Tramo(r.last.t + t.t, t.letra);
      } else {
        r.add(t);
      }
    }
    return Rico._(r);
  }
  factory Rico.de(String s, [Letra letra = const Letra()]) =>
      Rico([Tramo(s, letra)]);

  String get texto => [for (final t in tramos) t.t].join();
  int get largo => tramos.fold(0, (n, t) => n + t.t.length);
  bool get esVacio => tramos.isEmpty;

  Rico corta(int a, [int? b]) {
    final fin = b ?? largo, r = <Tramo>[];
    var i = 0;
    for (final t in tramos) {
      final x = (a - i).clamp(0, t.t.length),
          y = (fin - i).clamp(0, t.t.length);
      if (y > x) r.add(Tramo(t.t.substring(x, y), t.letra));
      i += t.t.length;
    }
    return Rico(r);
  }

  Rico operator +(Rico o) => Rico([...tramos, ...o.tramos]);
  Rico cambia(int a, int b, Rico por) => corta(0, a) + por + corta(b);

  /// La letra en la que se escribiría en [i]: la de antes del cursor.
  Letra en(int i) {
    if (tramos.isEmpty) return const Letra();
    var n = 0;
    for (final t in tramos) {
      n += t.t.length;
      if (i <= n) return t.letra;
    }
    return tramos.last.letra;
  }

  Rico formatea(int a, int b, Letra Function(Letra) f) => Rico([
        ...corta(0, a).tramos,
        for (final t in corta(a, b).tramos) Tramo(t.t, f(t.letra)),
        ...corta(b).tramos
      ]);

  /// ¿Lo cumple todo lo que hay entre [a] y [b]?
  bool todo(int a, int b, bool Function(Letra) f) {
    final q = a == b ? [Tramo('', en(a))] : corta(a, b).tramos;
    return q.isNotEmpty && q.every((t) => f(t.letra));
  }

  /// El mismo texto tras teclear: lo que no ha cambiado conserva su letra.
  /// [nueva]: la letra de lo tecleado; si falta, la del cursor.
  Rico tecleado(String despues, {Letra? nueva}) {
    final antes = texto;
    if (antes == despues) return this;
    var a = 0;
    while (a < antes.length && a < despues.length && antes[a] == despues[a]) {
      a++;
    }
    var i = antes.length, j = despues.length;
    while (i > a && j > a && antes[i - 1] == despues[j - 1]) {
      i--;
      j--;
    }
    // Lo escrito detrás de un enlace no es enlace.
    var letra = nueva ?? (a == 0 && i > 0 ? en(1) : en(a));
    if (letra.enlace != null && i == a && en(a + 1).enlace != letra.enlace) {
      letra = letra.con(enlace: null);
    }
    return cambia(a, i, Rico.de(despues.substring(a, j), letra));
  }

  // ── Marcas de texto llano: `**negrita**` y `*cursiva*`, como las escribe el modelo ──

  static final _marcas = RegExp(
      r'\*\*(?=\S)(.+?)(?<=\S)\*\*|(?<![\w*])\*(?=\S)([^*]+?)(?<=\S)\*(?![\w*])');

  factory Rico.marcado(String s) {
    final r = <Tramo>[];
    var i = 0;
    for (final m in _marcas.allMatches(s)) {
      r.add(Tramo(s.substring(i, m.start)));
      r.add(m[1] != null
          ? Tramo(m[1]!, const Letra(negrita: true))
          : Tramo(m[2]!, const Letra(cursiva: true)));
      i = m.end;
    }
    r.add(Tramo(s.substring(i)));
    return Rico(r);
  }

  String get marcado {
    final b = StringBuffer();
    // Lo que solo cambia de color no corta la negrita.
    final juntos = Rico([
      for (final t in tramos)
        Tramo(
            t.t,
            Letra(
                negrita: t.letra.esNegrita ? true : null,
                cursiva: !t.letra.esNegrita && t.letra.cursiva))
    ]);
    for (final t in juntos.tramos) {
      final m = t.letra.esNegrita
          ? '**'
          : t.letra.cursiva
              ? '*'
              : '';
      // Los espacios, fuera de las marcas: «** a**» no es negrita.
      final q = RegExp(r'^(\s*)(.*?)(\s*)$', dotAll: true).firstMatch(t.t)!;
      b.write(m.isEmpty || q[2]!.isEmpty ? t.t : '${q[1]}$m${q[2]}$m${q[3]}');
    }
    return '$b';
  }
}
