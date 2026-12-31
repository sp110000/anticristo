// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/source_citations.dart
import 'package:flutter/material.dart';
import 'icono_lili.dart';
import '../app_colors.dart';
import '../models/message.dart';
import '../models/source_citation.dart';
import '../screens/documento_screen.dart';
import '../services/database_service.dart';

/// Muestra, de forma plegable, las fuentes que respaldan una respuesta del
/// asistente: documento, fragmento e identificador del chunk, con opción de
/// expandir el texto fuente completo.
///
/// La cabecera usa los nombres de documento que ya viajan en memoria
/// (`ChatMessage.sources`); el detalle por fragmento se carga de forma diferida
/// (al expandir) desde la información existente (auditoría + `knowledge_chunks`).
class SourceCitations extends StatefulWidget {
  final ChatMessage message;
  const SourceCitations({super.key, required this.message});

  @override
  State<SourceCitations> createState() => _SourceCitationsState();
}

class _SourceCitationsState extends State<SourceCitations> {
  bool _expanded = false;
  Future<List<SourceCitation>>? _future;

  @override
  void didUpdateWidget(SourceCitations oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.id != widget.message.id) {
      _future = null;
      _expanded = false;
    }
  }

  void _toggle() {
    setState(() {
      _expanded = !_expanded;
      // Se reutiliza la consulta de la etiqueta.
      _future ??=
          DatabaseService.instance.getMessageCitations(widget.message.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final docs = widget.message.sources ?? const <String>[];
    return Padding(
      padding: const EdgeInsets.only(top: 4, left: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FutureBuilder<List<SourceCitation>>(
              future: _future ??= DatabaseService.instance
                  .getMessageCitations(widget.message.id),
              builder: (ctx, snapshot) {
                final citas = snapshot.data ?? const <SourceCitation>[];
                final c =
                    citas.where((x) => x.documentId.isNotEmpty).firstOrNull;
                final lugar = c?.ubicacion?.split(' · ').first;
                return Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.teal,
                              side: BorderSide(color: AppColors.teal),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(9))),
                          onPressed:
                              c == null ? _toggle : () => abrirCita(ctx, c),
                          icon: const IconoLili(Icons.description_outlined,
                              size: 17),
                          label: Text(
                              c == null
                                  ? 'Fuentes: ${docs.join(', ')}'
                                  : '${c.documentName}${lugar == null ? '' : ' · $lugar'} ↗',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)),
                      if (c != null)
                        IconButton(
                            tooltip: 'Detalles de las fuentes',
                            onPressed: _toggle,
                            icon: IconoLili(
                                _expanded
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 18))
                    ]);
              }),
          if (_expanded)
            ConstrainedBox(
              constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.78),
              child: _buildDetails(docs),
            ),
        ],
      ),
    );
  }

  Widget _buildDetails(List<String> docsFallback) {
    return FutureBuilder<List<SourceCitation>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Padding(
            padding: const EdgeInsets.all(8),
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: AppColors.teal),
            ),
          );
        }

        final citations = snapshot.data ?? const <SourceCitation>[];
        if (citations.isEmpty) {
          // Degradación elegante: sin detalle de fragmento (auditoría aún no
          // escrita o fragmentos borrados) mostramos al menos los documentos.
          if (docsFallback.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 4),
            child: Text(
              'Documentos: ${docsFallback.join(', ')}',
              style: TextStyle(color: AppColors.textMuted, fontSize: 10),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: citations.map(_buildCitationCard).toList(),
        );
      },
    );
  }

  Widget _buildCitationCard(SourceCitation c) {
    final shortId =
        c.chunkId.length > 8 ? c.chunkId.substring(0, 8) : c.chunkId;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.divider),
      ),
      child: Theme(
        // Oculta las líneas divisorias por defecto del ExpansionTile.
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 10),
          childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          iconColor: AppColors.teal,
          collapsedIconColor: AppColors.textMuted,
          title: Text(
            '${c.numero == null ? '' : '${c.numero}. '}${c.documentName}',
            style: TextStyle(
                color: AppColors.text,
                fontSize: 12,
                fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            c.ubicacion ?? 'Fragmento $shortId…',
            style: TextStyle(color: AppColors.textMuted, fontSize: 10),
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                c.content,
                style: TextStyle(
                    color: AppColors.textMuted, fontSize: 12, height: 1.4),
              ),
            ),
            if (c.documentId.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                    onPressed: () => abrirCita(context, c),
                    child: const Text('Abrir en el documento')),
              ),
          ],
        ),
      ),
    );
  }
}
