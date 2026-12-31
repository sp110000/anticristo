// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/storage/model_source_picker_web.dart
//
// Variante WEB de [ModelSourcePicker]. Delega en `web/wllama_glue.js`, que
// retiene los objetos `File` y entrega solo un token.
//
// Por qué NO se usa `file_picker` aquí: en web entrega los bytes
// (`withData: true`) o nada útil, y ese es precisamente el camino que hay que
// evitar para ficheros de varios GB. El `File` del navegador es un handle
// perezoso; en cuanto sus bytes cruzan a Dart, se copian.

import 'dart:async';
import 'dart:js_interop';

import 'model_file_ref.dart';
import 'web_glue.dart';

ModelSourcePicker createModelSourcePicker() => WebModelSourcePicker();

class WebModelSourcePicker implements ModelSourcePicker {
  @override
  bool get isSupported => liliGlue != null;

  @override
  bool get supportsDragAndDrop => true;

  /// Controladores de drop ya instalados, por clave de extensiones. El JS
  /// registra los listeners una sola vez por conjunto.
  final Map<String, StreamController<ModelFileRef>> _dropControllers = {};

  @override
  Future<ModelFileRef?> pick({required List<String> extensions}) async {
    final accept = extensions.map((e) => '.$e').join(',');
    final handle = await requireGlue().pickFile(accept).toDart;
    return handle == null ? null : _toRef(handle);
  }

  @override
  Stream<ModelFileRef> dropped({required List<String> extensions}) {
    final key = extensions.join(',');
    final existing = _dropControllers[key];
    if (existing != null) return existing.stream;

    // `broadcast`: varios widgets pueden querer escuchar el mismo drop, y los
    // listeners del navegador no se pueden desinstalar por suscriptor.
    final controller = StreamController<ModelFileRef>.broadcast();
    _dropControllers[key] = controller;

    void onDrop(JsFileHandle handle) {
      if (!controller.isClosed) controller.add(_toRef(handle));
    }

    requireGlue().installDropTarget(
      extensions.map((e) => '.$e'.toJS).toList().toJS,
      onDrop.toJS,
    );
    return controller.stream;
  }

  ModelFileRef _toRef(JsFileHandle h) => ModelFileRef(
        token: h.token,
        fileName: h.name,
        sizeBytes: h.size,
      );
}
