// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:flutter/material.dart';

import '../widgets/movimiento.dart';
import '../widgets/logo_intelligence.dart';
import 'package:provider/provider.dart';
import '../app_state.dart';
import '../app_colors.dart';
import '../models/knowledge_chunk.dart';
import '../widgets/icono_documento.dart';
import '../widgets/pedir_texto.dart';
import 'cuaderno_screen.dart';
import 'documento_screen.dart';

/// Pantalla de gestión de las fuentes documentales.
/// Permite agrupar, buscar, abrir, añadir y eliminar documentos.
class KnowledgeScreen extends StatefulWidget {
  const KnowledgeScreen({super.key});

  @override
  State<KnowledgeScreen> createState() => _KnowledgeScreenState();
}

class _KnowledgeScreenState extends State<KnowledgeScreen> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Row(children: [
          LogoIntelligence(size: 36, estado: state.isImportingDocument
              ? EstadoCara.pensando : EstadoCara.espera),
          const SizedBox(width: 8),
          const Flexible(child: Text('Intelligence', style: TextStyle(fontSize: 20))),
        ]),
        actions: [
          IconButton(tooltip: 'Añadir', icon: const Icon(Icons.note_add_outlined),
            onPressed: state.isImportingDocument ? null : () => _elegirImportacion(state)),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => state.loadDocuments(),
          ),
        ],
      ),
      body: Stack(
        children: [
          Align(alignment: Alignment.topCenter, child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Entrada(child: Column(children: [
              if (MediaQuery.viewInsetsOf(context).bottom == 0)
                Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                  child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center, children: [
                      const Text('Fuentes', style: TextStyle(fontSize: 31,
                        letterSpacing: -1, fontWeight: FontWeight.w700)),
                      FilledButton.icon(icon: const Icon(Icons.add, size: 18),
                        label: const Text('Nuevo cuaderno'),
                        onPressed: () => _nuevoCuaderno(state)),
                    ])),
              Expanded(child: _buildBody(state)),
            ])))),
          // Overlay de importación: feedback claro mientras se sube/indexa.
          if (state.isImportingDocument) _buildImportOverlay(state),
        ],
      ),

    );
  }

  /// Documentos, ficheros de código o (escritorio) una carpeta de código.
  Future<void> _elegirImportacion(AppState state) async {
    void error(String msg) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), duration: const Duration(seconds: 8)));
    }

    final opcion = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.bg,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.upload_file_rounded),
              title: const Text('Documentos'),
              subtitle: const Text('PDF, Word, Excel, PowerPoint, libros, '
                  'páginas web, correos, imágenes… Puedes elegir varios'),
              onTap: () => Navigator.pop(ctx, 'documentos'),
            ),
            ListTile(
              leading: const Icon(Icons.code_rounded),
              title: const Text('Ficheros de código'),
              subtitle:
                  const Text('Elige uno o varios para preguntar sobre ellos'),
              onTap: () => Navigator.pop(ctx, 'codigo'),
            ),
            if (state.supportsCodeFolders)
              ListTile(
                leading: const Icon(Icons.folder_open_rounded),
                title: const Text('Carpeta de un proyecto'),
                subtitle: const Text(
                    'Todo su código (sin dependencias ni compilados)'),
                onTap: () => Navigator.pop(ctx, 'carpeta'),
              ),
          ],
        ),
      ),
    );
    switch (opcion) {
      case 'documentos':
        await state.pickAndProcessDocument(onError: error);
      case 'codigo':
        await state.pickAndProcessCode(onError: error);
      case 'carpeta':
        await state.pickAndProcessCode(folder: true, onError: error);
    }
  }

  Widget _buildBody(AppState state) {
    if (state.isLoading && state.documents.isEmpty) {
      return const Center(
          child: CircularProgressIndicator(color: AppColors.orange));
    }

    if (state.documents.isEmpty && state.cuadernos.isEmpty) {
      return Center(child: SingleChildScrollView(
        padding: const EdgeInsets.all(26),
        child: Column(children: [
          Icon(Icons.folder_open_rounded, size: 62, color: AppColors.text),
          const SizedBox(height: 16),
          const Text('Tu biblioteca', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 25)),
          const SizedBox(height: 8),
          Text(
            'Añade PDF, Word, Excel, presentaciones, libros, imágenes, texto o '
            'tu código, y pregunta sobre ellos.\nTodo se queda en tu '
            'dispositivo.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted, height: 1.5),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(onPressed: state.isImportingDocument ? null : () => _elegirImportacion(state),
            icon: const Icon(Icons.add), label: const Text('Añadir documentos')),
        ]),
      ));
    }

    final q = _query.trim().toLowerCase();
    final docs = q.isEmpty
        ? state.documents
        : state.documents
            .where((d) => d.name.toLowerCase().contains(q))
            .toList();

    return Column(
      children: [
        _buildSearchField(),
        Expanded(
          child: Builder(builder: (context) {
            final carpetas = state.cuadernos.where((c) => c.nombre.toLowerCase().contains(q)).toList();
            if (carpetas.isEmpty && docs.isEmpty) return const Center(child: Text('Sin resultados'));
            return ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: carpetas.length + docs.length,
              itemBuilder: (_, i) {
                if (i >= carpetas.length) return _buildDocTile(docs[i - carpetas.length]);
                final c = carpetas[i];
                return ListTile(
                  shape: Border(bottom: BorderSide(color: AppColors.line)),
                  leading: const Icon(Icons.folder_outlined, size: 29),
                  title: Text(c.nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(c.fuentes.length == 1 ? '1 archivo' : '${c.fuentes.length} archivos'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _abrirCuaderno(c.id));
              });
          }),
        ),
      ],
    );
  }


  void _abrirCuaderno(String id) => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => CuadernoScreen(id: id)));

  Future<void> _nuevoCuaderno(AppState state) async {
    final n = await pedirTexto(context,
        titulo: 'Nuevo cuaderno',
        pista: 'Tema: historia, contabilidad…',
        boton: 'Crear');
    if (n == null) return;
    final c = await state.crearCuaderno(n);
    if (mounted) _abrirCuaderno(c.id);
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
        controller: _searchController,
        onChanged: (v) => setState(() => _query = v),
        style: TextStyle(color: AppColors.text, fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Buscar fuentes…',
          hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 14),
          prefixIcon: Icon(Icons.search_rounded,
              color: AppColors.textMuted, size: 20),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  icon: Icon(Icons.close_rounded,
                      color: AppColors.textMuted, size: 18),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _query = '');
                  },
                ),
          filled: true,
          fillColor: AppColors.surface,
          contentPadding:
              const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _buildDocTile(KnowledgeDocument doc) {
    // Los documentos `internal://` eran la guía médica semilla, que ya no se
    // siembra. En una instalación que venga de la versión clínica todavía
    // existe, y el usuario DEBE poder borrarla: antes estaba protegida con un
    // candado "para no romper el RAG mínimo". `deleteDocument` ya omite el
    // borrado del fichero físico para estas rutas sintéticas.

    return Card(
      color: AppColors.bg,
      margin: EdgeInsets.zero,
      shape: Border(bottom: BorderSide(color: AppColors.line)),
      child: ListTile(
        onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
                builder: (_) => DocumentoScreen(documentId: doc.id))),
        leading: Icon(iconoDocumento(doc.name), size: 28,
          color: doc.name.toLowerCase().endsWith('.pdf') ? AppColors.danger : AppColors.teal),
        title: Text(
          doc.name,
          style: TextStyle(
              color: AppColors.text, fontWeight: FontWeight.bold),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${doc.chunkCount} fragmentos • ${doc.sizeKb} KB',
          style: TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
        trailing: IconButton(
          tooltip: 'Eliminar documento',
          icon: Icon(Icons.delete_outline_rounded, color: AppColors.muted),
          onPressed: () => _confirmDelete(context, doc),
        ),
      ),
    );
  }

  /// Overlay modal con el progreso de importación del documento.
  Widget _buildImportOverlay(AppState state) {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.55),
        child: Center(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 40),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.divider),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.library_add_rounded,
                    color: AppColors.orange, size: 40),
                const SizedBox(height: 14),
                Text('Añadiendo a tus fuentes',
                    style: TextStyle(
                        color: AppColors.text,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(
                  state.importStatus,
                  textAlign: TextAlign.center,
                  style:
                      TextStyle(color: AppColors.textMuted, fontSize: 13),
                ),
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: state.importProgress, // null = indeterminado
                    minHeight: 6,
                    backgroundColor: AppColors.surface2,
                    valueColor: const AlwaysStoppedAnimation(AppColors.orange),
                  ),
                ),
                if (state.importProgress != null) ...[
                  const SizedBox(height: 8),
                  Text('${(state.importProgress! * 100).round()}%',
                      style: TextStyle(
                          color: AppColors.textMuted, fontSize: 12)),
                ],
                const SizedBox(height: 6),
                Text('No cierres la app mientras se procesa.',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context, KnowledgeDocument doc) {
    // Obtenemos el state y el messenger ANTES de mostrar el diálogo
    // para evitar problemas de contexto inválido después de `Navigator.pop`.
    final state = Provider.of<AppState>(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface2,
        title: Text('¿Eliminar documento?',
            style: TextStyle(color: AppColors.text)),
        content: Text(
          'Se borrarán todos los fragmentos de "${doc.name}" del motor de búsqueda. Esta acción no se puede deshacer.',
          style: TextStyle(color: AppColors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text('Cancelar',
                style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () {
              state.deleteDocument(doc.id);
              Navigator.pop(dialogContext);
              messenger.showSnackBar(
                SnackBar(
                    content: Text('"${doc.name}" eliminado correctamente')),
              );
            },
            child:
                const Text('Eliminar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
