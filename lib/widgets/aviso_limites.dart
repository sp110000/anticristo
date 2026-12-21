// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/aviso_limites.dart
//
// Aviso PERSISTENTE de límites, siempre visible bajo el campo de escritura del
// chat. Resume la finalidad prevista (docs/20-finalidad-prevista.md): IA de
// propósito general que puede equivocarse, no diagnostica ni sustituye el
// criterio profesional. Al tocarlo se abre el aviso legal completo.
import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../screens/aviso_legal_screen.dart';

class AvisoLimites extends StatelessWidget {
  const AvisoLimites({super.key});

  static const texto = 'IA de uso general: puede equivocarse. No diagnostica '
      'ni sustituye el criterio de un profesional.';

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$texto Abrir aviso legal.',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const AvisoLegalScreen())),
        child: const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            texto,
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
        ),
      ),
    );
  }
}
