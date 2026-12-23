// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/biblioteca/ajustes_motor.dart
//
// Ajustes del motor elegidos por la persona. Cero o `null` = automático.

import 'dart:convert';

import '../catalog/catalog_persistence.dart';

class AjustesMotor {
  /// Hilos de CPU (0 = automático).
  final int hilos;

  /// Contexto en tokens (0 = según la memoria del equipo).
  final int contexto;

  /// Temperatura del chat y de Code (`null` = la de cada uno).
  final double? temperatura;
  const AjustesMotor({this.hilos = 0, this.contexto = 0, this.temperatura});

  static const _fichero = 'motor_ajustes.json';

  static Future<AjustesMotor> cargar() async {
    try {
      final j = jsonDecode(await readCatalogFile(_fichero) ?? '{}') as Map;
      return AjustesMotor(
        hilos: ((j['hilos'] as num?)?.toInt() ?? 0).clamp(0, 64),
        contexto: ((j['contexto'] as num?)?.toInt() ?? 0).clamp(0, 131072),
        temperatura: (j['temperatura'] as num?)?.toDouble().clamp(0.0, 1.5),
      );
    } catch (_) {
      return const AjustesMotor();
    }
  }

  Future<void> guardar() => writeCatalogFile(
      _fichero,
      jsonEncode({
        'hilos': hilos,
        'contexto': contexto,
        'temperatura': temperatura,
      }));
}
