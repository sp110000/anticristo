// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/elegir_fuentes.dart
//
// Con qué fuentes responde la conversación, encima del cuadro de texto.

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_state.dart';

class ElegirFuentes extends StatelessWidget {
  final AppState state;
  final String conversationId;

  /// Leer por pasos antes de responder.
  final bool aFondo;
  final ValueChanged<bool> alCambiar;
  const ElegirFuentes(
      {super.key,
      required this.state,
      required this.conversationId,
      required this.aFondo,
      required this.alCambiar});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          if (state.documents.isEmpty) return const SizedBox.shrink();
          final conv = state.conversations
              .where((c) => c.id == conversationId)
              .firstOrNull;
          final c = state.cuaderno(conv?.cuadernoId);
          return Container(
            color: AppColors.surface,
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Wrap(spacing: 8, children: [
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.library_books_outlined, size: 16),
                label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Text(
                        c == null
                            ? 'Todas las fuentes'
                            : '${c.nombre} · ${c.activas.length}',
                        overflow: TextOverflow.ellipsis)),
                onPressed: state.isLoading || conv == null
                    ? null
                    : () => _elegir(context, conv.cuadernoId),
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                tooltip: 'Busca y lee por pasos antes de responder. Tarda más',
                label: const Text('Leer a fondo'),
                selected: aFondo,
                onSelected: state.isLoading ? null : alCambiar,
              ),
            ]),
          );
        },
      );

  Future<void> _elegir(BuildContext context, String? actual) async {
    final r = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.bg,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          for (final (id, nombre, detalle) in [
            ('', 'Todas las fuentes', '${state.documents.length} documentos'),
            for (final c in state.cuadernos)
              (c.id, c.nombre, 'Solo sus ${c.activas.length} fuentes en uso'),
          ])
            ListTile(
              leading: Icon((actual ?? '') == id
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded),
              title: Text(nombre),
              subtitle: Text(detalle),
              onTap: () => Navigator.pop(ctx, id),
            ),
          if (state.cuadernos.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Text(
                  'En Fuentes puedes crear cuadernos para agrupar documentos '
                  'por tema.',
                  style: TextStyle(color: AppColors.textMuted)),
            ),
        ]),
      ),
    );
    if (r != null) {
      await state.usarCuaderno(conversationId, r.isEmpty ? null : r);
    }
  }
}
