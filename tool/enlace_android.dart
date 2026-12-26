// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// La app de verdad más un guion que se empareja con un PC y le pregunta. Lo maneja
// scripts/prueba_enlace.sh; nunca va en una versión publicada.
//
//   flutter build apk --release --dart-define=ANTICRISTO_ENLACE=true -t tool/enlace_android.dart

import 'dart:async';
import 'dart:io';

import 'package:vierordt/main.dart' as app;
import 'package:vierordt/services/enlace/cliente_enlace.dart';
import 'package:vierordt/services/enlace/enlace_app.dart';
import 'package:vierordt/services/llm_engine.dart';
import 'package:vierordt/services/model_manager.dart';

// ignore: avoid_print
void _di(String que) => print('ENLACE $que');

Future<void> main() async {
  app.main();
  try {
    await Future<void>.delayed(const Duration(seconds: 5));
    final datos = File('/data/local/tmp/enlace.txt').readAsLinesSync();
    try {
      await ClienteEnlace.emparejar(direccion: datos[0], codigo: 'AAAA-AAAA-AAAA', nombre: 'Intruso');
      throw StateError('aceptó un código falso');
    } on EnlaceException catch (e) {
      _di('código falso: $e');
    }
    final d = await ClienteEnlace.emparejar(direccion: datos[0], codigo: datos[1], nombre: 'Emulador');
    await EnlaceApp.guardar(d);
    final m = ModelManager.instance;
    await m.usarRemoto((await EnlaceApp.destinos()).single);
    _di('responde ${m.activeModelName} formato=${m.activeTemplate.name} ventana=${m.contextSize}');
    Future<String> pregunta(String p) async => (await LLMEngine.pedir(p, maxTokens: 250)).join();
    final r = Stopwatch()..start();
    final texto = await pregunta('¿Cuál es la capital de Francia? Responde con una palabra.');
    _di('tarda ${r.elapsedMilliseconds} ms');
    // Detener, y que el PC quede libre para la siguiente.
    var n = 0;
    await for (final _ in await LLMEngine.pedir('Escribe un cuento largo sobre un faro.', maxTokens: 250)) {
      if (++n == 5) break;
    }
    final otra = await pregunta('¿Cuánto es 2 + 2? Responde solo con el número.');
    _di('fin cortado=$n respuesta=${texto.replaceAll('\n', ' ')} otra=${otra.replaceAll('\n', ' ')}');
  } catch (e, s) {
    _di('ERROR $e $s');
  }
}
