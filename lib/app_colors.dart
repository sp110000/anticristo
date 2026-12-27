// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/app_colors.dart
//
// Paleta de Intelligence: el naranja #FF6A13 de historiasclinicas.net sobre
// neutros, en claro y en oscuro. Lo que cambia con el tema es un getter que
// mira [oscuro]; quien lo cambia es `TemaApp` (services/tema_app.dart), que
// además repinta la app. Los nombres antiguos (teal, surface…) se conservan.
import 'package:flutter/material.dart';

class AppColors {
  static bool oscuro = false;

  static Color _c(int claro, int oscuroHex) =>
      Color(oscuro ? oscuroHex : claro);

  // ── Fijos en los dos temas ────────────────────────────────────────────────
  static const black = Color(0xFF000000);
  static const white = Color(0xFFFFFFFF);
  static const orange = Color(0xFFFF6A13);

  /// Texto sobre los botones naranjas (blanco, por decisión de diseño).
  static const onOrange = white;
  static const sidebar = Color(0xFF0A0A0A);
  static const sidebarRaised = Color(0xFF171717);
  static const sidebarActive = Color(0xFF262626);
  static const onBlackMuted = Color(0xFFA3A3A3);
  static const onBlackText = Color(0xFFD4D4D4);

  // ── Según el tema ─────────────────────────────────────────────────────────
  static Color get bg => _c(0xFFFFFFFF, 0xFF131416);
  static Color get surface => _c(0xFFF6F7F9, 0xFF1C1E21);
  static Color get surface2 => _c(0xFFFFFFFF, 0xFF222428);
  static Color get surfaceGrey => _c(0xFFF0F1F3, 0xFF292B30);
  static Color get text => _c(0xFF0A0A0A, 0xFFF2F2F2);
  static Color get muted => _c(0xFF555960, 0xFFB5BAC3);
  static Color get placeholder => _c(0xFF666A72, 0xFFA3A8B2);
  static Color get line => _c(0xFFE6E8EB, 0xFF34373C);
  static Color get lineStrong => _c(0xFFD6D3D1, 0xFF3D3D3D);

  /// El naranja como TEXTO: el de la marca no llega al contraste mínimo
  /// (4,5:1) sobre blanco; este es el mismo tono, más oscuro.
  static Color get teal => _c(0xFFC24700, 0xFFFF8A45);
  static Color get userBubble => surfaceGrey;
  static Color get textMuted => muted;
  static Color get divider => line;
  static Color get danger => _c(0xFFB42318, 0xFFFF8A80);
  static Color get warning => _c(0xFFB45309, 0xFFFBBF24);
  static Color get success => _c(0xFF15803D, 0xFF4ADE80);

  // Fondos de aviso y de diferencias.
  static Color get fondoAviso => _c(0xFFFFF7ED, 0xFF2A1D12);
  static Color get fondoAnadido => _c(0xFFE7F6EC, 0xFF12301D);
  static Color get fondoQuitado => _c(0xFFFDECEA, 0xFF3A1A18);
}
