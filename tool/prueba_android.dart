// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// La app de verdad más un guion que carga un modelo y genera, para comprobar en un
// Android que el trabajo sigue al salir de la app. Lo maneja scripts/prueba_android.sh;
// nunca va en una versión publicada.
//
//   flutter build apk --release -t tool/prueba_android.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:lili_js/lili_js.dart';
import 'package:lili_pdf/lili_pdf.dart';
import 'package:flutter/widgets.dart';
import 'package:lili/main.dart' as app;
import 'package:lili/services/boveda/boveda.dart';
import 'package:lili/services/boveda/custodia_app.dart';
import 'package:lili/services/llm_engine.dart';
import 'package:lili/services/model_manager.dart';
import 'package:lili/services/platform/trabajo_en_curso.dart';
import 'package:lili/services/storage/model_file_ref.dart';
import 'package:lili/services/uso_modelo.dart';

const _modelo = '/data/local/tmp/m.gguf';

// Sin tabla de referencias: el lector la reconstruye.
const _pdf = '%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n'
    '2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n'
    '3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Contents 4 0 R'
    '/Resources<</Font<</F 5 0 R>>>>>>endobj\n'
    '4 0 obj<</Length 40>>stream\nBT /F 12 Tf 20 100 Td (Hola LILI) Tj ET   \nendstream endobj\n'
    '5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj\n'
    'trailer<</Root 1 0 R>>\n%%EOF';

// ignore: avoid_print
void _di(String que) => print('PRUEBA $que');

String get _donde => WidgetsBinding.instance.lifecycleState?.name ?? '?';

Future<void> main() async {
  app.main();
  try {
    await Future<void>.delayed(const Duration(seconds: 5));
    _di('js ${versionJs()}');
    final (k1, g) = await custodiaDeLaApp();
    final (k2, _) = await custodiaDeLaApp();
    _di('clave ${g.name} ${Boveda.instance.guarda.name}');
    if (g != Guarda.sistema || base64.encode(k1) != base64.encode(k2) || !Boveda.instance.cifra) {
      throw StateError('el almacén de claves no guarda la de las conversaciones');
    }
    if (!lectorPdfDisponible) throw StateError('falta el lector de PDF');
    final hoja = (await leerPdf(ascii.encode(_pdf))).single;
    _di('pdf ${hoja.textos}');
    if (hoja.textos.join(' ') != 'Hola LILI') throw StateError('el PDF se lee mal');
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
