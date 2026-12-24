// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Motores reales para el evaluador, desde rutas dadas por el entorno.

import 'dart:io';

import 'package:vierordt/services/embedding/embedder.dart';
import 'package:vierordt/services/embedding/embedding_model.dart';
import 'package:vierordt/services/rag_service.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

final _activos = <String>['palabras'];
String motoresActivos() => _activos.join(' + ');

Future<void> prepararMotores() async {
  final e = Platform.environment;
  final emb = e['VIERORDT_EMBED_MODEL'];
  if (emb != null && e['VIERORDT_LLM_LIB'] != null) {
    RagService.instance.usarEmbedder(_Emb(await LlamaEmbedder.load(emb)));
    _activos.add('significado (${emb.split('/').last})');
  }
}

class _Emb implements Embedder {
  final LlamaEmbedder m;
  _Emb(this.m);
  @override
  bool get isAvailable => true;
  @override
  int get dimension => m.dimension;
  @override
  Future<List<double>> encode(String t, {bool query = false}) =>
      m.embed(query ? EmbeddingModel.query(t) : EmbeddingModel.passage(t));
  @override
  Future<void> init() async {}
  @override
  Future<void> install({void Function(double progress)? onProgress}) async {}
  @override
  Future<bool> isInstalled() async => true;
  @override
  void dispose() => m.dispose();
}
