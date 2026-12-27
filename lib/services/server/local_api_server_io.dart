// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/server/local_api_server_io.dart
//
// Servidor LOCAL compatible con la API de OpenAI (escritorio), para usar el
// modelo cargado en Vierordt desde VS Code (Continue, Cline…) u otras
// herramientas. Desactivado por defecto; se activa en Ajustes.
//
// Las protecciones y los endpoints están en `servidor_openai.dart`.

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

import '../catalog/catalog_persistence.dart';
import '../chat_template.dart';
import '../generation_coordinator.dart';
import '../model_manager.dart';
import '../uso_modelo.dart';
import 'servidor_openai.dart';

class LocalApiServer {
  LocalApiServer._();
  static final LocalApiServer instance = LocalApiServer._();
  static final _log = Logger('LocalApiServer');

  static const int puertoPorDefecto = 8765;
  static const _kActivo = 'api_local_activa';
  static const _kToken = 'api_local_token';

  late final _servidor = ServidorOpenAi(token: () => _token, motor: motor);
  String _token = '';
  String? ultimoError;

  /// Solo en escritorio nativo.
  bool get supported =>
      Platform.isLinux || Platform.isWindows || Platform.isMacOS;
  bool get running => _servidor.puerto != null;
  int get port => _servidor.puerto ?? puertoPorDefecto;
  String get token => _token;
  String get baseUrl => 'http://127.0.0.1:$port/v1';

  /// Lee el ajuste guardado y arranca si estaba activo.
  Future<void> init() async {
    if (!supported) return;
    _token = await readCatalogFile(_kToken) ?? '';
    if (_token.isEmpty) await regenerarToken();
    if (await readCatalogFile(_kActivo) == '1') await start();
  }

  Future<void> regenerarToken() async {
    final r = Random.secure();
    _token =
        'vierordt-${List.generate(24, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
    await writeCatalogFile(_kToken, _token);
  }

  Future<void> setEnabled(bool activo) async {
    await writeCatalogFile(_kActivo, activo ? '1' : '0');
    if (activo) {
      await start();
    } else {
      await stop();
    }
  }

  Future<void> start({int? puerto}) async {
    if (running || !supported) return;
    try {
      await _servidor.abrir(puerto ?? puertoPorDefecto);
      ultimoError = null;
      _log.info('[API] escuchando en $baseUrl');
    } catch (e) {
      ultimoError =
          'No se pudo abrir el puerto ${puerto ?? puertoPorDefecto}: $e';
      _log.warning('[API] $ultimoError');
    }
  }

  Future<void> stop() => _servidor.cerrar();

  /// Sustituye al modelo en las pruebas.
  @visibleForTesting
  Stream<String> Function(String prompt, GenerationOptions opciones)? generador;

  /// Con qué responde la app ahora mismo.
  Future<Motor> motor() async {
    if (generador case final g?) {
      return (aviso: null, plantilla: ChatTemplate.chatml, generar: g);
    }
    final m = ModelManager.instance;
    final ocupado = m.uso.impedimento(null);
    final ctx = ocupado == null ? await m.getContext(ModelId.general) : null;
    return (
      aviso: ocupado ??
          (ctx == null ? 'No hay ningún modelo cargado en Intelligence.' : null),
      plantilla: m.activeTemplate,
      generar: (String p, GenerationOptions o) async* {
        if (!m.uso.ocupar(UsuarioModelo.otro)) throw StateError(m.uso.impedimento(null)!);
        try {
          yield* m.generateStream(
              contextId: ctx, prompt: p, options: o, usuario: UsuarioModelo.otro);
        } finally {
          m.uso.liberar(UsuarioModelo.otro);
        }
      },
    );
  }
}
