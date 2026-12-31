// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/crear/edicion.dart
//
// Escribir, borrar y dar formato a una lista de párrafos, sin saber de pantallas. Lo usan
// los documentos y las cajas de texto de las diapositivas.

import 'estilo.dart';
import 'parrafo.dart';

/// Un sitio entre dos letras. [f] y [c]: la celda, si está en una tabla; si no, -1.
class Sitio implements Comparable<Sitio> {
  final int p, f, c, i;
  const Sitio(this.p, this.i, [this.f = -1, this.c = -1]);
  bool get enCelda => f >= 0;
  bool mismo(Sitio o) => p == o.p && f == o.f && c == o.c;
  Sitio en(int i) => Sitio(p, i, f, c);
  @override
  int compareTo(Sitio o) => p != o.p
      ? p - o.p
      : f != o.f
          ? f - o.f
          : c != o.c
              ? c - o.c
              : i - o.i;
  @override
  bool operator ==(Object other) => other is Sitio && compareTo(other) == 0;
  @override
  int get hashCode => Object.hash(p, f, c, i);
  @override
  String toString() => enCelda ? '$p[$f,$c]:$i' : '$p:$i';
}

/// Los párrafos y lo que está elegido: de [ancla] a [cursor].
class Edicion {
  final List<Parrafo> parrafos;
  final Sitio ancla, cursor;

  /// La letra con la que se escribirá, si se ha cambiado sin nada elegido.
  final Letra? proxima;
  const Edicion(this.parrafos, this.cursor, [Sitio? ancla, this.proxima])
      : ancla = ancla ?? cursor;

  bool get vacia => ancla == cursor;
  Sitio get a => ancla.compareTo(cursor) <= 0 ? ancla : cursor;
  Sitio get b => ancla.compareTo(cursor) <= 0 ? cursor : ancla;
  Parrafo get parrafo => parrafos[cursor.p];
  CeldaTexto? get celda =>
      cursor.enCelda ? parrafo.tabla!.filas[cursor.f][cursor.c] : null;

  // ── Sitios ──

  static Rico ricoEn(List<Parrafo> ps, Sitio s) =>
      s.enCelda ? ps[s.p].tabla!.filas[s.f][s.c].rico : ps[s.p].rico;
  Rico get rico => ricoEn(parrafos, cursor);

  /// Un objeto cuenta como una letra: se puede estar delante o detrás.
  int largoEn(Sitio s) =>
      s.enCelda || parrafos[s.p].tipo.conTexto ? ricoEn(parrafos, s).largo : 1;

  Sitio ajusta(Sitio s) {
    final p = s.p.clamp(0, parrafos.length - 1), x = parrafos[p];
    if (x.tabla case final t?) {
      final f = s.f.clamp(0, t.filas.length - 1),
          c = s.c.clamp(0, t.filas[f].length - 1);
      return Sitio(p, s.i.clamp(0, t.filas[f][c].rico.largo), f, c);
    }
    return Sitio(p, s.i.clamp(0, x.tipo.conTexto ? x.rico.largo : 1));
  }

  Sitio principioDe(int p) => ajusta(Sitio(p, 0, 0, 0));
  Sitio finDe(int p) => ajusta(Sitio(p, 1 << 30, 1 << 30, 1 << 30));

  Sitio siguiente(Sitio s) {
    if (s.i < largoEn(s)) return s.en(s.i + _salto(s, 1));
    if (s.enCelda) {
      final t = parrafos[s.p].tabla!;
      if (s.c + 1 < t.filas[s.f].length) return Sitio(s.p, 0, s.f, s.c + 1);
      if (s.f + 1 < t.filas.length) return Sitio(s.p, 0, s.f + 1, 0);
    }
    return s.p + 1 < parrafos.length ? principioDe(s.p + 1) : s;
  }

  Sitio anterior(Sitio s) {
    if (s.i > 0) return s.en(s.i - _salto(s, -1));
    if (s.enCelda) {
      if (s.c > 0) return ajusta(Sitio(s.p, 1 << 30, s.f, s.c - 1));
      if (s.f > 0) return ajusta(Sitio(s.p, 1 << 30, s.f - 1, 1 << 30));
    }
    return s.p > 0 ? finDe(s.p - 1) : s;
  }

  /// Un emoji son dos unidades: no se parte.
  int _salto(Sitio s, int hacia) {
    final t = ricoEn(parrafos, s).texto, k = hacia > 0 ? s.i : s.i - 1;
    if (k < 0 || k >= t.length) return 1;
    final c = t.codeUnitAt(k);
    return hacia > 0
        ? (c >= 0xD800 && c < 0xDC00 && k + 1 < t.length ? 2 : 1)
        : (c >= 0xDC00 && c < 0xE000 && k > 0 ? 2 : 1);
  }

  static final _letra = RegExp(r'[\p{L}\p{N}_]', unicode: true);
  Sitio palabra(Sitio s, int hacia) {
    final t = ricoEn(parrafos, s).texto;
    var i = s.i;
    if (hacia > 0) {
      if (i >= t.length) return siguiente(s);
      while (i < t.length && !_letra.hasMatch(t[i])) {
        i++;
      }
      while (i < t.length && _letra.hasMatch(t[i])) {
        i++;
      }
    } else {
      if (i == 0) return anterior(s);
      while (i > 0 && !_letra.hasMatch(t[i - 1])) {
        i--;
      }
      while (i > 0 && _letra.hasMatch(t[i - 1])) {
        i--;
      }
    }
    return s.en(i);
  }

  (Sitio, Sitio) palabraEn(Sitio s) {
    final t = ricoEn(parrafos, s).texto;
    var x = s.i.clamp(0, t.length), y = x;
    while (x > 0 && _letra.hasMatch(t[x - 1])) {
      x--;
    }
    while (y < t.length && _letra.hasMatch(t[y])) {
      y++;
    }
    if (x == y && y < t.length) y++;
    return (s.en(x), s.en(y));
  }

  // ── Selección ──

  Edicion va(Sitio s, {bool extiende = false}) {
    s = ajusta(s);
    return Edicion(parrafos, s, extiende ? ancla : s);
  }

  Edicion elige(Sitio x, Sitio y) => Edicion(parrafos, ajusta(y), ajusta(x));
  Edicion get todo => elige(principioDe(0), finDe(parrafos.length - 1));

  /// Los trozos elegidos: en cada sitio con texto, de qué letra a cuál.
  Iterable<(Sitio, int, int)> get trozos sync* {
    for (var p = a.p; p <= b.p; p++) {
      final x = parrafos[p];
      if (x.tabla case final t?) {
        // Dentro de una celda, solo ella; si no, el rectángulo o la tabla entera.
        final dentro = a.p == p && b.p == p;
        if (dentro && a.mismo(b)) {
          yield (a, a.i, b.i);
          continue;
        }
        for (final (f, r) in t.filas.indexed) {
          for (final (c, z) in r.indexed) {
            if (dentro &&
                (f < a.f ||
                    f > b.f ||
                    c < _min(a.c, b.c) ||
                    c > _max(a.c, b.c))) {
              continue;
            }
            yield (Sitio(p, 0, f, c), 0, z.rico.largo);
          }
        }
      } else {
        yield (
          Sitio(p, 0),
          p == a.p ? a.i : 0,
          p == b.p ? b.i : (x.tipo.conTexto ? x.rico.largo : 1)
        );
      }
    }
  }

  static int _min(int a, int b) => a < b ? a : b;
  static int _max(int a, int b) => a > b ? a : b;

  String get textoElegido {
    final b = StringBuffer();
    Sitio? antes;
    for (final (s, x, y) in trozos) {
      if (antes != null) {
        b.write(antes.p == s.p && antes.f == s.f && s.enCelda ? '\t' : '\n');
      }
      if (s.enCelda || parrafos[s.p].tipo.conTexto) {
        b.write(ricoEn(parrafos, s).texto.substring(x, y));
      }
      antes = s;
    }
    return '$b';
  }

  /// Lo elegido, con su formato, para pegarlo.
  List<Parrafo> get fragmento {
    if (vacia) return const [];
    if (a.enCelda && b.enCelda && a.p == b.p) {
      if (a.mismo(b)) {
        return [
          Parrafo.rico(TipoParrafo.texto, ricoEn(parrafos, a).corta(a.i, b.i))
        ];
      }
      final t = parrafos[a.p].tabla!, c1 = _min(a.c, b.c), c2 = _max(a.c, b.c);
      return [
        Parrafo.tabla(Tabla([
          for (var f = a.f; f <= b.f; f++)
            [
              for (var c = c1; c <= c2 && c < t.filas[f].length; c++)
                t.filas[f][c]
            ]
        ], cabecera: t.cabecera && a.f == 0, borde: t.borde))
      ];
    }
    return [
      for (var p = a.p; p <= b.p; p++)
        if (parrafos[p] case final x)
          if (!x.tipo.conTexto)
            x
          else
            x.con(rico: x.rico.corta(p == a.p ? a.i : 0, p == b.p ? b.i : null))
    ];
  }

  // ── Cambios ──

  List<Parrafo> _con(Sitio s, Rico r) {
    final x = parrafos[s.p];
    return [...parrafos]..[s.p] = s.enCelda
        ? x.con(
            tabla: x.tabla!
                .conCelda(s.f, s.c, x.tabla!.filas[s.f][s.c].con(rico: r)))
        : x.con(rico: r);
  }

  /// Quita lo elegido. Varios párrafos se juntan en el primero.
  Edicion borra() {
    if (vacia) return this;
    if (a.p == b.p && (a.enCelda || parrafos[a.p].tipo.conTexto)) {
      var ps = parrafos;
      for (final (s, x, y) in trozos) {
        ps = Edicion(ps, s)._con(s, ricoEn(ps, s).cambia(x, y, Rico.vacio));
      }
      final s = a.mismo(b) ? a : Sitio(a.p, 0, a.f, _min(a.c, b.c));
      return Edicion(
          ps,
          s,
          null,
          a.mismo(b)
              ? ricoEn(parrafos, a).en(a.i + 1).con(enlace: null)
              : null);
    }
    final x = parrafos[a.p], y = parrafos[b.p];
    // De un objeto elegido no queda nada; de un párrafo, lo de antes y lo de después.
    final antes = x.tipo.conTexto ? x.rico.corta(0, a.i) : Rico.vacio;
    final despues = y.tipo.conTexto ? y.rico.corta(b.i) : Rico.vacio;
    final deX = !x.tipo.conTexto && !x.tipo.esObjetoAntes(a);
    final junto = (x.tipo.conTexto && (a.i > 0 || !y.tipo.conTexto)
            ? x
            : y.tipo.conTexto
                ? y
                : const Parrafo.vacio())
        .con(rico: antes + despues);
    final ps = [
      ...parrafos.take(a.p),
      if (deX) x,
      junto,
      ...parrafos.skip(b.p + 1)
    ];
    return Edicion(ps, Sitio(a.p + (deX ? 1 : 0), antes.largo));
  }

  /// Escribe [t] donde está el cursor, o en lugar de lo elegido.
  Edicion escribe(String t) {
    final e = borra();
    if (!e.cursor.enCelda && !e.parrafo.tipo.conTexto) {
      return e._juntoAlObjeto().escribe(t);
    }
    final r = e.rico, i = e.cursor.i;
    var letra =
        proxima ?? e.proxima ?? (i == 0 && r.largo > 0 ? r.en(1) : r.en(i));
    // Lo escrito al borde de un enlace no es enlace.
    if (letra.enlace != null &&
        (i == 0 || r.en(i + 1).enlace != letra.enlace || i == r.largo)) {
      letra = letra.con(enlace: null);
    }
    final n = Edicion(e._con(e.cursor, r.cambia(i, i, Rico.de(t, letra))),
        e.cursor.en(i + t.length));
    return t == ' ' ? n._sola() : n;
  }

  /// «- », «1. » o «## » al empezar un párrafo lo convierten.
  Edicion _sola() {
    if (cursor.enCelda || parrafo.tipo != TipoParrafo.texto) return this;
    final tipo = switch (parrafo.texto.substring(0, cursor.i)) {
      '- ' || '* ' => TipoParrafo.punto,
      '1. ' || '1) ' => TipoParrafo.numero,
      '# ' => TipoParrafo.titulo,
      '## ' => TipoParrafo.apartado,
      '### ' => TipoParrafo.subapartado,
      '> ' => TipoParrafo.cita,
      _ => null
    };
    if (tipo == null) return this;
    return Edicion(
        [...parrafos]..[cursor.p] =
            parrafo.con(tipo: tipo, rico: parrafo.rico.corta(cursor.i)),
        Sitio(cursor.p, 0));
  }

  /// Un párrafo vacío al lado de una imagen o una tabla, para escribir en él.
  Edicion _juntoAlObjeto() {
    final en = cursor.i == 0 && !cursor.enCelda ? cursor.p : cursor.p + 1;
    return Edicion(
        [...parrafos]..insert(en, const Parrafo.vacio()), Sitio(en, 0));
  }

  /// Intro.
  Edicion parte() {
    final e = borra();
    if (e.cursor.enCelda) return e.escribe('\n');
    final p = e.parrafo, i = e.cursor.i;
    if (!p.tipo.conTexto) return e._juntoAlObjeto();
    // En un punto vacío termina la lista.
    if (p.tipo.esLista && p.rico.esVacio) {
      return e.conParrafo((x) => x.nivel > 0
          ? x.con(nivel: x.nivel - 1)
          : x.con(tipo: TipoParrafo.texto));
    }
    final fin = i == p.rico.largo;
    final sigue = fin &&
            !p.tipo.esLista &&
            p.tipo != TipoParrafo.texto &&
            p.tipo != TipoParrafo.cita
        ? const Parrafo.vacio()
        : p.con(rico: p.rico.corta(i));
    return Edicion([
      ...e.parrafos.take(e.cursor.p),
      p.con(rico: p.rico.corta(0, i)),
      sigue,
      ...e.parrafos.skip(e.cursor.p + 1)
    ], Sitio(e.cursor.p + 1, 0), null,
        fin && sigue.tipo == p.tipo ? p.rico.en(i).con(enlace: null) : null);
  }

  /// La tecla de borrar hacia atrás.
  Edicion atras({bool palabraEntera = false}) {
    if (!vacia) return borra();
    final s = cursor;
    if (s.i > 0) {
      if (!s.enCelda && !parrafo.tipo.conTexto) return quitaParrafo();
      return elige(palabraEntera ? palabra(s, -1) : anterior(s), s).borra();
    }
    if (s.enCelda) return this;
    if (parrafo.tipo.conTexto) {
      if (parrafo.tipo.esLista) {
        return conParrafo((x) => x.con(tipo: TipoParrafo.texto));
      }
      if (parrafo.nivel > 0) {
        return conParrafo((x) => x.con(nivel: x.nivel - 1));
      }
    }
    if (s.p == 0) {
      return parrafo.tipo == TipoParrafo.texto
          ? this
          : conParrafo((x) => x.con(tipo: TipoParrafo.texto));
    }
    return _junta(s.p - 1);
  }

  Edicion adelante({bool palabraEntera = false}) {
    if (!vacia) return borra();
    final s = cursor;
    if (s.i < largoEn(s)) {
      if (!s.enCelda && !parrafo.tipo.conTexto) return quitaParrafo();
      return elige(s, palabraEntera ? palabra(s, 1) : siguiente(s)).borra();
    }
    return s.enCelda || s.p + 1 >= parrafos.length ? this : _junta(s.p);
  }

  /// El párrafo [p] con el siguiente.
  Edicion _junta(int p) {
    final x = parrafos[p], y = parrafos[p + 1];
    if (!x.tipo.conTexto) {
      // Delante de un objeto solo se quita el párrafo si está vacío.
      return y.tipo.conTexto && y.rico.esVacio
          ? Edicion([...parrafos]..removeAt(p + 1), finDe(p))
          : va(x.tabla != null ? finDe(p) : Sitio(p, 1));
    }
    if (!y.tipo.conTexto) {
      return x.rico.esVacio
          ? Edicion(
              [...parrafos]..removeAt(p),
              Edicion([...parrafos]..removeAt(p), const Sitio(0, 0))
                  .principioDe(p))
          : va(principioDe(p + 1));
    }
    final j = (x.rico.esVacio ? y : x).con(rico: x.rico + y.rico);
    return Edicion([...parrafos.take(p), j, ...parrafos.skip(p + 2)],
        Sitio(p, x.rico.largo));
  }

  /// Quita enteros los párrafos elegidos.
  Edicion quitaParrafo() {
    final r = [...parrafos.take(a.p), ...parrafos.skip(b.p + 1)];
    if (r.isEmpty) r.add(const Parrafo.vacio());
    final e = Edicion(r, const Sitio(0, 0));
    return e.va(e.principioDe(_min(a.p, r.length - 1)));
  }

  Edicion mueve(int cuanto) {
    final x = a.p + cuanto, y = b.p + cuanto;
    if (x < 0 || y >= parrafos.length) return this;
    final r = [...parrafos], q = r.sublist(a.p, b.p + 1);
    r
      ..removeRange(a.p, b.p + 1)
      ..insertAll(x, q);
    Sitio s(Sitio s) => Sitio(s.p + cuanto, s.i, s.f, s.c);
    return Edicion(r, s(cursor), s(ancla));
  }

  Edicion conParrafo(Parrafo Function(Parrafo) f) => Edicion(
      [for (final (i, x) in parrafos.indexed) i >= a.p && i <= b.p ? f(x) : x],
      cursor,
      ancla,
      proxima);

  /// El tipo solo lo cambian los que tienen texto.
  Edicion conTipo(TipoParrafo t) =>
      conParrafo((x) => x.tipo.conTexto ? x.con(tipo: t) : x);

  Edicion conAlinea(Alinea? al) {
    if (a.enCelda && a.p == b.p) return conCeldas((c) => c.con(alinea: al));
    return conParrafo((x) => x.con(alinea: al));
  }

  Edicion conCeldas(CeldaTexto Function(CeldaTexto) f) {
    var ps = parrafos;
    for (final (s, _, _) in trozos) {
      if (!s.enCelda) continue;
      final t = ps[s.p].tabla!;
      ps = [...ps]..[s.p] =
          ps[s.p].con(tabla: t.conCelda(s.f, s.c, f(t.filas[s.f][s.c])));
    }
    return Edicion(ps, cursor, ancla, proxima);
  }

  Edicion conTabla(Tabla? Function(Tabla) f) {
    final t = parrafo.tabla;
    if (t == null) return this;
    final n = f(t);
    if (n == null || n.filas.isEmpty || n.columnas == 0) {
      return Edicion(parrafos, cursor).quitaParrafo();
    }
    final e =
        Edicion([...parrafos]..[cursor.p] = parrafo.con(tabla: n), cursor);
    return e.va(cursor);
  }

  /// La letra de lo elegido, o la que se usará al escribir.
  Letra get letra {
    if (proxima != null) return proxima!;
    if (vacia) return rico.en(cursor.i);
    for (final (s, x, y) in trozos) {
      if (y > x && (s.enCelda || parrafos[s.p].tipo.conTexto)) {
        return ricoEn(parrafos, s).en(x + 1);
      }
    }
    return const Letra();
  }

  Edicion conLetra(Letra Function(Letra) f) {
    if (vacia) {
      return Edicion(parrafos, cursor, null, f(letra));
    }
    var ps = parrafos;
    for (final (s, x, y) in trozos) {
      if (!s.enCelda && !parrafos[s.p].tipo.conTexto) continue;
      ps = Edicion(ps, s)._con(s, ricoEn(ps, s).formatea(x, y, f));
    }
    return Edicion(ps, cursor, ancla);
  }

  /// Pega párrafos: el primero y el último se funden con lo que hay alrededor.
  Edicion pega(List<Parrafo> q) {
    if (q.isEmpty) return this;
    final e = borra();
    if (e.cursor.enCelda) {
      // En una celda cabe texto; una tabla rellena las celdas desde esta.
      if (q.length == 1 && q.first.tabla != null) {
        var t = e.parrafo.tabla!;
        final de = q.first.tabla!, s = e.cursor;
        for (final (f, r) in de.filas.indexed) {
          for (final (c, z) in r.indexed) {
            if (s.f + f < t.filas.length && s.c + c < t.filas[s.f + f].length) {
              t = t.conCelda(s.f + f, s.c + c,
                  t.filas[s.f + f][s.c + c].con(rico: z.rico));
            }
          }
        }
        return Edicion([...e.parrafos]..[s.p] = e.parrafo.con(tabla: t), s);
      }
      var r = Rico.vacio;
      for (final (i, x) in q.indexed) {
        r = r + (i == 0 ? Rico.vacio : Rico.de('\n')) + x.rico;
      }
      final i = e.cursor.i;
      return Edicion(
          e._con(e.cursor, e.rico.cambia(i, i, r)), e.cursor.en(i + r.largo));
    }
    if (!e.parrafo.tipo.conTexto) return e._juntoAlObjeto().pega(q);
    final p = e.parrafo, i = e.cursor.i;
    if (q.length == 1 && q.first.tipo.conTexto) {
      final x = q.first;
      final base = p.rico.esVacio && p.tipo == TipoParrafo.texto ? x : p;
      return Edicion(
          [...e.parrafos]..[e.cursor.p] =
              base.con(rico: p.rico.cambia(i, i, x.rico)),
          Sitio(e.cursor.p, i + x.rico.largo));
    }
    final antes = p.rico.corta(0, i), despues = p.rico.corta(i);
    final medio = [...q];
    if (antes.largo > 0) {
      if (medio.first.tipo.conTexto) {
        medio.first = p.con(rico: antes + medio.first.rico);
      } else {
        medio.insert(0, p.con(rico: antes));
      }
    }
    final Sitio fin;
    if (medio.last.tipo.conTexto) {
      fin = Sitio(e.cursor.p + medio.length - 1, medio.last.rico.largo);
      medio.last = medio.last.con(rico: medio.last.rico + despues);
    } else {
      medio.add(p.con(rico: despues));
      fin = Sitio(e.cursor.p + medio.length - 1, 0);
    }
    return Edicion([
      ...e.parrafos.take(e.cursor.p),
      ...medio,
      ...e.parrafos.skip(e.cursor.p + 1)
    ], fin);
  }

  /// Texto de otro programa: una línea, un párrafo; con tabuladores, una tabla.
  Edicion pegaTexto(String t) {
    final l = t.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    while (l.length > 1 && l.last.isEmpty) {
      l.removeLast();
    }
    if (l.length > 1 && l.every((x) => x.contains('\t'))) {
      return pega([
        Parrafo.tabla(Tabla.de([for (final x in l) x.split('\t')]))
      ]);
    }
    if (l.length == 1) return escribe(l.first);
    return pega([for (final x in l) Parrafo(TipoParrafo.texto, x)]);
  }

  /// Un objeto en su propio párrafo.
  Edicion inserta(Parrafo x) {
    final e = borra();
    if (e.cursor.enCelda) {
      return Edicion([...e.parrafos]..insert(e.cursor.p + 1, x), e.cursor)
          .va(Sitio(e.cursor.p + 1, 1, 0, 0));
    }
    if (!e.parrafo.tipo.conTexto) return e._juntoAlObjeto().inserta(x);
    final p = e.parrafo, i = e.cursor.i;
    final antes = p.rico.corta(0, i), despues = p.rico.corta(i);
    final n = [
      ...e.parrafos.take(e.cursor.p),
      if (antes.largo > 0) p.con(rico: antes),
      x,
      // Siempre queda dónde seguir escribiendo.
      p.con(rico: despues),
      ...e.parrafos.skip(e.cursor.p + 1)
    ];
    final en = e.cursor.p + (antes.largo > 0 ? 1 : 0);
    final r = Edicion(n, const Sitio(0, 0));
    return r.va(x.tabla != null ? r.principioDe(en) : Sitio(en + 1, 0));
  }

  ({Edicion edicion, int cuantas}) reemplaza(String que, String por) {
    if (que.isEmpty) return (edicion: this, cuantas: 0);
    final r = RegExp(RegExp.escape(que), caseSensitive: false);
    var n = 0;
    Rico c(Rico x) {
      final m = r.allMatches(x.texto).toList();
      n += m.length;
      for (final k in m.reversed) {
        x = x.cambia(k.start, k.end, Rico.de(por, x.en(k.start + 1)));
      }
      return x;
    }

    final ps = [
      for (final p in parrafos)
        if (p.tabla case final t?)
          p.con(
              tabla: t.con(filas: [
            for (final f in t.filas) [for (final z in f) z.con(rico: c(z.rico))]
          ]))
        else
          p.con(rico: c(p.rico))
    ];
    return (
      edicion: n == 0 ? this : Edicion(ps, const Sitio(0, 0)).va(cursor),
      cuantas: n
    );
  }

  /// Lo siguiente que dice [que], dando la vuelta al llegar al final.
  Edicion? busca(String que) {
    if (que.isEmpty) return null;
    final q = que.toLowerCase();
    final sitios = [
      for (final (p, x) in parrafos.indexed)
        if (x.tabla case final t?)
          for (final (f, r) in t.filas.indexed)
            for (var c = 0; c < r.length; c++) Sitio(p, 0, f, c)
        else
          Sitio(p, 0)
    ];
    final desde = sitios.indexWhere((s) => s.mismo(b));
    for (var k = 0; k <= sitios.length; k++) {
      final s = sitios[(desde + k) % sitios.length];
      final t = ricoEn(parrafos, s).texto.toLowerCase();
      final i = t.indexOf(q, k == 0 ? _min(b.i, t.length) : 0);
      if (i >= 0) return elige(s.en(i), s.en(i + que.length));
    }
    return null;
  }
}

extension on TipoParrafo {
  /// ¿Entra el objeto en lo elegido? Sí, si se empezó delante.
  bool esObjetoAntes(Sitio a) => a.enCelda || a.i == 0;
}
