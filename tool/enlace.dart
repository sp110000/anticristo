// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Probar el enlace entre equipos con un modelo de verdad, sin la app (docs/26).
// No va en ninguna versión publicada. Necesita la biblioteca del motor: la de la app
// de Linux vale (VIERORDT_LLM_LIB=…/lib/libvierordt_llm.so).
//
//   dart run tool/enlace.dart prueba modelo.gguf        todo en este equipo, con medidas
//   dart run tool/enlace.dart pc modelo.gguf            comparte y enseña el código
//   dart run tool/enlace.dart telefono 192.168.1.20:8766 ABCD-EFGH-JKMN "Pregunta"
//   ANTICRISTO_CLAVE=… dart run tool/enlace.dart servidor https://mi.servidor "Pregunta"

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:vierordt/services/chat_template.dart';
import 'package:vierordt/services/engine/hilos.dart';
import 'package:vierordt/services/enlace/cliente_enlace.dart';
import 'package:vierordt/services/enlace/enlace.dart';
import 'package:vierordt/services/enlace/servidor_enlace.dart';
import 'package:vierordt/services/generation_coordinator.dart';
import 'package:vierordt/services/plantilla_jinja.dart';
import 'package:vierordt_llm/vierordt_llm.dart';

const _pregunta = 'Escribe en Python una función que diga si un número es primo. Solo el código.';

Future<void> main(List<String> a) async {
  final uso = a.isEmpty ? '' : a.first;
  try {
    if (uso == 'prueba' && a.length == 2) return await _prueba(a[1]);
    if (uso == 'pc' && a.length == 2) return await _pc(a[1]);
    if (uso == 'telefono' && a.length >= 3) {
      final d = await ClienteEnlace.emparejar(direccion: a[1], codigo: a[2], nombre: 'Prueba');
      stdout.writeln('Emparejado. Certificado del PC: ${d.huella!.substring(0, 16)}…');
      await _preguntar(d, a.length > 3 ? a[3] : _pregunta);
      return;
    }
    if (uso == 'servidor' && a.length >= 2) {
      final d = DestinoRemoto(nombre: 'servidor', url: Uri.parse(a[1]),
          token: Platform.environment['ANTICRISTO_CLAVE'] ?? '');
      await _preguntar(d, a.length > 2 ? a[2] : _pregunta);
      return;
    }
    stderr.writeln('Uso: prueba|pc <modelo.gguf> · telefono <dirección> <código> · servidor <https://…>');
    exitCode = 64;
  } catch (e) {
    stderr.writeln('Fallo: $e');
    exitCode = 1;
  }
}

Future<(LlamaModel, ServidorEnlace)> _abrir(String gguf, Directory carpeta, [InternetAddress? en]) async {
  final modelo = await LlamaModel.load(File(gguf).absolute.path, nCtx: 8192,
      nThreads: int.tryParse(Platform.environment['ANTICRISTO_THREADS'] ?? '') ?? hilosRecomendados());
  final nombre = p.basenameWithoutExtension(gguf);
  final plantilla = resolveTemplate(jinja: modelo.chatTemplate, name: nombre);
  if (plantilla == ChatTemplate.propia) {
    PlantillaJinja.activa = PlantillaJinja.compilar(modelo.chatTemplate);
  }
  final s = ServidorEnlace(
    carpeta: carpeta,
    ficha: () => {'modelo': nombre, 'plantilla': plantilla.name, 'ventana': modelo.nCtx,
        if (plantilla == ChatTemplate.propia) 'jinja': modelo.chatTemplate},
    motor: () async => (aviso: null, plantilla: plantilla, generar: (String t, GenerationOptions o) async* {
      yield* modelo.generate(t, sampling: _muestreo(o), stops: [...allStopSequences, ...o.stop]);
      o.usage
        ?..completionTokens = modelo.lastGeneratedTokens
        ..truncated = modelo.lastGeneratedTokens >= (o.maxTokens ?? 1024);
    }),
  );
  await s.abrir(puerto: en == null ? ServidorEnlace.puertoPorDefecto : 0, en: en);
  return (modelo, s);
}

LlamaSampling _muestreo(GenerationOptions o) => LlamaSampling(nPredict: o.maxTokens ?? 1024,
    temperature: o.temperature ?? 0.3, topP: o.topP ?? 0.95,
    repeatPenalty: o.repeatPenalty ?? 1.1, seed: o.seed ?? 0xC0FFEE);

Future<String> _preguntar(DestinoRemoto d, String pregunta, {bool callado = false}) async {
  final c = ClienteEnlace(d);
  final f = await c.ficha();
  final plantilla = f.plantilla ?? resolveTemplate(jinja: f.jinja, name: f.modelo);
  if (plantilla == ChatTemplate.propia) {
    PlantillaJinja.activa = PlantillaJinja.compilar(f.jinja, bos: f.bos, eos: f.eos);
  }
  if (!callado) stdout.writeln('Responde ${f.modelo} · formato ${plantilla.name} · ventana ${f.ventana ?? 'desconocida'}\n');
  final reloj = Stopwatch()..start();
  int? primero;
  final uso = GenerationUsage();
  final r = await c.completar(formatChat(plantilla, [TemplateTurn('user', pregunta)]),
      modelo: f.modelo, paradas: allStopSequences, corte: Completer<void>().future,
      opciones: GenerationOptions(maxTokens: 200, temperature: 0, seed: 1, usage: uso),
      alTrozo: (t) {
        primero ??= reloj.elapsedMilliseconds;
        if (!callado) stdout.write(t);
      });
  if (!callado) stdout.writeln();
  _medida(reloj, primero, uso.completionTokens);
  return r;
}

void _medida(Stopwatch reloj, int? primero, int? tokens) {
  final ms = reloj.elapsedMilliseconds, resto = ms - (primero ?? ms);
  stdout.writeln('[primer texto ${primero ?? '-'} ms · $tokens tokens'
      '${tokens == null || resto <= 0 ? '' : ' · ${(tokens / resto * 1000).toStringAsFixed(1)} por segundo'}]');
}

Future<void> _pc(String gguf) async {
  final carpeta = Directory(p.join(Platform.environment['HOME'] ?? '.', '.local/share/anticristo-enlace'));
  final (modelo, s) = await _abrir(gguf, carpeta);
  final dir = [
    for (final r in await NetworkInterface.list(type: InternetAddressType.IPv4))
      for (final d in r.addresses) if (!d.isLoopback && esDeCasa(d)) '${d.address}:${s.puerto}'
  ];
  stdout.writeln('Dirección: ${dir.join(' o ')}\nCódigo: ${s.emparejador.abrir()}'
      ' (sirve una vez, cinco minutos)\nCtrl+C para cerrar.');
  await ProcessSignal.sigint.watch().first;
  await s.cerrar();
  await modelo.dispose();
  exit(0);
}

Future<void> _prueba(String gguf) async {
  final carpeta = Directory.systemTemp.createTempSync('enlace');
  final (modelo, s) = await _abrir(gguf, carpeta, InternetAddress.loopbackIPv4);
  try {
    final plantilla = resolveTemplate(jinja: modelo.chatTemplate, name: p.basenameWithoutExtension(gguf));
    final prompt = formatChat(plantilla, const [TemplateTurn('user', _pregunta)]);
    const o = GenerationOptions(maxTokens: 200, temperature: 0, seed: 1);
    // Una vez antes, para que las dos medidas partan con el modelo ya en memoria.
    await modelo.generate(prompt, sampling: _muestreo(o), stops: allStopSequences).join();
    stdout.writeln('Sin enlace:');
    final reloj = Stopwatch()..start();
    int? primero;
    final b = StringBuffer();
    await for (final t in modelo.generate(prompt, sampling: _muestreo(o), stops: allStopSequences)) {
      primero ??= reloj.elapsedMilliseconds;
      b.write(t);
    }
    _medida(reloj, primero, modelo.lastGeneratedTokens);
    stdout.writeln('Con enlace:');
    final d = await ClienteEnlace.emparejar(direccion: '127.0.0.1:${s.puerto}',
        codigo: s.emparejador.abrir(), nombre: 'Prueba');
    final r = await _preguntar(d, _pregunta, callado: true);
    if (r != '$b') throw StateError('El texto no es el mismo:\n--- sin enlace\n$b\n--- con enlace\n$r');
    stdout.writeln('BIEN: el mismo texto por los dos caminos (${r.length} letras).');
  } finally {
    await s.cerrar();
    await modelo.dispose();
    carpeta.deleteSync(recursive: true);
  }
}
