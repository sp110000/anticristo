// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/pedir_texto.dart
import 'package:flutter/material.dart';

import '../services/ruta_local.dart';

/// Diálogo de una línea. Devuelve `null` si se cancela o está vacío, salvo con [vacio].
Future<String?> pedirTexto(BuildContext context,
    {required String titulo,
    required String pista,
    required String boton,
    String inicial = '',
    bool vacio = false}) async {
  final c = TextEditingController(text: inicial);
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(titulo),
      content: TextField(
          controller: c,
          autofocus: true,
          autocorrect: false,
          decoration: InputDecoration(hintText: pista),
          onSubmitted: (v) => Navigator.pop(ctx, v)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text), child: Text(boton)),
      ],
    ),
  );
  final v = r?.trim();
  return v == null || v.isEmpty && !vacio ? null : v;
}

/// Usa el selector del sistema y, si no funciona en este equipo, pide la ruta.
Future<T?> elegirOEscribir<T>(BuildContext context,
    {required Future<T?> Function() selector,
    required Future<T?> Function(String ruta) porRuta,
    required String titulo,
    String boton = 'Abrir',
    String pista = '/home/usuario/proyecto'}) async {
  try {
    return await selector();
  } catch (_) {
    if (!rutasDisponibles || !context.mounted) rethrow;
    final ruta = await pedirTexto(context,
        titulo: titulo, pista: pista, boton: boton);
    return ruta == null ? null : porRuta(ruta);
  }
}
