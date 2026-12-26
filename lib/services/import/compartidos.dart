// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/import/compartidos.dart
//
// Archivos que otra app comparte con Intelligence (Android: «Compartir»). La
// parte nativa está en `MainActivity.kt`; en el resto no llega nada.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'document_importer.dart';

const _canal = MethodChannel('anticristo/compartir');

/// Llama a [alLlegar] con lo compartido: al abrir la app y cada vez que llega
/// algo con ella abierta.
Future<void> escucharCompartidos(
    void Function(List<ArchivoElegido>) alLlegar) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  Future<void> recoger() async {
    final l = await _canal.invokeListMethod<Map>('recoger') ?? const [];
    if (l.isEmpty) return;
    alLlegar([
      for (final m in l)
        ArchivoElegido(m['nombre'] as String, (m['bytes'] as num).toInt(),
            () async {
          final b = await _canal.invokeMethod<Uint8List>('leer', m['ruta']);
          return b!;
        })
    ]);
  }

  _canal.setMethodCallHandler((c) async {
    if (c.method == 'nuevo') await recoger();
  });
  await recoger();
}
