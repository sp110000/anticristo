// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/internet/busqueda_internet.dart
//
// Búsqueda en internet: DESACTIVADA por defecto y con permiso en cada consulta
// (lo pide `dialogo_internet.dart`). Solo sale el texto que la persona ve y
// acepta, y solo hacia los tres servicios de [FuenteInternet]; ninguno pide
// clave y todos admiten el navegador. Lo que vuelve es texto: no se ejecuta ni
// se sigue ningún enlace.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../models/knowledge_chunk.dart';
import '../catalog/catalog_persistence.dart';

enum FuenteInternet {
  wikipedia('Wikipedia', 'es.wikipedia.org'),
  articulos('Artículos científicos (OpenAlex)', 'api.openalex.org'),
  programacion('Stack Overflow (mejor en inglés)', 'api.stackexchange.com');

  const FuenteInternet(this.nombre, this.host);
  final String nombre, host;
}

class ResultadoInternet {
  const ResultadoInternet(this.fuente, this.titulo, this.url, this.texto);
  final FuenteInternet fuente;
  final String titulo, url, texto;
}

class BusquedaInternet extends ChangeNotifier {
  BusquedaInternet._();
  static final BusquedaInternet instance = BusquedaInternet._();

  static const _clave = 'internet_activo';
  static const maxConsulta = 300;
  static const _porFuente = 2;
  static const _maxTexto = 1200;
  static const _maxRespuesta = 2 << 20;

  bool _activo = false;
  bool get activo => _activo;

  Future<void> cargar() async {
    _activo = await readCatalogFile(_clave) == '1';
    notifyListeners();
  }

  Future<void> cambiar(bool v) async {
    _activo = v;
    notifyListeners();
    await writeCatalogFile(_clave, v ? '1' : '0');
  }

  static Uri direccion(FuenteInternet f, String consulta) => switch (f) {
        FuenteInternet.wikipedia => Uri.https(f.host, '/w/api.php', {
            'action': 'query', 'generator': 'search', 'gsrsearch': consulta,
            'gsrlimit': '$_porFuente', 'prop': 'extracts', 'exintro': '1',
            'explaintext': '1', 'format': 'json', 'origin': '*',
          }),
        FuenteInternet.articulos => Uri.https(f.host, '/works', {
            'search': consulta, 'per-page': '$_porFuente',
            'filter': 'has_abstract:true',
            'select': 'id,doi,display_name,publication_year,abstract_inverted_index',
          }),
        FuenteInternet.programacion => Uri.https(f.host, '/2.3/search/excerpts', {
            'q': consulta, 'site': 'stackoverflow', 'pagesize': '$_porFuente',
            'sort': 'relevance', 'order': 'desc',
          }),
      };

  /// Llamar solo tras el permiso de la persona para ESTA [consulta]. Una fuente
  /// que falla no impide usar las demás: queda anotada en `fallos`.
  Future<({List<ResultadoInternet> resultados, List<String> fallos})> buscar(
      String consulta, Set<FuenteInternet> fuentes,
      {http.Client? cliente}) async {
    if (!_activo) throw StateError('La búsqueda en internet está desactivada.');
    final q = consulta.trim();
    if (q.isEmpty || q.length > maxConsulta) {
      throw ArgumentError('Escribe una búsqueda de hasta $maxConsulta caracteres.');
    }
    final c = cliente ?? http.Client();
    final fallos = <String>[];
    try {
      final listas = await Future.wait([
        for (final f in FuenteInternet.values)
          if (fuentes.contains(f))
            _una(c, f, q).catchError((Object e) {
              fallos.add('${f.nombre}: ${_motivo(e)}');
              return <ResultadoInternet>[];
            })
      ]);
      return (
        // Alternadas: si el modelo solo admite parte, ve algo de cada fuente.
        resultados: [
          for (var i = 0; i < _porFuente; i++)
            for (final l in listas)
              if (i < l.length) l[i]
        ],
        fallos: fallos
      );
    } finally {
      if (cliente == null) c.close();
    }
  }

  static String _motivo(Object e) => switch (e) {
        _Codigo(codigo: 429) => 'demasiadas búsquedas seguidas, espera un rato',
        _Codigo(:final codigo) => 'respondió con el error $codigo',
        FormatException() => 'respuesta no reconocida',
        _ => 'sin conexión',
      };

  static Future<List<ResultadoInternet>> _una(
      http.Client c, FuenteInternet f, String q) async {
    final r = await c
        // El navegador no deja cambiar esta cabecera y ya manda la suya.
        .get(direccion(f, q), headers: kIsWeb ? null : {'user-agent': 'Intelligence'})
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw _Codigo(r.statusCode);
    if (r.bodyBytes.length > _maxRespuesta) throw const FormatException();
    return leer(f, utf8.decode(r.bodyBytes, allowMalformed: true));
  }

  @visibleForTesting
  static List<ResultadoInternet> leer(FuenteInternet f, String cuerpo) {
    try {
      final j = jsonDecode(cuerpo) as Map<String, dynamic>;
      final r = switch (f) {
        FuenteInternet.wikipedia => _wikipedia(j),
        FuenteInternet.articulos => _articulos(j),
        FuenteInternet.programacion => _programacion(j),
      };
      return [
        for (final x in r)
          if (x.texto.isNotEmpty) x
      ];
    } on TypeError {
      throw const FormatException();
    }
  }

  static List<ResultadoInternet> _wikipedia(Map<String, dynamic> j) {
    final paginas = ((j['query'] as Map?)?['pages'] as Map?)?.values.cast<Map>().toList() ?? [];
    paginas.sort((a, b) => (a['index'] as int).compareTo(b['index'] as int));
    return [
      for (final p in paginas)
        _resultado(FuenteInternet.wikipedia, p['title'] as String,
            'https://es.wikipedia.org/?curid=${p['pageid'] as int}', '${p['extract'] ?? ''}')
    ];
  }

  static List<ResultadoInternet> _articulos(Map<String, dynamic> j) => [
        for (final w in (j['results'] as List).cast<Map>())
          _resultado(
              FuenteInternet.articulos,
              '${w['display_name'] ?? 'Sin título'}'
              '${w['publication_year'] == null ? '' : ' (${w['publication_year']})'}',
              _https(w['doi']) ?? _https(w['id']) ?? 'https://openalex.org',
              _resumen(w['abstract_inverted_index'] as Map?))
      ];

  /// OpenAlex da el resumen como {palabra: [posiciones]}.
  static String _resumen(Map? indice) {
    final t = <(int, String)>[
      for (final e in (indice ?? const {}).entries)
        for (final p in e.value as List) (p as int, e.key as String)
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return t.map((x) => x.$2).join(' ');
  }

  static List<ResultadoInternet> _programacion(Map<String, dynamic> j) => [
        for (final x in (j['items'] as List).cast<Map>())
          _resultado(FuenteInternet.programacion, '${x['title']}',
              'https://stackoverflow.com/q/${x['question_id'] as int}', '${x['excerpt'] ?? x['body'] ?? ''}')
      ];

  static String? _https(Object? u) =>
      u is String && Uri.tryParse(u)?.scheme == 'https' ? u : null;

  static ResultadoInternet _resultado(
      FuenteInternet f, String titulo, String url, String texto) {
    final t = _plano(texto);
    return ResultadoInternet(f, _plano(titulo), url,
        t.length > _maxTexto ? '${t.substring(0, _maxTexto)}…' : t);
  }

  static String _plano(String s) => s
      .replaceAll(RegExp('</?[a-zA-Z][^>]*>'), '')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Como contexto del modelo, por el mismo camino que los documentos.
  static List<KnowledgeChunk> comoContexto(List<ResultadoInternet> r) => [
        for (final (i, x) in r.indexed)
          KnowledgeChunk(
              id: 'internet-${i + 1}',
              documentId: 'internet',
              documentName: x.titulo,
              content: x.texto,
              chunkIndex: i,
              embedding: const [],
              metadata: {'tipo': 'internet', 'url': x.url, 'sitio': x.fuente.nombre})
      ];

  /// Lista de enlaces que la APP añade a la respuesta: no la escribe el modelo.
  static String enlaces(List<KnowledgeChunk> chunks) {
    final web = chunks.where((c) => c.metadata?['tipo'] == 'internet').toList();
    if (web.isEmpty) return '';
    String limpio(String t) => t.replaceAllMapped(RegExp(r'[\[\]\\*_`<>]'), (m) => '\\${m[0]}');
    return '\n\n**Consultado en internet** · la IA puede equivocarse: compruébalo aquí\n\n${[
      for (final (i, c) in web.indexed)
        '${i + 1}. [${limpio(c.documentName)}](<${c.metadata!['url']}>)'
    ].join('\n')}';
  }
}

class _Codigo implements Exception {
  const _Codigo(this.codigo);
  final int codigo;
}
