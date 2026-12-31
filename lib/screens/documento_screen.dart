// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/documento_screen.dart
//
// Un documento tal y como lo ve la app: su texto por secciones, con el
// fragmento citado resaltado, y la página original si se puede dibujar aquí.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../widgets/icono_lili.dart';

import '../widgets/movimiento.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:provider/provider.dart';

import '../app_colors.dart';
import '../app_state.dart';
import '../models/knowledge_chunk.dart';
import '../models/source_citation.dart';
import '../services/database_service.dart';
import '../services/documentos/formatos.dart';
import '../services/pdf/pdf_rasterizer_factory.dart';

class DocumentoScreen extends StatefulWidget {
  final String documentId;

  /// Fragmento que se quiere ver.
  final String? chunkId;
  final VoidCallback? cerrar;
  const DocumentoScreen(
      {super.key, required this.documentId, this.chunkId, this.cerrar});

  @override
  State<DocumentoScreen> createState() => _DocumentoScreenState();
}

class _DocumentoScreenState extends State<DocumentoScreen> {
  List<KnowledgeChunk>? _chunks;
  final _citado = GlobalKey();
  final _centro = GlobalKey();
  int _inicio = 0;
  bool _original = true;

  @override
  void initState() {
    super.initState();
    DatabaseService.instance.getDocumentChunks(widget.documentId).then((l) {
      if (!mounted) return;
      setState(() {
        _chunks = l;
        final i = l.indexWhere((c) => c.id == widget.chunkId);
        _inicio = i < 0 ? 0 : i;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = _chunks;
    final doc = context
        .read<AppState>()
        .documents
        .where((d) => d.id == widget.documentId)
        .firstOrNull;
    final pagina = l == null || l.isEmpty
        ? null
        : (l[_inicio].metadata?['pagina'] as num?)?.toInt();
    final pdf = doc != null &&
        Formatos.extension(doc.name) == 'pdf' &&
        doc.path.isNotEmpty &&
        !doc.path.startsWith('web://') &&
        createPdfRasterizer().isSupported;
    if (_original && pdf && l != null) {
      return _Original(
          documento: doc,
          pagina: pagina ?? 1,
          cita: l.isNotEmpty && l[_inicio].id == widget.chunkId
              ? l[_inicio].content
              : '',
          cerrar: widget.cerrar,
          volver: () => setState(() => _original = false));
    }
    return Scaffold(
      primary: widget.cerrar == null,
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        automaticallyImplyLeading: widget.cerrar == null,
        title: Entrada(
            child: Text(doc?.name ?? 'Documento',
                maxLines: 1, overflow: TextOverflow.ellipsis)),
        actions: [
          if (doc != null &&
              doc.path.isNotEmpty &&
              !doc.path.startsWith('web://') &&
              ((Formatos.extension(doc.name) == 'pdf' &&
                      createPdfRasterizer().isSupported) ||
                  Formatos.imagen.contains(Formatos.extension(doc.name))))
            IconButton(
              tooltip: 'Ver la página original',
              icon: const Icon(Icons.find_in_page_outlined),
              onPressed: pdf || widget.cerrar != null
                  ? () => setState(() => _original = true)
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              _Original(documento: doc, pagina: pagina ?? 1))),
            ),
          if (widget.cerrar != null)
            IconButton(
                tooltip: 'Cerrar fuente',
                onPressed: widget.cerrar,
                icon: const IconoLili(Icons.close)),
        ],
      ),
      body: l == null
          ? const Center(child: CircularProgressIndicator())
          : l.isEmpty
              ? const Center(child: Text('Este documento ya no está.'))
              // Se dibuja desde el fragmento citado hacia los dos lados: no hay
              // que medir los miles que pueda haber antes para llegar a él.
              : Center(
                  child: Container(
                      constraints: const BoxConstraints(maxWidth: 780),
                      margin: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                      padding: const EdgeInsets.symmetric(
                          vertical: 20, horizontal: 6),
                      decoration: BoxDecoration(
                          color: const Color(0xfffaf8f2),
                          borderRadius: BorderRadius.circular(4)),
                      child: Theme(
                          data: ThemeData.light(useMaterial3: true),
                          child: DefaultTextStyle(
                              style: const TextStyle(
                                  color: Color(0xff212121),
                                  fontFamily: 'serif'),
                              child: SelectionArea(
                                child: CustomScrollView(
                                  center: _centro,
                                  slivers: [
                                    SliverList.builder(
                                        itemCount: _inicio,
                                        itemBuilder: (_, i) =>
                                            _parte(l, _inicio - 1 - i)),
                                    SliverList.builder(
                                        key: _centro,
                                        itemCount: l.length - _inicio,
                                        itemBuilder: (_, i) =>
                                            _parte(l, _inicio + i)),
                                    const SliverToBoxAdapter(
                                        child: SizedBox(height: 60)),
                                  ],
                                ),
                              ))))),
    );
  }

  Widget _parte(List<KnowledgeChunk> l, int i) {
    final c = l[i], m = c.metadata;
    final antes = i == 0 ? null : l[i - 1].metadata;
    final citado = c.id == widget.chunkId;
    final ruta = m?['ruta_titulos'] as String? ?? m?['ruta'] as String?;
    final sitio = m?['pagina'] != null ? 'Página ${m!['pagina']}' : m?['lugar'];
    final sitioAntes = antes?['pagina'] != null
        ? 'Página ${antes!['pagina']}'
        : antes?['lugar'];
    final nuevaRuta =
        ruta != null && ruta != (antes?['ruta_titulos'] ?? antes?['ruta']);
    // El principio repetido del fragmento anterior no se vuelve a enseñar.
    final solape = (m?['solape'] as num?)?.toInt() ?? 0;
    final texto = solape > 0 && solape < c.content.length && !citado
        ? c.content.substring(solape).trimLeft()
        : c.content;
    return Center(
      child: Container(
        key: citado ? _citado : null,
        constraints: const BoxConstraints(maxWidth: 690),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (sitio != null && sitio != sitioAntes)
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 4),
              child: Text('$sitio',
                  style: const TextStyle(
                      color: Color(0xff9c4200),
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
            ),
          if (nuevaRuta && !texto.trimLeft().startsWith(ruta))
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Text(ruta,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(citado ? 12 : 0),
            decoration: citado
                ? BoxDecoration(
                    color: const Color(0xffffe6a6),
                    borderRadius: BorderRadius.circular(4))
                : null,
            child: m?['tipo'] == 'codigo'
                ? Text(texto,
                    style: const TextStyle(
                        fontFamily: 'JetBrainsMono', fontSize: 12.5))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        for (final (tabla, t) in partirTablas(texto))
                          tabla
                              ? _tabla(t)
                              : Text(t,
                                  style: const TextStyle(
                                      fontSize: 18, height: 1.72)),
                      ]),
          ),
        ]),
      ),
    );
  }

  Widget _tabla(String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1400),
            child: IntrinsicWidth(
                child: MarkdownBody(
                    data: t,
                    sizedImageBuilder: (c) => Text(c.alt ?? ''),
                    styleSheet: MarkdownStyleSheet(
                        tableColumnWidth: const IntrinsicColumnWidth()))),
          ),
        ),
      );
}

/// Separa las tablas (líneas que empiezan por «|») del resto del texto. Juntos,
/// Markdown mete en la tabla la línea que la sigue y el párrafo no se ajusta al
/// ancho.
@visibleForTesting
List<(bool, String)> partirTablas(String texto) {
  final out = <(bool, List<String>)>[];
  for (final l in texto.split('\n')) {
    final tabla = l.startsWith('|');
    if (out.isEmpty || out.last.$1 != tabla) out.add((tabla, []));
    out.last.$2.add(l);
  }
  return [
    for (final (tabla, l) in out)
      if (l.join().trim().isNotEmpty) (tabla, l.join('\n').trim())
  ];
}

/// La página tal cual es en el PDF (o la imagen importada).
class _Original extends StatefulWidget {
  final KnowledgeDocument documento;
  final int pagina;
  final VoidCallback? volver, cerrar;
  final String cita;
  const _Original(
      {required this.documento,
      required this.pagina,
      this.volver,
      this.cerrar,
      this.cita = ''});
  @override
  State<_Original> createState() => _OriginalState();
}

class _OriginalState extends State<_Original> {
  late int _pagina = widget.pagina;
  int? _total;
  late final Future<Uint8List?> _bytes =
      context.read<AppState>().originalDe(widget.documento);
  late Future<Uint8List?> _imagen = _dibujar(_pagina);

  Future<Uint8List?> _dibujar(int numero) async {
    final bytes = await _bytes;
    if (bytes == null || !mounted) return null;
    if (Formatos.extension(widget.documento.name) != 'pdf') return bytes;
    final pdf = await createPdfRasterizer().open(bytes);
    if (pdf == null) return null;
    try {
      if (mounted && _total != pdf.paginas) {
        setState(() => _total = pdf.paginas);
      }
      if (numero < 1 || numero > pdf.paginas) return null;
      return await pdf.renderPagePng(numero - 1,
          cita: numero == widget.pagina ? widget.cita : '');
    } finally {
      await pdf.close();
    }
  }

  void _ir(int n) {
    if (n < 1 || n > (_total ?? 0)) return;
    setState(() {
      _pagina = n;
      _imagen = _dibujar(n);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      primary: widget.cerrar == null,
      backgroundColor: AppColors.surface,
      appBar: AppBar(
          automaticallyImplyLeading: widget.cerrar == null,
          title: Row(children: [
            const IconoLili(Icons.description_outlined, size: 19),
            const SizedBox(width: 10),
            Expanded(
                child: Text(widget.documento.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, letterSpacing: 0)))
          ]),
          actions: [
            if (widget.volver != null)
              IconButton(
                  tooltip: 'Leer texto',
                  onPressed: widget.volver,
                  icon: const IconoLili(Icons.notes)),
            if (widget.cerrar != null)
              IconButton(
                  tooltip: 'Cerrar fuente',
                  onPressed: widget.cerrar,
                  icon: const IconoLili(Icons.close))
          ]),
      body: SafeArea(
          child: Column(children: [
        if (_total != null)
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
                tooltip: 'Página anterior',
                onPressed: _pagina > 1 ? () => _ir(_pagina - 1) : null,
                icon: const IconoLili(Icons.chevron_left)),
            Text('$_pagina / $_total'),
            IconButton(
                tooltip: 'Página siguiente',
                onPressed: _pagina < _total! ? () => _ir(_pagina + 1) : null,
                icon: const IconoLili(Icons.chevron_right)),
            if (widget.cita.isNotEmpty && _pagina != widget.pagina)
              IconButton(
                  tooltip: 'Volver a la cita',
                  onPressed: () => _ir(widget.pagina),
                  icon: const Icon(Icons.format_quote)),
          ]),
        Expanded(
            child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
                child: FutureBuilder<Uint8List?>(
                    future: _imagen,
                    builder: (_, s) {
                      if (s.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (s.data == null) {
                        return Center(
                            child: widget.volver == null
                                ? const Text('No se pudo abrir el original.')
                                : TextButton(
                                    onPressed: widget.volver,
                                    child: const Text(
                                        'Original no disponible. Leer texto')));
                      }
                      return InteractiveViewer(
                          key: ValueKey(_pagina),
                          maxScale: 6,
                          child: Center(
                              child: Image.memory(s.data!,
                                  fit: BoxFit.contain,
                                  semanticLabel:
                                      'Página $_pagina de ${widget.documento.name}')));
                    }))),
      ])));
}

/// Dentro del chat el lector usa el ancho disponible después del menú.
class LectorCitas extends StatefulWidget {
  const LectorCitas({super.key, required this.child});
  final Widget child;
  @override
  State<LectorCitas> createState() => _LectorCitasState();
}

class _LectorCitasState extends State<LectorCitas> {
  SourceCitation? seleccion;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final ancho = box.maxWidth >= 850;
        final cita = seleccion;
        return Row(children: [
          Expanded(
              child: _DestinoCita(
                  abrir: ancho ? (c) => setState(() => seleccion = c) : null,
                  child: widget.child)),
          if (ancho && cita != null) ...[
            VerticalDivider(width: 1, color: AppColors.line),
            SizedBox(
                width: (box.maxWidth * .42).clamp(350.0, 620.0),
                child: DocumentoScreen(
                    key: ValueKey((cita.documentId, cita.chunkId)),
                    documentId: cita.documentId,
                    chunkId: cita.chunkId,
                    cerrar: () => setState(() => seleccion = null))),
          ],
        ]);
      });
}

class _DestinoCita extends InheritedWidget {
  const _DestinoCita({required this.abrir, required super.child});
  final ValueChanged<SourceCitation>? abrir;
  @override
  bool updateShouldNotify(_DestinoCita old) => old.abrir != abrir;
}

Future<void> abrirCita(BuildContext context, SourceCitation c) async {
  final abrir = context.getInheritedWidgetOfExactType<_DestinoCita>()?.abrir;
  if (abrir != null) {
    abrir(c);
    return;
  }
  await Navigator.push(
      context,
      MaterialPageRoute<void>(
          builder: (_) =>
              DocumentoScreen(documentId: c.documentId, chunkId: c.chunkId)));
}
