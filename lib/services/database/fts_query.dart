// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
/// Utilidades de construcción de consultas para el índice FTS5.
library;

import '../documentos/claves.dart';

/// Construye una expresión `MATCH` **segura** para FTS5 a partir de texto libre.
///
/// Cada término se envuelve como una "frase" entrecomillada (escapando las
/// comillas internas duplicándolas), de modo que los caracteres con significado
/// especial en FTS5 (`:`, `*`, `"`, `(`, `)`, `^` y los operadores
/// `AND`/`OR`/`NOT`) se traten como texto literal.
///
/// Los términos se combinan con **`OR`**: un chunk es candidato si contiene
/// **cualquiera** de las palabras. La relevancia la decide el ranking **BM25**
/// (`ORDER BY rank`), que pondera cada término por su rareza en el corpus (IDF),
/// por lo que las palabras informativas dominan y las vacías (`el`, `es`) apenas
/// influyen. Con `AND` (todas las palabras obligatorias) una pregunta de
/// especialidad multi-término no casaba con ningún chunk y la recuperación
/// devolvía vacío.
///
/// Sin esta sanitización, una consulta habitual —por ejemplo terminada
/// en `?`, o con `:`— provoca `SqliteException: fts5: syntax error`, que rompía
/// la recuperación RAG de forma silenciosa.
///
/// Devuelve cadena vacía si no hay términos utilizables.
///
/// El índice guarda palabras plegadas y sus claves (`textoIndexable`): cada
/// término busca su forma plegada O su clave («faros» encuentra «faro»). En
/// alfabetos no latinos con espacios (ruso, griego, árabe…) también por
/// prefijo, que cubre las declinaciones.
String buildFtsMatchQuery(String query) {
  final partes = <String>{};
  for (final t in informativeTerms(query)) {
    partes.add('"$t"');
    partes.add('"${raiz(t)}"');
    final p = _prefijo(t);
    if (p != null) partes.add('"$p"*');
  }
  return partes.join(' OR ');
}

/// Principio por el que buscar un término de alfabeto no latino, o `null`.
String? _prefijo(String t) {
  if (t.length < 5 || _latinaOPar.hasMatch(t)) return null;
  return t.substring(0, t.length - (t.length - 4).clamp(1, 3));
}

final _latinaOPar = RegExp(
    r'^[a-z0-9]+$|[\u0E00-\u0EFF\u1000-\u109F\u1780-\u17FF\u3040-\u30FF\u3400-\u9FFF\uAC00-\uD7AF]');

/// Términos con contenido de [query]: plegados (minúsculas y sin tildes), sin
/// duplicados, sin palabras vacías y sin los de menos de 3 letras, salvo
/// códigos («C2», «5G»), siglas («IA») y pares de chino o japonés. Con `OR`,
/// una palabra vacía como «que» o «de» casaba con cualquier documento y metía
/// uno ajeno en una pregunta que no tenía nada que ver.
List<String> informativeTerms(String query) {
  final siglas = {
    for (final m in RegExp(r'(?<!\p{L})\p{Lu}{2}(?!\p{L})', unicode: true)
        .allMatches(query))
      plegar(m[0]!)
  };
  final gritando = query == query.toUpperCase();
  return {
    for (final t in palabrasPlegadas(query))
      if (!_vacias.contains(t) &&
          (t.length >= 3 ||
              RegExp(r'\d').hasMatch(t) ||
              (!gritando && siglas.contains(t)) ||
              t.runes.first > 0x0E00))
        t
  }.toList();
}

final _vacias = {for (final w in stopWords) plegar(w)};

/// Cuántos términos de [terms] aparecen en [text] (sin distinguir mayúsculas,
/// tildes ni terminaciones).
int countTermHits(String text, List<String> terms) {
  final palabras = palabrasPlegadas(text).toSet();
  final claves = {for (final p in palabras) raiz(p)};
  return terms.where((t) {
    if (palabras.contains(t) || claves.contains(raiz(t))) return true;
    final p = _prefijo(t);
    return p != null && palabras.any((w) => w.startsWith(p));
  }).length;
}

/// Mínimo de términos informativos que un fragmento debe contener para ser
/// relevante: 1 si la pregunta tiene 1–2, 2 si tiene más.
int minTermHits(int nTerms) => nTerms <= 2 ? 1 : 2;

/// Palabras vacías (español, inglés, portugués y francés) de 3 letras o más.
const Set<String> stopWords = {
  // español
  'que', 'qué', 'los', 'las', 'del', 'por', 'para', 'con', 'una', 'uno',
  'unos', 'unas', 'como', 'cómo', 'más', 'mas', 'pero', 'sus', 'este', 'esta',
  'esto', 'estos', 'estas', 'ese', 'esa', 'eso', 'esos', 'esas', 'aquel',
  'son', 'ser', 'fue', 'era', 'han', 'hay', 'muy', 'sin', 'sobre', 'entre',
  'cual', 'cuál', 'cuales', 'cuáles', 'quien', 'quién', 'donde', 'dónde',
  'cuando', 'cuándo', 'cuanto', 'cuánto', 'porque', 'también', 'todo', 'toda',
  'todos', 'todas', 'algo', 'nos', 'les', 'mis', 'tus', 'mi', 'puede',
  'pueden', 'puedes', 'tiene', 'tienen', 'tengo', 'hace', 'hacer', 'dime',
  'dame', 'explica', 'explícame', 'sabes', 'quiero', 'necesito', 'favor',
  'hola', 'gracias', 'ahora', 'así', 'asi', 'bien', 'cosa', 'cosas', 'está',
  'están', 'estoy', 'eres', 'soy', 'tan', 'ella', 'ellos', 'usted',
  'según', 'segun', 'desde', 'hasta', 'hacia', 'contra', 'durante', 'otro',
  'otra', 'otros', 'otras', 'mismo', 'misma', 'cada', 'solo', 'sólo',
  // inglés
  'the', 'and', 'for', 'are', 'was', 'were', 'what', 'which', 'who', 'how',
  'why', 'when', 'where', 'with', 'this', 'that', 'these', 'those', 'from',
  'about', 'can', 'you', 'your', 'have', 'has', 'does', 'did', 'not', 'but',
  'all', 'any', 'tell', 'please', 'into', 'there', 'their', 'they', 'its',
  // portugués
  'não', 'uma', 'umas', 'uns', 'dos', 'das', 'nas', 'pelo', 'pela', 'pelos',
  'pelas', 'num', 'numa', 'com', 'sem', 'isso', 'isto', 'esse', 'essa',
  'aquilo', 'qual', 'quais', 'quem', 'onde', 'quando', 'quanto', 'quanta',
  'quantos', 'quantas', 'também', 'muito', 'muita', 'você', 'seu', 'sua',
  'meu', 'minha', 'ele', 'ela', 'eles', 'elas', 'tem', 'têm', 'ter', 'estão',
  'são', 'foi', 'pode', 'posso', 'devo', 'faz', 'fazer', 'até', 'então',
  'aqui', 'ali',
  // francés
  'des', 'une', 'est', 'sont', 'dans', 'pour', 'par', 'avec', 'sans', 'sur',
  'sous', 'pas', 'plus', 'qui', 'quoi', 'quel', 'quelle', 'quels', 'quelles',
  'comment', 'combien', 'pourquoi', 'quand', 'faut', 'peut', 'peux', 'vous',
  'nous', 'ils', 'elles', 'leur', 'leurs', 'ses', 'mon', 'ton', 'tes',
  'cette', 'ces', 'cet', 'aux', 'été', 'être', 'avoir', 'fait', 'faire',
  'mais', 'donc', 'aussi', 'très', 'tout', 'tous', 'toute', 'toutes',
};
