// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// La app de verdad más un guion que carga un modelo y genera, para comprobar en un
// Android que el trabajo sigue al salir de la app. Lo maneja scripts/prueba_android.sh;
// nunca va en una versión publicada.
//
//   flutter build apk --release -t tool/prueba_android.dart

import 'dart:async';
import 'dart:io';

import 'package:anticristo_js/anticristo_js.dart';
import 'package:flutter/widgets.dart';
import 'package:vierordt/main.dart' as app;
import 'package:vierordt/services/llm_engine.dart';
import 'package:vierordt/services/model_manager.dart';
import 'package:vierordt/services/platform/trabajo_en_curso.dart';
import 'package:vierordt/services/storage/model_file_ref.dart';
import 'package:vierordt/services/uso_modelo.dart';

const _modelo = '/data/local/tmp/m.gguf';

// ignore: avoid_print
void _di(String que) => print('PRUEBA $que');

String get _donde => WidgetsBinding.instance.lifecycleState?.name ?? '?';

Future<void> main() async {
  app.main();
  try {
    await Future<void>.delayed(const Duration(seconds: 5));
    _di('js ${versionJs()}');
    final m = ModelManager.instance;
    await m.importAndLoadModel(ModelFileRef(
        token: _modelo, fileName: 'm.gguf', sizeBytes: await File(_modelo).length()));
    _di('modelo ${m.getState(ModelId.general).name}');

    if (!m.uso.ocupar(UsuarioModelo.chat)) throw StateError('ocupado');
    _di('empieza activo=${TrabajoEnCurso.instance.activo}');
    var trozos = 0, fuera = 0;
    final texto = StringBuffer();
    // Varias generaciones seguidas, como una tarea de Code: entre dos de ellas es cuando
    // antes se soltaba el modelo.
    for (final p in [
      'Escribe un cuento largo sobre un faro.',
      'Escribe un cuento largo sobre un tren.',
      'Escribe un cuento largo sobre un río.',
      '¿Cuál es la capital de Francia? Responde con una palabra.',
    ]) {
      texto.clear();
      await for (final t in await LLMEngine.pedir(p, maxTokens: 250)) {
        texto.write(t);
        trozos++;
        if (_donde != 'resumed') fuera++;
        if (trozos % 25 == 0) _di('va trozos=$trozos fuera=$fuera app=$_donde');
      }
    }
    m.uso.liberar(UsuarioModelo.chat);
    _di('fin trozos=$trozos fuera=$fuera modelo=${m.getState(ModelId.general).name} '
        'respuesta=${texto.toString().replaceAll('\n', ' ')}');
  } catch (e, s) {
    _di('ERROR $e $s');
  }
}
