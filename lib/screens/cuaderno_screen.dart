// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/cuaderno_screen.dart
//
// Un cuaderno: sus fuentes, preguntar sobre ellas y las guías de estudio.

import 'package:flutter/material.dart';

import '../widgets/movimiento.dart';
import 'package:provider/provider.dart';

import '../app_colors.dart';
import '../app_state.dart';
import '../models/cuaderno.dart';
import '../services/documentos/guias.dart';
import '../widgets/icono_documento.dart';
import '../widgets/pedir_texto.dart';
import 'chat_screen.dart';
import 'documento_screen.dart';

class CuadernoScreen extends StatelessWidget {
  final String id;
  const CuadernoScreen({super.key, required this.id});

  Future<void> _abrirChat(BuildContext context, {Guia? guia}) async {
    final state = context.read<AppState>();
    final conv = await state.newConversation(cuaderno: id);
    if (!context.mounted) return;
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => ChatScreen(conversationId: conv.id, guia: guia)));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final c = state.cuaderno(id);
    if (c == null) return const Scaffold(body: SizedBox.shrink());
    final docs =
        state.documents.where((d) => c.fuentes.containsKey(d.id)).toList();
    final listo = c.activas.isNotEmpty;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        centerTitle: true, title: const Text('Cuaderno'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Más opciones',
            onSelected: (v) => _menu(context, state, c, v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'nombre', child: Text('Cambiar el nombre')),
              PopupMenuItem(value: 'borrar', child: Text('Borrar el cuaderno')),
            ],
          ),
        ],
      ),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760),
        child: Entrada(child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
        const SizedBox(height: 14),
        Row(children: [
          const Icon(Icons.folder_outlined, size: 34),
          const SizedBox(width: 12),
          Expanded(child: Text(c.nombre, style: const TextStyle(
            fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -.8))),
        ]),
        const SizedBox(height: 14),
          Row(children: [
            Expanded(
                child: Text(
                    docs.isEmpty
                        ? 'Fuentes'
                        : 'Fuentes · ${c.activas.length} de ${docs.length} en uso',
                    style: const TextStyle(fontWeight: FontWeight.w600))),
            TextButton.icon(
                onPressed: state.isImportingDocument
                    ? null
                    : () => anadirFuentes(context, c),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Añadir')),
          ]),
          if (state.isImportingDocument)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(state.importStatus,
                        style: TextStyle(color: AppColors.textMuted)),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(value: state.importProgress),
                  ]),
            ),
          if (docs.isEmpty && !state.isImportingDocument)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                  'Añade PDF, documentos, hojas de cálculo, presentaciones, libros, imágenes o '
                  'texto. Las respuestas saldrán solo de lo que pongas aquí.',
                  style: TextStyle(color: AppColors.textMuted)),
            ),
          for (final d in docs)
            Row(children: [
              Expanded(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(iconoDocumento(d.name),
                      color: c.fuentes[d.id]!
                          ? AppColors.teal
                          : AppColors.textMuted),
                  title: Text(d.name,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => DocumentoScreen(documentId: d.id))),
                ),
              ),
              IconButton(
                  tooltip: 'Quitar del cuaderno',
                  onPressed: () => state.ponerFuente(id, d.id, null),
                  icon: Icon(Icons.remove_circle_outline_rounded,
                      color: AppColors.textMuted)),
              Switch(
                  value: c.fuentes[d.id]!,
                  onChanged: (v) => state.ponerFuente(id, d.id, v)),
            ]),
        const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: listo ? () => _abrirChat(context) : null,
            icon: const Icon(Icons.forum_outlined),
            label: const Text('Preguntar a estas fuentes'),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final g in Guia.values)
              ActionChip(
                  label: Text(g.nombre),
                  onPressed:
                      listo ? () => _abrirChat(context, guia: g) : null),
          ]),
          const SizedBox(height: 20),
        ],
      )))),
    );
  }

  Future<void> _menu(
      BuildContext context, AppState state, Cuaderno c, String v) async {
    if (v == 'nombre') {
      final n = await pedirTexto(context,
          titulo: 'Nombre del cuaderno',
          pista: 'Historia de la isla',
          boton: 'Guardar',
          inicial: c.nombre);
      if (n != null) await state.renombrarCuaderno(id, n);
      return;
    }
    final si = await showDialog<bool>(
        context: context,
        builder: (x) => AlertDialog(
              title: Text('¿Borrar «${c.nombre}»?'),
              content: const Text(
                  'Sus documentos y conversaciones se conservan en la app.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(x),
                    child: const Text('Cancelar')),
                FilledButton(
                    onPressed: () => Navigator.pop(x, true),
                    child: const Text('Borrar')),
              ],
            ));
    if (si != true || !context.mounted) return;
    Navigator.pop(context);
    await state.borrarCuaderno(id);
  }
}

/// Archivos nuevos o documentos que ya están en la app.
Future<void> anadirFuentes(BuildContext context, Cuaderno c) async {
  final state = context.read<AppState>();
  final mensajes = ScaffoldMessenger.of(context);
  void aviso(String m) => mensajes.showSnackBar(
      SnackBar(content: Text(m), duration: const Duration(seconds: 8)));
  final otros =
      state.documents.where((d) => !c.fuentes.containsKey(d.id)).toList();
  if (otros.isEmpty) {
    return state.pickAndProcessDocument(onError: aviso, cuaderno: c.id);
  }
  final elegidos = <String>{};
  final r = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.bg,
    builder: (ctx) => SafeArea(
      child: StatefulBuilder(
        builder: (ctx, poner) => ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .75),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
                leading: const Icon(Icons.upload_file_rounded),
                title: const Text('Archivos de este dispositivo'),
                onTap: () => Navigator.pop(ctx, 'nuevo')),
            const Divider(height: 1),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final d in otros)
                  CheckboxListTile(
                      value: elegidos.contains(d.id),
                      title: Text(d.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      onChanged: (v) => poner(() =>
                          v! ? elegidos.add(d.id) : elegidos.remove(d.id))),
              ]),
            ),
            Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(
                    onPressed: elegidos.isEmpty
                        ? null
                        : () => Navigator.pop(ctx, 'listo'),
                    child: const Text('Añadir los marcados'))),
          ]),
        ),
      ),
    ),
  );
  if (r == 'nuevo') {
    await state.pickAndProcessDocument(onError: aviso, cuaderno: c.id);
  } else if (r == 'listo') {
    for (final d in elegidos) {
      await state.ponerFuente(c.id, d, true);
    }
  }
}
