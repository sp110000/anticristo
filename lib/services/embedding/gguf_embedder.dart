// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/embedding/gguf_embedder.dart
//
// [Embedder] NATIVO: un [EmbeddingModel] en GGUF ejecutado por llama.cpp
// (`vierordt_llm`). Sustituye a MiniLM/ONNX: no va en el instalador, se
// descarga bajo demanda (reanudable y con SHA-256) a `LILIBusqueda/`.

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

import '../model_downloader.dart';
import 'embedder.dart';
import 'embedding_model.dart';
import '../platform/nombres_anteriores.dart';

class GgufEmbedder implements Embedder {
  GgufEmbedder([this.modelo = EmbeddingModel.e5]);

  @override
  final EmbeddingModel modelo;

  final _log = Logger('GgufEmbedder');
  LlamaEmbedder? _model;

  Future<File> _file() async {
    final base = await getApplicationSupportDirectory();
    final dir = await carpetaPropia(base, 'LILIBusqueda', 'VierordtEmbed');
    return File(p.join(dir.path, modelo.fileName));
  }

  @override
  Future<bool> isInstalled() async => (await _file()).exists();

  @override
  Future<void> init() async {
    try {
      final f = await _file();
      if (await f.exists()) await _load(f);
    } catch (e, st) {
      _log.warning('No se pudo cargar el modelo de embeddings', e, st);
    }
  }

  Future<void> _load(File f) async {
    _model ??= await LlamaEmbedder.load(f.path);
    _log.info('Embeddings listos: ${modelo.displayName} '
        'dim=${_model!.dimension}');
  }

  @override
  Future<void> install({void Function(double progress)? onProgress}) async {
    final f = await _file();
    if (!await f.exists()) {
      await ModelDownloader().download(
        url: modelo.nativeUrl,
        target: f,
        expectedSha256: modelo.sha256,
        onProgress: (fr, _, __) => onProgress?.call(fr),
        isCancelled: () => false,
      );
    }
    await _load(f);
  }

  @override
  bool get isAvailable => _model != null;

  @override
  int get dimension => _model?.dimension ?? modelo.dimension;

  @override
  Future<List<double>> encode(String text, {bool query = false}) =>
      _model!.embed(query ? modelo.query(text) : modelo.passage(text));

  @override
  void dispose() {
    _model?.dispose();
    _model = null;
  }
}
