// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Parte un documento en fragmentos respetando su ESTRUCTURA: no mezcla
// secciones, no corta tablas por la mitad de una fila (y repite la cabecera en
// cada trozo) y anota de qué apartado sale cada uno. Dart puro.

import 'bloque.dart';
import 'limpieza.dart' show sinEspacios;

class Fragmento {
  final String texto;

  /// Títulos por encima: «Contrato › 2. Penalizaciones».
  final String ruta;
  final int? pagina;
  final int? paginaFin;
  final String? lugar;

  /// Letras del principio repetidas del fragmento anterior.
  final int solape;
  const Fragmento(this.texto,
      {this.ruta = '',
      this.pagina,
      this.paginaFin,
      this.lugar,
      this.solape = 0});
}

List<Fragmento> trocear(List<Bloque> bloques, {int? maximo, int? solape}) {
  // En chino o japonés cada letra es casi una palabra: con el mismo largo, el
  // modelo de embeddings (512 tokens) cortaría la mitad.
  final denso = _esDenso(bloques);
  maximo ??= denso ? 450 : 1000;
  solape ??= denso ? 60 : 150;
  return _trocear(bloques, maximo, solape);
}

bool _esDenso(List<Bloque> bloques) {
  var letras = 0, densas = 0;
  for (final b in bloques.take(200)) {
    for (final r in b.comoTexto.runes) {
      if (r < 0x41) continue;
      letras++;
      if (sinEspacios(r) || (r >= 0xAC00 && r <= 0xD7AF)) densas++;
    }
  }
  return densas * 3 > letras;
}

List<Fragmento> _trocear(List<Bloque> bloques, int maximo, int solape) {
  final out = <Fragmento>[];
  final titulos = <(int, String)>[];
  final buf = StringBuffer();
  var largoSolape = 0;
  int? pagIni, pagFin;
  String? lugar;
  var ruta = '';

  void soltar({bool seguir = false}) {
    final t = buf.toString().trim();
    final soloSolape = t.length <= largoSolape;
    buf.clear();
    final habia = largoSolape;
    largoSolape = 0;
    if (t.isEmpty || soloSolape) return;
    out.add(Fragmento(t,
        ruta: ruta,
        pagina: pagIni,
        paginaFin: pagFin,
        lugar: lugar,
        solape: habia));
    pagIni = null;
    if (seguir && solape > 0) {
      final cola = _cola(t, solape);
      if (cola.isNotEmpty) {
        buf.write('$cola\n');
        largoSolape = cola.length + 1;
      }
    }
  }

  void poner(String t, Bloque b) {
    if (buf.length > largoSolape &&
        (buf.length + t.length + 1 > maximo || b.lugar != lugar)) {
      soltar(seguir: b.lugar == lugar);
    }
    lugar = b.lugar;
    pagIni ??= b.pagina;
    pagFin = b.pagina ?? pagFin;
    if (buf.isNotEmpty && !buf.toString().endsWith('\n')) buf.write('\n');
    buf.write(t);
  }

  for (var i = 0; i < bloques.length; i++) {
    final b = bloques[i];
    switch (b.tipo) {
      case TipoBloque.titulo:
        // Un título abre sección, salvo que lo acumulado sea muy corto y del
        // mismo sitio: así no salen fragmentos de una línea.
        if (buf.length - largoSolape >= maximo ~/ 4 || b.lugar != lugar) {
          soltar();
        }
        titulos.removeWhere((t) => t.$1 >= b.nivel);
        titulos.add((b.nivel, b.texto));
        final nueva = titulos.map((t) => t.$2).join(' › ');
        if (buf.isEmpty) ruta = nueva;
        poner(b.texto, b);
      case TipoBloque.tabla:
        for (final t in _trozosDeTabla(b.filas, maximo)) {
          if (buf.length > largoSolape && buf.length + t.length > maximo) {
            soltar();
          }
          if (buf.isEmpty) ruta = titulos.map((t) => t.$2).join(' › ');
          poner(t, b);
        }
      default:
        for (final t in partirTexto(b.comoTexto, maximo - solape - 2)) {
          if (buf.length <= largoSolape) {
            ruta = titulos.map((t) => t.$2).join(' › ');
          }
          poner(t, b);
        }
    }
  }
  soltar();
  return out;
}

/// Últimas palabras de [t], empezando en una frase si se puede. Nunca filas de
/// tabla sueltas.
String _cola(String t, int n) {
  final linea = t.substring(t.lastIndexOf('\n') + 1);
  if (linea.startsWith('|')) return '';
  if (linea.length <= n) return linea;
  final c = linea.substring(linea.length - n);
  final frase = RegExp(r'[.!?。！？]\s*').firstMatch(c);
  if (frase != null && frase.end < c.length - 20) return c.substring(frase.end);
  final esp = c.indexOf(' ');
  return esp < 0 ? '' : c.substring(esp + 1);
}

Iterable<String> _trozosDeTabla(List<List<String>> filas, int maximo) sync* {
  if (filas.isEmpty) return;
  final entera = tablaMarkdown(filas);
  if (entera.length <= maximo) {
    yield entera;
    return;
  }
  // Cabecera demasiado larga (tabla usada para maquetar): no se repite.
  final cab = tablaMarkdown([filas.first]);
  final repetir = cab.length < maximo ~/ 3;
  final lineas = [
    if (!repetir) filaMarkdown(filas.first),
    for (final f in filas.skip(1)) filaMarkdown(f)
  ];
  var act = repetir ? cab : '';
  for (final l in lineas) {
    for (final p in partirTexto(l, maximo - (repetir ? cab.length : 0) - 1)) {
      if (act.length + p.length + 1 > maximo && act.length > cab.length) {
        yield act;
        act = repetir ? cab : '';
      }
      act = act.isEmpty ? p : '$act\n$p';
    }
  }
  if (act.isNotEmpty && act != cab) yield act;
}

/// Parte [t] en trozos de hasta [maximo] por el mejor sitio posible: párrafo,
/// línea, frase (también 。！？ y ؟), coma, espacio y, si no hay más, a lo bruto
/// sin partir un carácter en dos.
List<String> partirTexto(String t, int maximo) {
  final out = <String>[];
  var resto = t.trim();
  while (resto.length > maximo) {
    var corte = -1;
    for (final sep in _separadores) {
      for (final m in sep.allMatches(resto.substring(0, maximo))) {
        corte = m.end;
      }
      if (corte >= maximo ~/ 2) break;
      corte = -1;
    }
    if (corte <= 0) {
      corte = maximo;
      final u = resto.codeUnitAt(corte - 1);
      if (u >= 0xD800 && u <= 0xDBFF) corte--;
    }
    out.add(resto.substring(0, corte).trim());
    resto = resto.substring(corte).trim();
  }
  if (resto.isNotEmpty) out.add(resto);
  return out;
}

final _separadores = [
  RegExp(r'\n\n'),
  RegExp(r'\n'),
  RegExp(r'[.!?؟।]\s|[。！？]'),
  RegExp(r'[;:,،]\s|[；：，、]'),
  RegExp(r'\s'),
];
