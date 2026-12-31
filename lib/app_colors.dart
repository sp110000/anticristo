// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/app_colors.dart
//
// Interfaz monocroma. El único color es el del código, donde ayuda a leer.
import 'package:flutter/material.dart';

import 'services/code/colores_codigo.dart' show ClaseCodigo;

class AppColors {
  static bool oscuro = true;

  static Color _c(int claro, int oscuroHex) =>
      Color(oscuro ? oscuroHex : claro);

  // ── Fijos en los dos temas ────────────────────────────────────────────────
  static const black = Color(0xFF000000);
  static const white = Color(0xFFFFFFFF);
  static const robot = white;
  // Nombres conservados por compatibilidad con los widgets anteriores.
  static const orange = Color(0xFFE5E5E5);
  static const onOrange = black;
  static const sidebar = Color(0xFF0A0A0A);
  static const sidebarRaised = Color(0xFF171717);
  static const sidebarActive = Color(0xFF262626);
  static const onBlackMuted = Color(0xFFA3A3A3);
  static const onBlackText = Color(0xFFD4D4D4);

  // ── Según el tema ─────────────────────────────────────────────────────────
  static Color get bg => _c(0xFFFFFFFF, 0xFF111111);
  static Color get surface => _c(0xFFF6F7F9, 0xFF181818);
  static Color get surface2 => _c(0xFFFFFFFF, 0xFF202020);
  static Color get surfaceGrey => _c(0xFFF0F1F3, 0xFF262626);
  static Color get text => _c(0xFF0A0A0A, 0xFFD9D9D9);
  static Color get muted => _c(0xFF555960, 0xFFB1B1B1);
  static Color get placeholder => _c(0xFF666A72, 0xFF898989);
  static Color get line => _c(0xFFE6E8EB, 0xFF343434);
  static Color get lineStrong => _c(0xFFD6D3D1, 0xFF3D3D3D);

  static Color get teal => text;
  static Color get userBubble => surfaceGrey;
  static Color get textMuted => muted;
  static Color get divider => line;
  static Color get danger => _c(0xFFB42318, 0xFFFAFAFA);
  static Color get warning => _c(0xFFB45309, 0xFFCCCCCC);
  static Color get success => _c(0xFF15803D, 0xFFDDDDDD);

  // Fondos de aviso y de diferencias.
  static Color get fondoAviso => _c(0xFFFFF7ED, 0xFF222222);
  static Color get fondoAnadido => _c(0xFFE7F6EC, 0xFF323232);
  static Color get fondoQuitado => _c(0xFFFDECEA, 0xFF1C1C1C);

  /// El color de cada parte de un código. Se lee sobre el fondo del editor, el
  /// de un bloque del chat y los de las diferencias (`test/colores_codigo_test.dart`).
  static Color codigo(ClaseCodigo c) => switch (c) {
        ClaseCodigo.texto => text,
        ClaseCodigo.clave => _c(0xFF7A2FB8, 0xFFD4A5FA),
        ClaseCodigo.tipo => _c(0xFF00625A, 0xFF62D5C0),
        ClaseCodigo.funcion => _c(0xFF7D4B00, 0xFFF3CB78),
        ClaseCodigo.variable => _c(0xFF0B4F96, 0xFFA3CFFF),
        ClaseCodigo.propiedad => _c(0xFFA01F55, 0xFFF7A8C4),
        ClaseCodigo.constante => _c(0xFFA83A00, 0xFFFFAE78),
        ClaseCodigo.cadena => _c(0xFF24651A, 0xFFA2DB90),
        ClaseCodigo.comentario => _c(0xFF5C6067, 0xFFA3A3A3),
        ClaseCodigo.meta => _c(0xFF6E4C10, 0xFFDDBD94),
        ClaseCodigo.etiqueta => _c(0xFFAA211A, 0xFFFF9C93),
      };
}
