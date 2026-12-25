// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Motores reales para el evaluador, desde rutas dadas por el entorno.

import 'dart:io';

import 'package:vierordt/services/documentos/procesador_documentos.dart';
import 'package:vierordt/services/embedding/embedder.dart';
import 'package:vierordt/services/embedding/embedding_model.dart';
import 'package:vierordt/services/rag_service.dart';
import 'package:vierordt/services/vision/lector_vision.dart';
import 'package:vierordt/services/vision/motor_vision_io.dart';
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
  final vision = e['VIERORDT_VISION_DIR'];
  if (vision != null) {
    final l = LectorVision(MotorVisionIo(carpeta: Directory(vision)));
    ProcesadorDocumentos.lectorImagenes = () => l;
    _activos.add('imágenes');
  }
}

class _Emb implements Embedder {
  @override
  EmbeddingModel get modelo => EmbeddingModel.values
      .firstWhere((x) => x.dimension == m.dimension);
  final LlamaEmbedder m;
  _Emb(this.m);
  @override
  bool get isAvailable => true;
  @override
  int get dimension => m.dimension;
  @override
  Future<List<double>> encode(String t, {bool query = false}) =>
      m.embed(query ? modelo.query(t) : modelo.passage(t));
  @override
  Future<void> init() async {}
  @override
  Future<void> install({void Function(double progress)? onProgress}) async {}
  @override
  Future<bool> isInstalled() async => true;
  @override
  void dispose() => m.dispose();
}
