// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/vierordt_logo.dart
//
// Logotipo de Vierordt: el diablo rojo con tridente sobre fondo negro
// (assets/logo.png, el mismo de los iconos de instalación). Copia en
// sp110000/historiasclinicas_net (lib/core/vierordt/logo_vierordt.dart):
// si cambias la imagen, cámbiala en los dos.

import 'package:flutter/material.dart';

class VierordtLogo extends StatelessWidget {
  const VierordtLogo({super.key, this.size = 32, this.animate = false});

  final double size;

  /// Se conserva por compatibilidad: el logo nuevo es una imagen fija.
  final bool animate;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Vierordt',
      image: true,
      child: Image.asset(
        'assets/logo.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      ),
    );
  }
}
