// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/enlace/motor_con_remotos.dart
//
// El motor de este equipo y, además, los de otros. El resto de la app no nota la
// diferencia: un modelo remoto se carga, genera y se detiene como uno local.

import 'dart:async';
import 'dart:typed_data';

import '../chat_template.dart';
import '../generation_coordinator.dart';
import '../token_bus.dart';
import 'cliente_enlace.dart';
import 'enlace.dart';

class MotorConRemotos implements InferenceEngine, ConRemotos {
  final InferenceEngine local;
  MotorConRemotos(this.local);

  final _destinos = <String, ClienteEnlace>{};
  final _fichas = <String, FichaRemota>{};
  final _abiertos = <double, String>{};
  final _cortes = <double, Completer<void>>{};
  // Negativos: los del motor local son positivos.
  double _siguiente = -1;

  @override
  Future<FichaRemota> registrar(DestinoRemoto destino) async {
    final c = ClienteEnlace(destino);
    final f = await c.ficha();
    _destinos[destino.locator] = c;
    return _fichas[destino.locator] = f;
  }

  @override
  FichaRemota? fichaRemota(String? locator) => _fichas[locator];

  @override
  Future<double?> loadContext(String path,
      {required int nCtx, required int nThreads, required bool useMlock}) async {
    if (!DestinoRemoto.es(path)) {
      return local.loadContext(path, nCtx: nCtx, nThreads: nThreads, useMlock: useMlock);
    }
    final c = _destinos[path] ?? (throw StateError('Ese equipo no está emparejado.'));
    // Se pregunta cada vez: el otro equipo puede haber cambiado de modelo.
    _fichas[path] = await c.ficha();
    final id = _siguiente--;
    _abiertos[id] = path;
    return id;
  }

  @override
  Future<double?> loadContextFromBytes(Uint8List bytes,
          {required int nCtx, required int nThreads}) =>
      local.loadContextFromBytes(bytes, nCtx: nCtx, nThreads: nThreads);

  @override
  Future<String?> readChatTemplate(String path) async =>
      DestinoRemoto.es(path) ? _fichas[path]?.jinja : await local.readChatTemplate(path);

  @override
  Future<void> releaseContext(double contextId) async {
    if (contextId >= 0) return local.releaseContext(contextId);
    await stop(contextId);
    _abiertos.remove(contextId);
  }

  @override
  Future<String?> complete(double contextId, String prompt,
      {void Function(String token)? onToken, GenerationOptions? options}) async {
    if (contextId >= 0) {
      return local.complete(contextId, prompt, onToken: onToken, options: options);
    }
    final donde = _abiertos[contextId] ?? (throw StateError('Contexto $contextId no cargado.'));
    if (_cortes.containsKey(contextId)) throw Exception('Context is busy');
    final corte = _cortes[contextId] = Completer<void>();
    try {
      return await _destinos[donde]!.completar(prompt, modelo: _fichas[donde]!.modelo,
          paradas: allStopSequences, opciones: options, alTrozo: onToken, corte: corte.future);
    } finally {
      _cortes.remove(contextId);
    }
  }

  @override
  Future<void> stop(double contextId) async {
    if (contextId >= 0) return local.stop(contextId);
    final c = _cortes[contextId];
    if (c != null && !c.isCompleted) c.complete();
  }

  @override
  TokenBusStats get tokenBusStats => local.tokenBusStats;
}
