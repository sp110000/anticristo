// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Evaluación del RAG por el MISMO camino que la app: importar archivos reales,
// guardar en la base y `RagService.retrieve`. Tres bancos en una sola base (cada
// uno hace de ruido para los demás). Método y resultados: docs/21.
//
//   flutter test test/rag_eval/rag_eval_test.dart
//
// Por significado: VIERORDT_LLM_LIB=… VIERORDT_EMBED_MODEL=…/e5.gguf
// Con lector de imágenes: además VIERORDT_VISION_MODEL y VIERORDT_VISION_MMPROJ.
// FALLOS=1 lista las preguntas falladas.

import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/models/knowledge_chunk.dart';
import 'package:vierordt/services/database/database.dart';
import 'package:vierordt/services/database_service.dart';
import 'package:vierordt/services/documentos/procesador_documentos.dart';
import 'package:vierordt/services/rag_service.dart';

import 'motores_prueba.dart';

class _Caso {
  final String banco, tipo, pregunta;
  final bool Function(KnowledgeChunk) vale;
  _Caso(this.banco, this.tipo, this.pregunta, this.vale);
}

String _junto(String s) => s.replaceAll(RegExp(r'\s'), '');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const dir = 'test/rag_eval';
  final casos = <_Caso>[];
  final s = DatabaseService.instance;

  Map<String, dynamic> json(String f) =>
      jsonDecode(File('$dir/$f').readAsStringSync()) as Map<String, dynamic>;

  Future<void> importar(String ruta) async {
    final nombre = ruta.split('/').last;
    final r = await ProcesadorDocumentos.procesar(
        File(ruta).readAsBytesSync(), nombre);
    final d = await s.createDocument(nombre);
    for (final c in r.chunks) {
      final k = c.copyWith(documentId: d.id);
      await s.saveChunk(
          k.copyWith(embedding: await RagService.instance.encodeChunk(k)));
    }
  }

  setUpAll(() async {
    await prepararMotores();
    await s.initialize(base: AppDatabase(NativeDatabase.memory()));

    // RUIDO=carpeta: documentos ajenos, para medir con miles de fragmentos.
    final ruido = Platform.environment['RUIDO'];
    if (ruido != null) {
      for (final f in Directory(ruido).listSync()) {
        await importar(f.path);
      }
    }

    // A. Manuales en PDF (36 preguntas).
    for (final f in Directory('$dir/pdfs').listSync()) {
      await importar(f.path);
    }
    for (final p in json('gold.json')['preguntas'] as List) {
      casos.add(_Caso(
          'manuales',
          'es',
          p['pregunta'] as String,
          (c) =>
              c.documentName == '${p['doc']}.pdf' &&
              _junto(c.content).contains(_junto(p['aguja'] as String))));
    }
    // B. Frases en cuatro idiomas (53 preguntas).
    final b = json('banco_v1.json');
    for (final d in b['documentos'] as List) {
      final doc = await s.createDocument(d['nombre'] as String);
      for (final f in d['fragmentos'] as List) {
        final k = KnowledgeChunk(
            id: f['id'] as String,
            documentId: doc.id,
            documentName: doc.name,
            content: f['texto'] as String,
            chunkIndex: 0,
            embedding: const []);
        await s.saveChunk(
            k.copyWith(embedding: await RagService.instance.encodeChunk(k)));
      }
    }
    for (final q in [
      ...b['busqueda'] as List,
      ...json('banco_v1_control.json')['busqueda'] as List
    ]) {
      final rel = (q['relevantes'] as List).cast<String>();
      if (rel.isEmpty) continue;
      casos.add(_Caso('idiomas', q['tipo'] as String, q['pregunta'] as String,
          (c) => rel.contains(c.id)));
    }
    // C. Archivos de todo tipo (extracción incluida).
    final g = json('gold_archivos.json');
    for (final e in g.entries) {
      await importar('$dir/archivos/${e.key}');
      for (final p in e.value['preguntas'] as List) {
        casos.add(_Caso(
            'archivos',
            p['ocr'] as bool ? 'imagen' : 'texto',
            p['pregunta'] as String,
            // huerta.* es el mismo documento en tres formatos.
            (c) =>
                c.documentName.split('.').first.split('_libre').first ==
                    e.key.split('.').first &&
                _junto(c.content).contains(_junto(p['aguja'] as String))));
      }
    }
  });

  tearDownAll(() => s.db.close());

  // VOLCADO=ruta.json: fragmentos y preguntas, para comparar modelos con
  // tool/rag_eval/comparar_modelos.py antes de llevarlos a la app.
  final volcado = Platform.environment['VOLCADO'];
  test('volcado', () async {
    final ch = await s.getAllChunks();
    final preguntas = <Map<String, dynamic>>[];
    for (final c in casos) {
      preguntas.add({
        'banco': c.banco,
        'tipo': c.tipo,
        'pregunta': c.pregunta,
        'valen': [
          for (final k in ch)
            if (c.vale(k)) k.id
        ],
        'palabras': [
          for (final k in await s.searchRelevantChunks(c.pregunta, topK: 20))
            k.id
        ],
      });
    }
    await File(volcado!).writeAsString(jsonEncode({
      'fragmentos': [
        for (final c in ch)
          {'id': c.id, 'contexto': c.contexto, 'texto': c.content}
      ],
      'preguntas': preguntas
    }));
  }, skip: volcado == null);

  test('recall@k y MRR', () async {
    final n = <String, List<double>>{};
    final fallos = <String>[];
    var ms = 0;
    for (final c in casos) {
      final sw = Stopwatch()..start();
      final r = await RagService.instance.retrieve(c.pregunta, topK: 10);
      ms += sw.elapsedMilliseconds;
      final i = r.indexWhere(c.vale);
      for (final k in ['TOTAL', c.banco, '${c.banco}/${c.tipo}']) {
        final a = n.putIfAbsent(k, () => [0, 0, 0, 0, 0]);
        a[0]++;
        if (i == 0) a[1]++;
        if (i >= 0 && i < 3) a[2]++;
        if (i >= 0 && i < 6) a[3]++;
        if (i >= 0) a[4] += 1 / (i + 1);
      }
      if (i < 0 || i > 2) fallos.add('$i ${c.banco}/${c.tipo} ${c.pregunta}');
    }
    final b = StringBuffer(
        '\n${motoresActivos()} · ${casos.length} preguntas · '
        '${(ms / casos.length).toStringAsFixed(1)} ms/pregunta\n'
        '| Grupo | n | recall@1 | recall@3 | recall@6 | MRR |\n|---|---|---|---|---|---|\n');
    for (final k in n.keys.toList()..sort()) {
      final a = n[k]!;
      b.writeln('| $k | ${a[0].toInt()} | ${[
        for (var i = 1; i < 5; i++) (a[i] / a[0]).toStringAsFixed(3)
      ].join(' | ')} |');
    }
    stdout.write(b);
    if (Platform.environment['FALLOS'] != null) {
      stdout.writeln(fallos.join('\n'));
    }
    // Suelo sin modelos: evita que un cambio empeore la búsqueda sin verse.
    final t = n['TOTAL']!;
    expect(t[2] / t[0], greaterThan(.8));
  }, timeout: const Timeout(Duration(minutes: 20)));
}
