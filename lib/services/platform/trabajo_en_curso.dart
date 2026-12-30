// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/platform/trabajo_en_curso.dart
//
// Una tarea de Code o la descarga de un modelo dura minutos: en el teléfono hay
// que poder salir de la app sin perderla. La parte nativa es
// `TrabajoService.kt`; fuera de Android no hace nada (escritorio y web siguen
// trabajando solos; iOS no lo permite).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';

import '../model_manager.dart';
import '../uso_modelo.dart';

class TrabajoEnCurso {
  static final TrabajoEnCurso instance = TrabajoEnCurso._();
  TrabajoEnCurso._();

  static const _canal = MethodChannel('anticristo/trabajo');
  final _log = Logger('TrabajoEnCurso');

  String? _que;

  /// Hay un servicio que mantiene viva la app: no hace falta soltar el modelo al
  /// pasar a segundo plano.
  bool get activo => _que != null;

  /// Qué contar en el aviso, o `null` si no hay nada que mantener vivo. Sin
  /// datos de la persona: el aviso se ve con el teléfono bloqueado.
  static String? motivo(UsuarioModelo? titular, ModelState estado) => switch (titular) {
        UsuarioModelo.code => 'Intelligence Code está trabajando',
        UsuarioModelo.chat => 'Escribiendo la respuesta',
        UsuarioModelo.otro => 'Respondiendo a otro programa',
        UsuarioModelo.imagenes => 'Creando una imagen',
        null => estado == ModelState.downloading ? 'Descargando el modelo' : null,
      };

  void vigilar(ModelManager modelos) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    void revisar() =>
        cambiar(motivo(modelos.uso.titular, modelos.getState(ModelId.general)));
    modelos.uso.alCambiar = (_) => revisar();
    modelos.addListener(revisar);
  }

  @visibleForTesting
  void cambiar(String? que) {
    if (que == _que) return;
    _que = que;
    unawaited(_avisar(que));
  }

  Future<void> _avisar(String? que) async {
    try {
      if (que != null) {
        await _canal.invokeMethod<void>('empezar', {
          'texto': que,
          // El permiso de avisos, solo cuando la espera es larga.
          'pedir': que != motivo(UsuarioModelo.chat, ModelState.ready),
        });
      } else {
        final delante =
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
        await _canal.invokeMethod<void>('terminar',
            {'fin': delante ? null : 'Ha terminado. Toca para ver el resultado.'});
      }
    } on PlatformException catch (e) {
      // Sin servicio la tarea funciona como antes: solo con la app delante.
      _log.warning('Sin trabajo en segundo plano: ${e.message}');
      if (_que == que) _que = null;
    } on MissingPluginException {
      _que = null;
    }
  }
}
