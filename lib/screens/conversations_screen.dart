// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/conversations_screen.dart
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../app_colors.dart';
import '../widgets/vierordt_logo.dart';
import '../app_state.dart';
import '../app_version.dart';
import '../models/conversation.dart';

class ConversationsScreen extends StatefulWidget {
  final void Function(String) onOpenChat;

  const ConversationsScreen({super.key, required this.onOpenChat});

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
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
    final items = _filteredSorted(state);

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Row(children: [
          VierordtLogo(size: 32),
          SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Anticristo',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 17,
                      color: AppColors.text)),
              Text('v$kAppVersion',
                  style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
            ],
          ),
        ]),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded, color: AppColors.teal),
            onPressed: () => _newChat(context),
          ),
        ],
      ),
      body: state.conversations.isEmpty
          ? _buildEmpty(context)
          : Column(
              children: [
                _buildSearchField(),
                Expanded(
                  child: items.isEmpty
                      ? const Center(
                          child: Text('Sin resultados',
                              style: TextStyle(color: AppColors.textMuted)),
                        )
                      : _buildList(context, state, items),
                ),
              ],
            ),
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
        onChanged: (v) => setState(() => _query = v),
        style: const TextStyle(color: AppColors.text, fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Buscar conversaciones…',
          hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
          prefixIcon: const Icon(Icons.search_rounded,
              color: AppColors.textMuted, size: 20),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded,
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

  Widget _buildEmpty(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: const BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.chat_bubble_outline_rounded,
                size: 36, color: AppColors.teal),
          ),
          const SizedBox(height: 20),
          const Text('Sin conversaciones aún',
              style: TextStyle(
                  color: AppColors.text,
                  fontSize: 18,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          const Text('Empieza una conversación con tu modelo local',
              style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
          const SizedBox(height: 28),
          ElevatedButton.icon(
            onPressed: () => _newChat(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Nueva conversación'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.teal,
              foregroundColor: AppColors.onOrange,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(
      BuildContext context, AppState state, List<Conversation> items) {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (_, i) {
        final conv = items[i];
        return _ConvTile(
          conversation: conv,
          isFavorite: state.isFavorite(conv.id),
          onTap: () => widget.onOpenChat(conv.id),
          onDelete: () => state.deleteConversation(conv.id),
          onLongPress: () => _showActions(context, state, conv),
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
              leading: Icon(
                  isFav ? Icons.star_rounded : Icons.star_border_rounded,
                  color: AppColors.teal),
              title: Text(
                  isFav ? 'Quitar de favoritos' : 'Marcar como favorito',
                  style: const TextStyle(color: AppColors.text)),
              onTap: () {
                Navigator.pop(ctx);
                state.toggleFavorite(conv.id);
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_rounded, color: AppColors.teal),
              title: const Text('Renombrar',
                  style: TextStyle(color: AppColors.text)),
              onTap: () {
                Navigator.pop(ctx);
                _showRenameDialog(context, state, conv);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded,
                  color: AppColors.danger),
              title: const Text('Eliminar',
                  style: TextStyle(color: AppColors.danger)),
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

  void _showRenameDialog(
      BuildContext context, AppState state, Conversation conv) {
    final controller = TextEditingController(text: conv.title);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface2,
        title: const Text('Renombrar conversación',
            style: TextStyle(color: AppColors.text)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: AppColors.text),
          decoration: const InputDecoration(
            hintText: 'Nuevo nombre',
            hintStyle: TextStyle(color: AppColors.textMuted),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar',
                style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.teal),
            onPressed: () {
              state.renameConversation(conv.id, controller.text);
              Navigator.pop(ctx);
            },
            child: const Text('Guardar',
                style: TextStyle(color: AppColors.onOrange)),
          ),
        ],
      ),
    ).then((_) => controller.dispose());
  }

  void _newChat(BuildContext context) async {
    final state = Provider.of<AppState>(context, listen: false);
    final conv = await state.newConversation();
    await state.loadMessages(conv.id);
    if (context.mounted) widget.onOpenChat(conv.id);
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
        child:
            const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
      ),
      onDismissed: (_) => onDelete(),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.tealDark.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.chat_bubble_rounded,
                    size: 18, color: AppColors.teal),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (isFavorite)
                          const Padding(
                            padding: EdgeInsets.only(right: 4),
                            child: Icon(Icons.star_rounded,
                                size: 13, color: AppColors.warning),
                          ),
                        Expanded(
                          child: Text(
                            conversation.title,
                            style: const TextStyle(
                                color: AppColors.text,
                                fontWeight: FontWeight.w500,
                                fontSize: 14),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${conversation.messageCount} mensajes',
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Text(
                _formatTime(conversation.updatedAt),
                style:
                    const TextStyle(color: AppColors.textMuted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inDays == 0) return DateFormat('HH:mm').format(dt);
    if (diff.inDays == 1) return 'Ayer';
    if (diff.inDays < 7) return DateFormat('EEE', 'es').format(dt);
    return DateFormat('dd/MM').format(dt);
  }
}
