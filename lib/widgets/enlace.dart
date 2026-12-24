// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/enlace.dart
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/platform/descargas.dart';

/// Enseña la dirección entera antes de salir de la app: el enlace puede haberlo
/// escrito el modelo, y su texto no dice adónde lleva.
Future<void> mostrarEnlace(BuildContext context, String? url) async {
  final u = Uri.tryParse(url ?? '');
  if (u == null || !const {'http', 'https'}.contains(u.scheme)) return;
  await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
            title: Text(u.host),
            content: SelectableText('$u'),
            actions: [
              TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: '$u'));
                    Navigator.pop(c);
                  },
                  child: const Text('Copiar')),
              if (kIsWeb)
                FilledButton(
                    onPressed: () {
                      abrirDescarga('$u');
                      Navigator.pop(c);
                    },
                    child: const Text('Abrir')),
            ],
          ));
}
