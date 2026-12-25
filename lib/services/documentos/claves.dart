// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// CLAVES DE BÚSQUEDA independientes del idioma.
//
// El índice de texto (FTS5) solo sabía inglés (`porter`) y distinguía acentos:
// «antecedencia» no encontraba «antecedência», ni «faros» a «faro», ni
// «pétrir» a «Pétrissez». Aquí se reduce cada palabra a una CLAVE:
//
//  1. `plegar`: minúsculas y sin diacríticos (á→a, ç→c, ñ→n, œ→oe…).
//  2. `raiz`: quita UNA terminación flexiva frecuente del español, portugués,
//     francés o inglés (plural, género, conjugación, adverbio). No detecta el
//     idioma —en un fragmento corto o una pregunta eso falla más de lo que
//     acierta—: las listas están elegidas para que las terminaciones no choquen
//     entre lenguas. Es un reductor LIGERO, no Snowball: prefiere no unir dos
//     palabras distintas antes que unir todas las formas de una.
//
// Se usa igual al indexar y al buscar, así que lo único que importa es que dos
// formas de la misma palabra den la misma clave.
//
//  3. Escrituras sin espacios (chino, japonés, tailandés…) y coreano: PARES de
//     letras, porque FTS5 indexaría la frase entera como una sola palabra.
//  4. Otros alfabetos (ruso, griego, árabe…): no se tocan al indexar; la
//     consulta busca además por prefijo (`fts_query.dart`).
//
// Para añadir un idioma: añade sus terminaciones a `_sufijos` (de más larga a
// más corta da igual: se prueba primero la más larga) y casos al banco (test/rag_eval/).

import 'dart:convert';

import 'limpieza.dart' show sinEspacios;

/// Letra con diacrítico (o ligadura) → su forma simple.
const _plano = <String, String>{
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'å': 'a',
  'ā': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'ē': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ī': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ø': 'o',
  'ō': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ū': 'u',
  'ç': 'c',
  'ñ': 'n',
  'ý': 'y',
  'ÿ': 'y',
  'œ': 'oe',
  'æ': 'ae',
  'ß': 'ss',
  'č': 'c', 'ć': 'c', 'š': 's', 'ś': 's', 'ş': 's', 'ș': 's', 'ž': 'z', //
  'ź': 'z', 'ż': 'z', 'ř': 'r', 'ń': 'n', 'ň': 'n', 'ł': 'l', 'ę': 'e',
  'ě': 'e', 'ą': 'a', 'ă': 'a', 'ğ': 'g', 'ı': 'i', 'ő': 'o', 'ű': 'u',
  'ů': 'u', 'ť': 't', 'ț': 't', 'ţ': 't', 'ď': 'd', 'đ': 'd',
  // griego, ruso y árabe
  'ά': 'α', 'έ': 'ε', 'ή': 'η', 'ί': 'ι', 'ό': 'ο', 'ύ': 'υ', 'ώ': 'ω',
  'ς': 'σ', 'ё': 'е', 'أ': 'ا', 'إ': 'ا', 'آ': 'ا', 'ى': 'ي', 'ة': 'ه',
};

/// Minúsculas y sin diacríticos. Conserva letras de otros alfabetos tal cual.
String plegar(String s) {
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    // Marcas combinantes (á escrita como a + ´) y vocales breves del árabe.
    if ((r >= 0x300 && r <= 0x36F) || (r >= 0x64B && r <= 0x652)) continue;
    final ch = String.fromCharCode(r);
    b.write(_plano[ch] ?? ch);
  }
  return b.toString();
}

/// Terminaciones que se quitan (ya plegadas). Se quita la MÁS LARGA que deje
/// una raíz de al menos [_minRaiz] letras.
const _sufijos = <String>{
  // español y portugués: derivación y conjugación frecuentes
  'amientos', 'imientos', 'amiento', 'imiento',
  'aciones', 'iciones', 'acion', 'icion', 'acoes', 'icoes', 'acao', 'icao',
  'mente', 'idades', 'idade', 'idad',
  'arse', 'erse', 'irse',
  'ando', 'endo', 'iendo', 'indo',
  'ados', 'idos', 'adas', 'idas', 'ado', 'ido', 'ada', 'ida',
  'aban', 'aba', 'avam', 'ava', 'aram', 'eram', 'iram',
  'amos', 'emos', 'imos', 'ais', 'eis',
  'ar', 'er', 'ir', 'an', 'en', 'am', 'em',
  // francés
  'issements', 'issement', 'issons', 'issent', 'issez', 'issait', 'issant',
  'isse', 'ements', 'ement', 'aient', 'ait', 'ant', 'ent', 'ez', 'ons',
  'ees', 'ee', 'ions', 'ion',
  // inglés
  'ations', 'ation', 'ments', 'ment', 'ities', 'ity',
  'ings', 'ing', 'ied', 'ies', 'ed', 'ly',
  // plural y género (todas)
  'es', 'as', 'os', 's', 'a', 'e', 'o',
};

const _minRaiz = 3;
final _maxSufijo = _sufijos.fold<int>(0, (m, s) => s.length > m ? s.length : m);

/// Clave de una palabra YA plegada: hasta dos terminaciones («conserveras» →
/// «conserver» → «conserv») y la vocal final que quede («parpadea» y
/// «parpadee» → «parpad»). Los números y las palabras cortas quedan igual.
String raiz(String palabra) {
  if (palabra.length <= _minRaiz || !_soloLatinas.hasMatch(palabra)) {
    return palabra;
  }
  var r = _quitarSufijo(_quitarSufijo(palabra));
  while (r.length > _minRaiz && 'aeiou'.contains(r[r.length - 1])) {
    r = r.substring(0, r.length - 1);
  }
  return r;
}

final _soloLatinas = RegExp(r'^[a-z]+$');

String _quitarSufijo(String palabra) {
  for (var n = _maxSufijo; n >= 1; n--) {
    if (palabra.length - n < _minRaiz) continue;
    final suf = palabra.substring(palabra.length - n);
    if (_sufijos.contains(suf)) return palabra.substring(0, palabra.length - n);
  }
  return palabra;
}

final _separador = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

bool _enPares(int r) => sinEspacios(r) || (r >= 0xAC00 && r <= 0xD7AF);

/// Palabras plegadas de [texto], en orden (con repeticiones). Los tramos de
/// escrituras sin espacios salen en pares: 停车场 → 停车, 车场.
List<String> palabrasPlegadas(String texto) {
  final out = <String>[];
  for (final p in plegar(texto).split(_separador)) {
    if (p.isEmpty) continue;
    if (!p.runes.any(_enPares)) {
      out.add(p);
      continue;
    }
    final suelto = <int>[], par = <int>[];
    void soltar() {
      if (suelto.isNotEmpty) out.add(String.fromCharCodes(suelto));
      if (par.length == 1) out.add(String.fromCharCode(par.first));
      for (var i = 0; i + 1 < par.length; i++) {
        out.add(String.fromCharCodes([par[i], par[i + 1]]));
      }
      suelto.clear();
      par.clear();
    }

    for (final r in p.runes) {
      if (_enPares(r) != par.isNotEmpty || (par.isEmpty && suelto.isEmpty)) {
        if (_enPares(r) ? suelto.isNotEmpty : par.isNotEmpty) soltar();
      }
      (_enPares(r) ? par : suelto).add(r);
    }
    soltar();
  }
  return out;
}

/// Texto que se indexa para [texto]: cada palabra plegada y, si es distinta,
/// su clave. Así una búsqueda exacta sigue puntuando más que una por clave.
String textoIndexable(String texto) {
  final b = StringBuffer();
  for (final p in palabrasPlegadas(texto)) {
    if (b.isNotEmpty) b.write(' ');
    b.write(p);
    final r = raiz(p);
    if (r != p) b.write(' $r');
  }
  return b.toString();
}

/// Claves distintas de [texto] (para comprobar coincidencias en Dart).
Set<String> clavesDe(String texto) =>
    {for (final p in palabrasPlegadas(texto)) raiz(p)};

/// Texto que indexa FTS5 para un fragmento: el contenido precedido de su
/// contexto (documento y títulos), para que «garantía de la cafetera» encuentre
/// el párrafo de la garantía aunque no diga «cafetera».
String textoDeBusqueda(String documento, String contenido, String? metadata) =>
    textoIndexable('${contextoDe(documento, metadata)}\n$contenido');

/// «manual cafetera › Limpieza»: el sitio del fragmento, en una línea.
String contextoDe(String documento, String? metadata) {
  var ruta = '';
  try {
    final m = metadata == null ? null : jsonDecode(metadata);
    if (m is Map) ruta = (m['ruta_titulos'] ?? m['ruta'] ?? '').toString();
  } on FormatException {/* metadatos de una versión antigua */}
  final nombre = documento
      .replaceFirst(RegExp(r'\.\w{1,5}$'), '')
      .replaceAll(RegExp(r'[_\-]+'), ' ')
      .trim();
  return ruta.isEmpty ? nombre : '$nombre › $ruta';
}
