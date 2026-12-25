// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/embedding/embedder_factory_web.dart
//
// Variante WEB del selector de embeddings. La elige `embedder_factory.dart`
// cuando `dart:js_interop` está disponible (Flutter web). No importa `onnxruntime`.

import 'embedder.dart';
import 'embedding_model.dart';
import 'web_embedder.dart';

/// Motor de embeddings web: el GGUF de `m` en wllama.
Embedder createEmbedder(EmbeddingModel m) => WebEmbedder(m);
