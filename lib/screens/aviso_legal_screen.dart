// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/aviso_legal_screen.dart
//
// Aviso legal: titularidad, licencia propietaria, privacidad y límites del
// contenido generado. Resume LICENSE; el texto completo va con el código.

import 'package:flutter/material.dart';

import '../app_version.dart';
import '../widgets/panel.dart';

class AvisoLegalScreen extends StatelessWidget {
  const AvisoLegalScreen({super.key});

  static const _secciones = <(String, String)>[
    (
      'Titularidad',
      'LILI, su código, su diseño y sus logotipos son propiedad de '
          'Santiago Polo Ballesteros y están protegidos por la Ley 23 de 1982, '
          'la Decisión Andina 351 de 1993 y los tratados internacionales sobre '
          'derecho de autor. Todos los derechos reservados.'
    ),
    (
      'Licencia de uso',
      'Puedes usar la aplicación tal como se distribuye en sus canales '
          'oficiales. No está permitido copiarla, modificarla, redistribuirla, '
          'venderla ni aplicarle ingeniería inversa sin autorización escrita '
          'del titular. Que el código haya estado visible en un repositorio '
          'público no concede ningún permiso.'
    ),
    (
      'Privacidad',
      'LILI funciona en tu dispositivo. Tus documentos, conversaciones y '
          'modelos no se envían a ningún servidor y la aplicación no tiene '
          'telemetría. Las conversaciones se guardan cifradas. LILI solo se '
          'conecta para descargar los modelos que elijas y para las búsquedas '
          'en internet que apruebes.'
    ),
    (
      'Contenido generado por IA',
      'Las respuestas las genera un modelo de lenguaje que tú eliges y pueden '
          'ser incorrectas o incompletas. No constituyen asesoría profesional '
          '(médica, legal, financiera ni de otro tipo): verifícalas antes de '
          'usarlas. La aplicación se ofrece «tal cual», sin garantías.'
    ),
    (
      'Modelos de terceros',
      'Los modelos del catálogo no forman parte de LILI: se descargan de '
          'Hugging Face y cada uno se rige por la licencia publicada en su '
          'página. Revísala si vas a usarlo con fines comerciales.'
    ),
    (
      'Componentes de terceros',
      'LILI incluye software libre (llama.cpp, wllama, pdf.js, '
          'tesseract.js, Flutter y otros) bajo sus propias licencias, que se '
          'listan completas en «Licencias de terceros».'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return PaginaPanel(
      titulo: 'Aviso legal',
      texto: 'LILI v$kAppVersion · © 2026 Santiago Polo Ballesteros. Todos los derechos reservados.',
      children: [
        for (final (titulo, texto) in _secciones) ...[
          Text(titulo, style: semiNegrita.copyWith(fontSize: 17, letterSpacing: -.3)),
          const SizedBox(height: 6),
          TextoPanel(texto),
          const SizedBox(height: 26),
        ],
      ],
    );
  }
}
