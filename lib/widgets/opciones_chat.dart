// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/opciones_chat.dart
//
// Lo que se puede hacer con un chat: favorito, nombre y eliminarlo. Es lo mismo
// desde el menú lateral, la búsqueda y el propio chat.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_colors.dart';
import '../app_state.dart';
import '../models/conversation.dart';

/// Pregunta y elimina [chat]. `true` si ya no existe.
Future<bool> eliminarChat(BuildContext context, Conversation chat) async {
  final state = context.read<AppState>();
  final avisos = ScaffoldMessenger.maybeOf(context);
  final si = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('¿Eliminar este chat?'),
      content: Text(
          'Se borrará «${chat.title}» de este dispositivo, con todos sus mensajes. No se puede deshacer.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar')),
      ],
    ),
  );
  if (si != true) return false;
  try {
    await state.deleteConversation(chat.id);
    return true;
  } catch (e) {
    avisos?.showSnackBar(
        SnackBar(content: Text('No se pudo eliminar (${e.runtimeType}).')));
    return false;
  }
}

/// Las opciones de [chat]. [alEliminar] se llama cuando ya se ha borrado.
Future<void> opcionesChat(BuildContext context, Conversation chat,
    {VoidCallback? alEliminar}) async {
  final state = context.read<AppState>();
  final favorito = state.isFavorite(chat.id);
  final que = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: Icon(
              favorito ? Icons.star_rounded : Icons.star_border_rounded,
              color: AppColors.teal),
          title: Text(favorito ? 'Quitar de favoritos' : 'Marcar como favorito',
              style: TextStyle(color: AppColors.text)),
          onTap: () => Navigator.pop(ctx, 'favorito'),
        ),
        ListTile(
          leading: Icon(Icons.edit_rounded, color: AppColors.teal),
          title: Text('Renombrar', style: TextStyle(color: AppColors.text)),
          onTap: () => Navigator.pop(ctx, 'nombre'),
        ),
        ListTile(
          leading: Icon(Icons.delete_outline_rounded, color: AppColors.danger),
          title: Text('Eliminar', style: TextStyle(color: AppColors.danger)),
          onTap: () => Navigator.pop(ctx, 'eliminar'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (!context.mounted) return;
  switch (que) {
    case 'favorito':
      await state.toggleFavorite(chat.id);
    case 'nombre':
      await _renombrar(context, state, chat);
    case 'eliminar':
      if (await eliminarChat(context, chat)) alEliminar?.call();
  }
}

Future<void> _renombrar(
    BuildContext context, AppState state, Conversation chat) async {
  final texto = TextEditingController(text: chat.title);
  final nombre = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surface2,
      title: Text('Renombrar conversación',
          style: TextStyle(color: AppColors.text)),
      content: TextField(
        controller: texto,
        autofocus: true,
        style: TextStyle(color: AppColors.text),
        onSubmitted: (t) => Navigator.pop(ctx, t),
        decoration: InputDecoration(
          hintText: 'Nuevo nombre',
          hintStyle: TextStyle(color: AppColors.textMuted),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text('Cancelar', style: TextStyle(color: AppColors.textMuted)),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, texto.text),
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
  // El diálogo todavía se está cerrando y usa el controlador.
  WidgetsBinding.instance.addPostFrameCallback(
      (_) => Future.delayed(const Duration(milliseconds: 400), texto.dispose));
  if (nombre != null) await state.renameConversation(chat.id, nombre);
}
