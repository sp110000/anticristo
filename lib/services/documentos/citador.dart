// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Citas comprobadas. No se le piden al modelo (los pequeños las inventan): la
// app busca, para cada frase de la respuesta, el fragmento que la respalda, y
// solo pone la marca si las palabras y TODAS las cifras de la frase están en
// él. Dart puro.

import '../database/fts_query.dart';
import 'claves.dart';

class Citado {
  /// La respuesta con marcas `[1](fuente:1)`.
  final String texto;

  /// Índices (en la lista de fragmentos dada) en el orden de las marcas: la
  /// marca 1 es `usados[0]`.
  final List<int> usados;

  /// Frases con contenido que ningún fragmento respalda.
  final int sinRespaldo;
  const Citado(this.texto, this.usados, this.sinRespaldo);
}

final _marca = RegExp(r'\s?\[(\d{1,3})\]\(fuente:\d{1,3}\)');

/// El texto sin las marcas de cita (para copiar, leer en voz alta, exportar y
/// para el historial que ve el modelo).
String sinMarcas(String t) => t.replaceAll(_marca, '');

/// Marcas que escribe el modelo por su cuenta: no están comprobadas.
final _delModelo = RegExp(
    r'\s?[\(\[]\s*(?:fragmentos?|fuentes?|fragments?|sources?)\s*:?\s*\d{1,2}(?:\s*(?:,|y|and|-)\s*\d{1,2})*\s*[\)\]]'
    r'|(?<=[\p{L}\d.,;:%)»"])\s\[\d{1,2}\](?!\()',
    caseSensitive: false,
    unicode: true);

/// El punto de una inicial o un tratamiento («C. Olmedo», «Dra. Ruiz») no acaba
/// la frase.
final _finFrase = RegExp(
    r'(?<=[.!?…][)»"*]*)(?<!(?:^|[^\p{L}\d])(?:\p{Lu}|Sr|Sra|Dr|Dra|D|Dña|Prof|Mr|Mrs|Ms|St|art|pág|núm|vs)\.)\s+(?=[\p{Lu}\d¿¡«"*(])|(?<=[。！？])',
    unicode: true);

class _Fragmento {
  final Set<String> palabras, claves, cifras;
  _Fragmento(this.palabras, this.claves, this.cifras);
}

/// Cifras de [t] sin separadores de miles: «1.250,50» y «1250,50» coinciden.
Set<String> cifrasDe(String t) => {
      for (final m in RegExp(r'\d+(?:[.,\s]\d{3})*(?:[.,:]\d+)?').allMatches(t))
        m[0]!
            .replaceAllMapped(
                RegExp(r'(\d)[.,\s](?=\d{3}(?:\D|$))'), (x) => x[1]!)
            .replaceAll(',', '.')
    };

Citado citar(String respuesta, List<String> fragmentos) {
  final fs = [
    for (final f in fragmentos)
      () {
        final p = palabrasPlegadas(f).toSet();
        return _Fragmento(p, {for (final w in p) raiz(w)}, cifrasDe(f));
      }()
  ];
  final usados = <int>[];
  var sin = 0;
  var enCodigo = false;
  final salida = <String>[];

  String frase(String f) {
    final texto = f.replaceAll(RegExp(r'^\s*(?:[-*+•]|\d{1,3}[.)])\s+'), '');
    final terminos = informativeTerms(texto);
    final cifras = cifrasDe(texto);
    if (terminos.length < 3 && (cifras.isEmpty || terminos.isEmpty)) return f;
    var mejor = -1, puntos = 0.0;
    for (var i = 0; i < fs.length; i++) {
      if (!fs[i].cifras.containsAll(cifras)) continue;
      final n = terminos
          .where((t) =>
              fs[i].palabras.contains(t) || fs[i].claves.contains(raiz(t)))
          .length;
      final p = n / terminos.length;
      if (n >= 2 && p > puntos) {
        mejor = i;
        puntos = p;
      }
    }
    // Con cifras que coinciden basta la mitad de las palabras; sin ellas, más.
    if (puntos < (cifras.isEmpty ? .6 : .5)) {
      if (terminos.length >= 4) sin++;
      return f;
    }
    if (!usados.contains(mejor)) usados.add(mejor);
    final n = usados.indexOf(mejor) + 1;
    return '${f.trimRight()} [$n](fuente:$n)';
  }

  for (final l in respuesta.split('\n')) {
    if (l.trimLeft().startsWith('```')) enCodigo = !enCodigo;
    final t = l.trim();
    if (enCodigo ||
        t.isEmpty ||
        t.startsWith('```') ||
        t.startsWith('#') ||
        t.startsWith('|') ||
        t.endsWith(':')) {
      salida.add(l);
      continue;
    }
    salida.add(
        l.replaceAll(_delModelo, '').split(_finFrase).map(frase).join(' '));
  }
  // La misma fuente en frases seguidas: basta la última marca del párrafo.
  final texto = salida.join('\n').replaceAllMapped(
      RegExp(r' \[(\d+)\]\(fuente:\1\)(?=[^\n\[\]]* \[\1\]\(fuente:\1\))'),
      (_) => '');
  return Citado(texto, usados, sin);
}
