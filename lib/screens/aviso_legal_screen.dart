// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/aviso_legal_screen.dart
//
// Aviso legal: titularidad, licencia propietaria, privacidad y límites del
// contenido generado. Resume LICENSE; el texto completo va con el código.

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_version.dart';

class AvisoLegalScreen extends StatelessWidget {
  const AvisoLegalScreen({super.key});

  static const _secciones = <(String, String)>[
    (
      'Titularidad',
      'Anticristo, su código, su diseño y sus logotipos son propiedad de '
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
      'Anticristo funciona en tu dispositivo. Tus documentos, conversaciones y '
          'modelos no se envían a ningún servidor y la aplicación no tiene '
          'telemetría. La única conexión es la descarga de los modelos que '
          'elijas.'
    ),
    (
      'Finalidad prevista',
      'Anticristo es una herramienta de inteligencia artificial de uso general '
          'que se ejecuta en tu dispositivo. No es un producto sanitario: no '
          'diagnostica, no indica tratamientos y no sustituye el criterio de '
          'un profesional (médico, legal, financiero ni de otro tipo). Las '
          'aplicaciones que la usen como infraestructura responden de su '
          'propio uso.'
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
      'Los modelos del catálogo no forman parte de Anticristo: se descargan de '
          'Hugging Face y cada uno se rige por la licencia publicada en su '
          'página. Revísala si vas a usarlo con fines comerciales.'
    ),
    (
      'Componentes de terceros',
      'Anticristo incluye software libre (llama.cpp, wllama, pdf.js, '
          'tesseract.js, Flutter y otros) bajo sus propias licencias, que se '
          'listan completas en «Licencias de terceros».'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: const Text('Aviso legal')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Anticristo v$kAppVersion',
              style: TextStyle(
                  color: AppColors.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text(
              '© 2026 Santiago Polo Ballesteros. Todos los derechos reservados.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          const SizedBox(height: 16),
          for (final (titulo, texto) in _secciones) ...[
            Text(titulo,
                style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(texto,
                style: const TextStyle(
                    color: AppColors.textMuted, fontSize: 13, height: 1.5)),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}
