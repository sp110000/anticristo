// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Evaluación del RAG (Fase 0): recall@k y MRR de las ramas BM25, densa y RRF
// sobre un gold set fijo (test/rag_eval/gold.json, corpus inventado en
// test/rag_eval/corpus/). NO cambia el algoritmo: lo mide. Resultados y
// método en docs/21-evaluacion-rag.md.
//
//   dart test test/rag_eval/rag_eval_test.dart
//
// La rama densa necesita la librería nativa y el GGUF de e5 (si faltan, se
// omite y se informa «no medido»):
//   VIERORDT_LLM_LIB=…/libvierordt_llm.so \
//   VIERORDT_EMBED_MODEL=…/multilingual-e5-small-q5_0.gguf \
//     dart test test/rag_eval/rag_eval_test.dart
//
// Fidelidad con la app (lo que se reproduce y lo que no):
//   - troceado: `createTextChunks` real (1024/200), por página (\f) como
//     PdfProcessor; NO se aplica `_cleanAndDetectStructure` ni el formateo de
//     tablas (el corpus es texto plano sin tablas);
//   - BM25: la MISMA DDL FTS5 y la MISMA consulta que la app (comprobado abajo
//     contra el código fuente) + el filtro de términos de
//     `DatabaseService.searchRelevantChunks`;
//   - denso: prefijos y umbral de `EmbeddingModel`, coseno de `VectorMath`;
//   - RRF: `reciprocalRankFusion`, copia de la fórmula de `RagService`.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:test/test.dart';
import 'package:vierordt/services/database/fts_query.dart';
import 'package:vierordt/services/embedding/embedding_model.dart';
import 'package:vierordt/services/rag_eval.dart';
import 'package:vierordt/services/ranking_util.dart';
import 'package:vierordt/services/text_chunker.dart';
import 'package:vierordt/services/vector_math.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

// Copias literales de la app; el test 'la DDL y la consulta son las de la app'
// falla si divergen.
const _ddlFts = 'CREATE VIRTUAL TABLE knowledge_chunks_fts USING fts5('
    '  content, '
    '  tokenize="porter unicode61"'
    ');';
const _sqlFts = 'SELECT kc.id AS id '
    'FROM knowledge_chunks_fts '
    'JOIN knowledge_chunks kc ON kc.rowid = knowledge_chunks_fts.rowid '
    'WHERE knowledge_chunks_fts MATCH ? '
    'ORDER BY knowledge_chunks_fts.rank';

/// `topK` por defecto de `RagService.retrieve`.
const _topK = 3;

class _Chunk {
  final String id;
  final String doc;
  final String content;
  _Chunk(this.id, this.doc, this.content);
}

class _Pregunta {
  final String doc, pregunta, aguja;
  _Pregunta(this.doc, this.pregunta, this.aguja);
}

void main() {
  const dir = 'test/rag_eval';
  late List<_Chunk> chunks;
  late List<_Pregunta> gold;
  late List<Set<String>> relevantes;
  late QueryExecutor db;

  setUpAll(() async {
    chunks = [];
    final ficheros = Directory('$dir/corpus')
        .listSync()
        .whereType<File>()
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in ficheros) {
      final doc = f.uri.pathSegments.last.replaceAll('.txt', '');
      var i = 0;
      for (final pagina in f.readAsStringSync().split('\f')) {
        for (final c
            in createTextChunks(pagina.trim(), chunkSize: 1024, overlap: 200)) {
          chunks.add(_Chunk('$doc#${i++}', doc, c));
        }
      }
    }
    final j = jsonDecode(File('$dir/gold.json').readAsStringSync()) as Map;
    gold = [
      for (final p in j['preguntas'] as List)
        _Pregunta(
            p['doc'] as String, p['pregunta'] as String, p['aguja'] as String),
    ];
    relevantes = [
      for (final p in gold)
        {
          for (final c in chunks)
            if (c.doc == p.doc && c.content.contains(p.aguja)) c.id
        },
    ];

    db = NativeDatabase.memory();
    await db.ensureOpen(_NoUser());
    await db.runCustom(
        'CREATE TABLE knowledge_chunks (id TEXT PRIMARY KEY, content TEXT)');
    await db.runCustom(_ddlFts);
    await db.runCustom(
        'CREATE TRIGGER knowledge_chunks_ai AFTER INSERT ON knowledge_chunks BEGIN '
        '  INSERT INTO knowledge_chunks_fts(rowid, content) VALUES (new.rowid, new.content); '
        'END;');
    for (final c in chunks) {
      await db.runInsert(
          'INSERT INTO knowledge_chunks (id, content) VALUES (?, ?)',
          [c.id, c.content]);
    }
  });

  tearDownAll(() => db.close());

  test('la DDL y la consulta FTS5 son las de la app', () {
    final ddl = File('lib/services/database/database.dart').readAsStringSync();
    final dao = File('lib/services/database/daos.dart').readAsStringSync();
    String plano(String s) => s.replaceAll(RegExp(r"'\s*\n\s*'"), '');
    expect(plano(ddl), contains(_ddlFts));
    expect(plano(dao), contains(_sqlFts));
  });

  test('gold set: 30–100 preguntas y cada aguja está en algún fragmento', () {
    expect(gold.length, inInclusiveRange(30, 100));
    for (var i = 0; i < gold.length; i++) {
      expect(relevantes[i], isNotEmpty,
          reason: 'aguja no encontrada: «${gold[i].aguja}»');
    }
  });

  /// Rama léxica como `DatabaseService.searchRelevantChunks`, sin el corte
  /// final a topK (lo aplica quien llama).
  Future<List<String>> bm25(String q) async {
    final match = buildFtsMatchQuery(q);
    if (match.isEmpty) return [];
    final rows = await db.runSelect(_sqlFts, [match]);
    final ids = rows.map((r) => r['id'] as String).toList();
    final terms = informativeTerms(q);
    final need = minTermHits(terms.length);
    final byId = {for (final c in chunks) c.id: c};
    return orderByIds(ids.map((i) => byId[i]!).toList(), ids, (c) => c.id)
        .where((c) => countTermHits(c.content, terms) >= need)
        .map((c) => c.id)
        .toList();
  }

  final lib = Platform.environment['VIERORDT_LLM_LIB'];
  final modelo = Platform.environment['VIERORDT_EMBED_MODEL'];
  final sinDenso = (lib == null || modelo == null)
      ? 'define VIERORDT_LLM_LIB y VIERORDT_EMBED_MODEL'
      : null;

  test('BM25 (y RRF/denso si hay modelo): recall@k y MRR', () async {
    final resultados = <String, Map<String, double>>{};
    void anota(String nombre, List<List<String>> ranked) {
      resultados[nombre] = {
        'recall@1': recallAtK(ranked, relevantes, 1),
        'recall@3': recallAtK(ranked, relevantes, 3),
        'recall@5': recallAtK(ranked, relevantes, 5),
        'MRR@10': meanReciprocalRank(ranked, relevantes, cutoff: 10),
      };
    }

    final lex = [for (final p in gold) await bm25(p.pregunta)];
    anota('BM25 (app: filtro de términos)', lex);
    // Lo que devuelve retrieve() sin modelo semántico: los topK de BM25.
    anota('retrieve() solo BM25, topK=3',
        [for (final l in lex) l.take(_topK).toList()]);

    if (sinDenso == null) {
      final e = await LlamaEmbedder.load(modelo!);
      final vec = <String, List<double>>{};
      for (final c in chunks) {
        vec[c.id] = await e.embed(EmbeddingModel.passage(c.content));
      }
      final densoSinUmbral = <List<String>>[];
      final densoApp = <List<String>>[];
      for (final p in gold) {
        final q = await e.embed(EmbeddingModel.query(p.pregunta));
        final s = [
          for (final c in chunks)
            MapEntry(c.id, VectorMath.cosineSimilarity(q, vec[c.id]!)),
        ]..sort((a, b) => b.value.compareTo(a.value));
        densoSinUmbral.add(s.map((x) => x.key).toList());
        densoApp.add(s
            .where((x) => x.value >= EmbeddingModel.minSimilarity)
            .map((x) => x.key)
            .toList());
      }
      e.dispose();
      anota('Denso sin umbral (e5)', densoSinUmbral);
      anota('Denso (app: umbral ${EmbeddingModel.minSimilarity})', densoApp);
      // Híbrido como RagService.retrieve: cada rama aporta topK*2 y se fusiona.
      final rrf = [
        for (var i = 0; i < gold.length; i++)
          reciprocalRankFusion([
            densoApp[i].take(_topK * 2).toList(),
            lex[i].take(_topK * 2).toList(),
          ]),
      ];
      anota('RRF (app: topK*2 por rama)', rrf);
      anota('retrieve() híbrido, topK=3',
          [for (final l in rrf) l.take(_topK).toList()]);
    }

    final b = StringBuffer()
      ..writeln('\nEvaluación RAG: ${gold.length} preguntas, '
          '${chunks.length} fragmentos')
      ..writeln('| Rama | recall@1 | recall@3 | recall@5 | MRR@10 |')
      ..writeln('|---|---|---|---|---|');
    resultados.forEach((k, v) {
      b.writeln(
          '| $k | ${v.values.map((x) => x.toStringAsFixed(3)).join(' | ')} |');
    });
    if (sinDenso != null) b.writeln('Denso y RRF: no medidos ($sinDenso).');
    stdout.write(b);
    final out = Platform.environment['RAG_EVAL_OUT'];
    if (out != null) {
      File(out).writeAsStringSync(
          const JsonEncoder.withIndent(' ').convert(resultados));
    }
    for (final v in resultados.values) {
      for (final x in v.values) {
        expect(x, inInclusiveRange(0, 1));
      }
    }
  }, timeout: const Timeout(Duration(minutes: 10)));

  group('citas [n] de una respuesta', () {
    test('todas existen', () {
      expect(
          citasInvalidas('Según [1] y [2, 3], y el Fragmento 3.', 3), isEmpty);
    });
    test('detecta las que no existen', () {
      expect(citasInvalidas('Ver [4], [0] y Fragmento 7; [2].', 3), [0, 4, 7]);
    });
    test('sin citas no hay errores', () {
      expect(citasInvalidas('Respuesta sin referencias.', 0), isEmpty);
    });
    test('ignora corchetes que no son números', () {
      expect(citasInvalidas('Una lista [a] y un enlace [texto](url).', 1),
          isEmpty);
    });
  });
}

class _NoUser extends QueryExecutorUser {
  @override
  int get schemaVersion => 1;
  @override
  Future<void> beforeOpen(
      QueryExecutor executor, OpeningDetails details) async {}
}
