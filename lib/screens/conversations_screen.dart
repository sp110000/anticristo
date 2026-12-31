// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/conversations_screen.dart
import '../widgets/logo_intelligence.dart';
import '../widgets/icono_lili.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../app_colors.dart';
import '../widgets/primeros_pasos.dart';
import '../widgets/inicio_acciones.dart';

import '../app_state.dart';

import '../models/conversation.dart';
import 'imagenes_screen.dart';

class ConversationsScreen extends StatefulWidget {
  final void Function(String, {bool buscar}) onOpenChat;
  final void Function(String, String, {required bool buscar, required bool investigar})? alEnviar;
  final ValueChanged<String> alProgramar;
  final VoidCallback alInvestigar;

  const ConversationsScreen(
      {super.key,
      required this.onOpenChat,
      this.alEnviar,
      required this.alProgramar,
      required this.alInvestigar});

  @override
  State<ConversationsScreen> createState() => ConversationsScreenState();
}

class ConversationsScreenState extends State<ConversationsScreen> {
  final _entrada = TextEditingController();
  final _inicio=GlobalKey<PrimerosPasosState>();
  void sugerir(String nombre){
    mostrarHistorial(false);
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(mounted)_inicio.currentState?.sugerir(nombre);
    });
  }
  bool _creando = false;
  final _searchController = TextEditingController();
  String _query = '';

  bool _historial = false;

  void mostrarHistorial(bool visible) {
    setState(() {
      _historial = visible;
      _query = '';
      _searchController.clear();
    });
  }

  void _codigo() {
    widget.alProgramar(_entrada.text.trim());
    _entrada.clear();
  }

  @override
  void dispose() {
    _entrada.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final ancho = MediaQuery.sizeOf(context).width >= 900;
    final items = _historial ? _filteredSorted(state) : const <Conversation>[];
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        toolbarHeight:ancho&&!_historial?36:56,
        leading: _historial ? BackButton(onPressed: () => mostrarHistorial(false)) : botonMenu(context),
        title: _historial ? const Text('Buscar chats') : null,
        actions: [
          if (!ancho && !_historial)
            IconButton(
                tooltip: 'Buscar chats',
                icon: const IconoLili(Icons.search),
                onPressed: () => mostrarHistorial(true)),
          if (_historial || !ancho)
            IconButton(
                tooltip: 'Nuevo chat',
                icon: const IconoLili(Icons.edit_square),
                onPressed: () => _historial ? mostrarHistorial(false) : _newChat(context)),
          if (kIsWeb && ancho && !_historial) accionesEscritorio(context),
        ],
      ),
      body: !_historial
          ? PrimerosPasos(
              key:_inicio,
              alProgramar: _codigo,
              entrada: _entrada,
              alAnadir: widget.alInvestigar,
              alDibujar: creadorImagenes == null
                  ? null
                  : () => abrirImagenes(context, encargo: _entrada.text.trim()),
              alPreguntar: () => _newChat(context, enviar: true),
              alInvestigar: () => _investigar(context))
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: Column(
                    children: [
                      _buildSearchField(),
                      Expanded(
                        child: items.isEmpty
                            ? Center(
                                child: Text('Sin resultados',
                                    style: TextStyle(color: AppColors.textMuted)),
                              )
                            : _buildList(context, state, items),
                      ),
                    ],
                  ))),
    );
  }

  /// Filtra por texto y coloca los favoritos primero (preservando el orden por
  /// fecha dentro de cada grupo).
  List<Conversation> _filteredSorted(AppState state) {
    final q = _query.trim().toLowerCase();
    var list = state.conversations;
    if (q.isNotEmpty) {
      list = list.where((c) => c.title.toLowerCase().contains(q)).toList();
    }
    final favs = <Conversation>[];
    final rest = <Conversation>[];
    for (final c in list) {
      (state.isFavorite(c.id) ? favs : rest).add(c);
    }
    return [...favs, ...rest];
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: TextField(
        controller: _searchController,
        autofocus: true,
        onChanged: (v) => setState(() => _query = v),
        style: TextStyle(color: AppColors.text, fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Buscar conversaciones…',
          hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 14),
          prefixIcon: Icon(Icons.search_rounded, color: AppColors.textMuted, size: 20),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  icon: Icon(Icons.close_rounded, color: AppColors.textMuted, size: 18),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _query = '');
                  },
                ),
          filled: true,
          fillColor: AppColors.surface,
          contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _buildList(BuildContext context, AppState state, List<Conversation> items) {
    final hoy = DateTime.now();
    final ayer = DateTime(hoy.year, hoy.month, hoy.day - 1);
    String grupo(Conversation c) {
      if (state.isFavorite(c.id)) return 'Favoritos';
      final fecha = c.updatedAt.toLocal();
      if (DateUtils.isSameDay(fecha, hoy)) return 'Hoy';
      if (DateUtils.isSameDay(fecha, ayer)) return 'Ayer';
      return 'Anteriores';
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: items.length,
      separatorBuilder: (_, __) =>
          Divider(height: 1, indent: 12, endIndent: 12, color: AppColors.line),
      itemBuilder: (_, i) {
        final conv = items[i];
        final encabezado = grupo(conv);
        return Column(
          key: ValueKey(conv.id),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (i == 0 || encabezado != grupo(items[i - 1]))
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
                child: Text(encabezado,
                    style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
              ),
            _ConvTile(
              conversation: conv,
              isFavorite: state.isFavorite(conv.id),
              onTap: () => widget.onOpenChat(conv.id),
              onDelete: () => state.deleteConversation(conv.id),
              onLongPress: () => _showActions(context, state, conv),
            ),
          ],
        );
      },
    );
  }

  void _showActions(BuildContext context, AppState state, Conversation conv) {
    final isFav = state.isFavorite(conv.id);
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(isFav ? Icons.star_rounded : Icons.star_border_rounded,
                  color: AppColors.orange),
              title: Text(isFav ? 'Quitar de favoritos' : 'Marcar como favorito',
                  style: TextStyle(color: AppColors.text)),
              onTap: () {
                Navigator.pop(ctx);
                state.toggleFavorite(conv.id);
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_rounded, color: AppColors.orange),
              title: Text('Renombrar', style: TextStyle(color: AppColors.text)),
              onTap: () {
                Navigator.pop(ctx);
                _showRenameDialog(context, state, conv);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: AppColors.danger),
              title: Text('Eliminar', style: TextStyle(color: AppColors.danger)),
              onTap: () {
                Navigator.pop(ctx);
                state.deleteConversation(conv.id);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showRenameDialog(BuildContext context, AppState state, Conversation conv) {
    final controller = TextEditingController(text: conv.title);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface2,
        title: Text('Renombrar conversación', style: TextStyle(color: AppColors.text)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: TextStyle(color: AppColors.text),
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
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.orange),
            onPressed: () {
              state.renameConversation(conv.id, controller.text);
              Navigator.pop(ctx);
            },
            child: const Text('Guardar', style: TextStyle(color: AppColors.onOrange)),
          ),
        ],
      ),
    ).then((_) => controller.dispose());
  }

  Future<void> _investigar(BuildContext context) async {
    final internet = await showModalBottomSheet<bool>(
        context: context,
        builder: (c) => SafeArea(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ListTile(
                    leading: const Icon(Icons.folder_outlined, color: AppColors.orange),
                    title: const Text('En mis documentos'),
                    onTap: () => Navigator.pop(c, false)),
                ListTile(
                    leading: const Icon(Icons.travel_explore_rounded, color: AppColors.orange),
                    title: const Text('En internet'),
                    subtitle: const Text('Apruebas cada búsqueda antes de que salga'),
                    onTap: () => Navigator.pop(c, true)),
              ]),
            ));
    if (internet == null || !context.mounted) return;
    if (!internet && context.read<AppState>().documents.isEmpty) {
      widget.alInvestigar();
      return;
    }
    await _newChat(context, buscar: internet, enviar: true, investigar: !internet);
  }

  Future<void> _newChat(BuildContext context,
      {bool buscar = false, bool enviar = false, bool investigar = false}) async {
    if (_creando) return;
    final state = context.read<AppState>();
    final texto = enviar ? _entrada.text.trim() : '';
    _creando = true;
    try {
      final conv = await state.newConversation();
      if (!mounted) return;
      if (texto.isNotEmpty && widget.alEnviar != null) {
        widget.alEnviar!(conv.id, texto, buscar: buscar, investigar: investigar);
        _entrada.clear();
      } else {
        widget.onOpenChat(conv.id, buscar: buscar);
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('No se pudo abrir el chat (${error.runtimeType}). Inténtalo de nuevo.')));
      }
    } finally {
      _creando = false;
    }
  }
}

class _ConvTile extends StatelessWidget {
  final Conversation conversation;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onLongPress;

  const _ConvTile({
    required this.conversation,
    required this.isFavorite,
    required this.onTap,
    required this.onDelete,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: Key(conversation.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: AppColors.danger.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.delete_outline_rounded, color: AppColors.danger),
      ),
      onDismissed: (_) => onDelete(),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              if (isFavorite)
                Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(Icons.star_rounded, color: AppColors.teal, size: 18)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            conversation.title,
                            style: TextStyle(
                                color: AppColors.text, fontWeight: FontWeight.w600, fontSize: 16),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${conversation.messageCount} mensajes',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Text(
                _formatTime(conversation.updatedAt),
                style: TextStyle(color: AppColors.textMuted, fontSize: 11),
              ),
              IconButton(
                tooltip: 'Opciones de conversación',
                onPressed: onLongPress,
                icon: const Icon(Icons.more_horiz),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    return DateFormat(DateUtils.isSameDay(local, now) ||
                DateUtils.isSameDay(local, DateTime(now.year, now.month, now.day - 1))
            ? 'HH:mm'
            : 'dd/MM')
        .format(local);
  }
}
