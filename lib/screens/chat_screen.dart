// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/chat_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/code/estudio.dart';
import 'code_screen.dart';
import 'mis_modelos_screen.dart';
import '../app_colors.dart';
import '../app_state.dart';
import '../models/knowledge_chunk.dart';
import '../models/message.dart';
import '../services/conversation_exporter.dart';
import '../services/documentos/guias.dart';
import '../services/internet/busqueda_internet.dart';
import '../services/model_manager.dart';
import '../services/uso_modelo.dart';
import '../widgets/dialogo_internet.dart';
import '../widgets/elegir_fuentes.dart';
import '../widgets/message_bubble.dart';
import '../widgets/vierordt_logo.dart';

class ChatScreen extends StatefulWidget {
  final String conversationId;

  /// Abrir directamente la búsqueda en internet.
  final bool buscar;

  /// Guía de estudio que se crea nada más abrir.
  final Guia? guia;

  const ChatScreen({
    super.key,
    required this.conversationId,
    this.buscar = false,
    this.guia,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  bool _aFondo = false;

  /// Referencia guardada al iniciar: en `dispose` el contexto ya está
  /// desactivado y buscar el `Provider` ahí falla (assert en debug; en release,
  /// comportamiento indefinido).
  late final AppState _state;

  @override
  void initState() {
    super.initState();
    final state = _state = Provider.of<AppState>(context, listen: false);
    final cargados = state.loadMessages(widget.conversationId);
    if (widget.guia != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await cargados;
        if (mounted) await _enviar(widget.guia!.nombre, guia: widget.guia);
      });
    }
    if (widget.buscar) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _buscar());
    }
    // Escucha los `.gguf` soltados sobre la ventana. Es idempotente y los
    // listeners son de la ventana, no de este widget, así que no se cancelan al
    // salir del chat (soltar un modelo desde otra pantalla también debe funcionar).
    state.listenForDroppedModels(
      onError: (m) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(m)));
        }
      },
    );
    state.addListener(_onStateChange);
    // El streaming ya no dispara notifyListeners por token (grano fino, 4E), así
    // que el auto-scroll escucha directamente el canal de texto en streaming.
    state.streamingText.addListener(_onStateChange);
  }

  @override
  void dispose() {
    final state = _state;
    state.removeListener(_onStateChange);
    state.streamingText.removeListener(_onStateChange);
    // Cancelar generación activa al salir
    state.resetGeneration();
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onStateChange() {
    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollBottom());
    }
  }

  void _scrollBottom() {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  /// Busca lo escrito (o lo que se escriba en el diálogo) y responde con ello.
  Future<void> _buscar() async {
    if (_state.isLoading || !await activarInternet(context) || !mounted) return;
    final r = await pedirBusqueda(context, _controller.text.trim());
    if (r == null || !mounted) return;
    if (_controller.text.trim().isEmpty) _controller.text = r.$1;
    await _send(internet: BusquedaInternet.comoContexto(r.$2));
  }

  Future<void> _send({List<KnowledgeChunk> internet = const []}) async {
    final state = Provider.of<AppState>(context, listen: false);
    final text = _controller.text.trim();
    // Bloqueamos si el texto está vacío o si el motor ya está trabajando
    if (text.isEmpty || state.isLoading) return;
    if (await _enviar(text, internet: internet)) _controller.clear();
  }

  /// `false` si ahora no se puede: el texto se queda en el cuadro.
  Future<bool> _enviar(String text,
      {List<KnowledgeChunk> internet = const [], Guia? guia}) async {
    final state = _state;
    // Code tiene el modelo: se avisa y el texto se queda en el cuadro.
    final impedimento =
        ModelManager.instance.uso.impedimento(UsuarioModelo.chat);
    if (impedimento != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(impedimento)));
      return false;
    }
    unawaited(state.sendMessage(text,
        internet: internet, guia: guia, aFondo: _aFondo && internet.isEmpty));
    return true;
  }

  void _showExportSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Exportar conversación',
                  style: TextStyle(
                      color: AppColors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.bold)),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_rounded,
                  color: AppColors.teal),
              title: const Text('Exportar a PDF',
                  style: TextStyle(color: AppColors.text)),
              onTap: () {
                Navigator.pop(sheetCtx);
                _export(ExportFormat.pdf);
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.description_rounded, color: AppColors.teal),
              title: const Text('Exportar a texto',
                  style: TextStyle(color: AppColors.text)),
              onTap: () {
                Navigator.pop(sheetCtx);
                _export(ExportFormat.text);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _export(ExportFormat format) async {
    final state = Provider.of<AppState>(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = await state.exportActiveConversation(format);
      messenger.showSnackBar(SnackBar(
        content: Text('Conversación exportada:\n$path'),
        duration: const Duration(seconds: 6),
      ));
    } catch (e) {
      messenger
          .showSnackBar(SnackBar(content: Text('No se pudo exportar: $e')));
    }
  }

  /// Deja elegir un `.gguf` y lo carga como modelo activo. El progreso se pinta
  /// en la pantalla (ver `_buildModelProgress`), no en un aviso flotante: importar
  /// varios GB puede tardar y el usuario necesita ver que avanza.
  Future<void> _pickModel(AppState state) async {
    final messenger = ScaffoldMessenger.of(context);
    var started = false;
    String? error;
    await state.pickAndLoadModel(
      onStart: () => started = true,
      onError: (m) => error = m,
    );
    if (!started) return; // el usuario canceló el selector
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error!)));
    } else if (ModelManager.instance.isModelReady(ModelId.general)) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Modelo cargado. Ya puedes chatear.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Rendimiento (Fase 4E): la "cromática" de la pantalla (AppBar, badge, botón
    // enviar, botón exportar) SOLO depende de valores que cambian en los límites
    // de la generación (isLoading, título, motor, nº de mensajes), no
    // del contenido que crece token a token. Un `Selector` con esa firma mínima
    // evita reconstruir toda la pantalla por cada token; la lista de mensajes
    // tiene su PROPIA vía de escucha (el `ListenableBuilder` de abajo) y es la
    // única que se reconstruye por token. Antes, un `context.watch` reconstruía
    // TODO en cada token (y duplicaba la escucha, algo que CLAUDE.md desaconseja).
    return Selector<AppState, (bool, String?, String, int, bool, bool)>(
      selector: (_, s) => (
        s.isLoading,
        s.conversations
            .where((c) => c.id == widget.conversationId)
            .firstOrNull
            ?.title,
        s.engineLabel,
        s.activeMessages.length,
        s.isLoadingModel,
        s.nativeModelAvailable,
      ),
      builder: (context, _, __) {
        final state = context.read<AppState>();
        final conv = state.conversations
            .where((c) => c.id == widget.conversationId)
            .firstOrNull;

        return PopScope(
          canPop: true,
          onPopInvokedWithResult: (didPop, result) async {
            if (didPop) await state.resetGeneration();
          },
          child: Scaffold(
            backgroundColor: AppColors.bg,
            appBar: AppBar(
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_ios_rounded, size: 20),
                onPressed: () async {
                  await state.resetGeneration();
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    conv?.title ?? 'Conversación',
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: const BoxDecoration(
                            color: AppColors.success, shape: BoxShape.circle),
                      ),
                      Text(
                        state.engineLabel,
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'Anticristo Code',
                  icon: const Icon(Icons.code, size: 20),
                  onPressed: state.isLoading || state.isLoadingModel
                      ? null
                      : () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => CodeScreen(estudio: Estudio.app))),
                ),
                IconButton(
                  icon: const Icon(Icons.memory, size: 20),
                  tooltip: 'Mis modelos',
                  onPressed: state.isLoadingModel
                      ? null
                      : () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => const MisModelosScreen())),
                ),
                IconButton(
                  icon: const Icon(Icons.ios_share_rounded, size: 20),
                  tooltip: 'Exportar conversación',
                  onPressed:
                      state.activeMessages.isEmpty ? null : _showExportSheet,
                ),
                _buildStatusBadge(state),
              ],
            ),
            body: Column(
              children: [
                Expanded(
                  child: ListenableBuilder(
                    listenable: state,
                    builder: (_, __) => _buildMessages(state),
                  ),
                ),
                ElegirFuentes(
                    state: state,
                    conversationId: widget.conversationId,
                    aFondo: _aFondo,
                    alCambiar: (v) => setState(() => _aFondo = v)),
                _buildInput(state),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatusBadge(AppState state) {
    // Antes aquí se mostraba la "intención" detectada por palabras clave
    // médicas (diagnóstico / tratamiento / protocolo). Sin esa taxonomía, el
    // badge solo indica si la última respuesta se apoyó en documentos.

    // Si la última respuesta usó RAG, muestra un icono.
    final aiMessages = state.activeMessages
        .where((m) => m.role == MessageRole.assistant)
        .toList();
    if (aiMessages.isEmpty) return const SizedBox.shrink();

    final lastAiMessage = aiMessages.last;
    if (lastAiMessage.sources?.isNotEmpty ?? false) {
      return const Padding(
        padding: EdgeInsets.only(right: 8.0),
        child:
            Icon(Icons.library_books_rounded, color: AppColors.teal, size: 20),
      );
    }

    return const SizedBox.shrink(); // No mostrar nada si no aplica.
  }

  Widget _buildMessages(AppState state) {
    final msgs = state.activeMessages
        .where((m) => m.conversationId == widget.conversationId)
        .toList();

    if (msgs.isEmpty) return _buildWelcome(state);

    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      itemCount: msgs.length,
      itemBuilder: (_, i) {
        final m = msgs[i];
        // La burbuja EN STREAMING se actualiza por el canal de grano fino
        // (`streamingText`): solo ESTA burbuja se reconstruye por token, no toda
        // la pantalla. El resto de burbujas son estáticas.
        if (m.id == state.streamingMessageId) {
          return ValueListenableBuilder<String>(
            valueListenable: state.streamingText,
            builder: (_, live, __) => MessageBubble(
              message: live.isEmpty ? m : m.copyWith(content: live),
              streaming: true,
            ),
          );
        }
        return MessageBubble(message: m);
      },
    );
  }

  /// Zona prominente para aportar el modelo. En web y escritorio invita a
  /// arrastrar el fichero (los listeners de drop los instala el propio puente
  /// sobre la ventana, así que no hace falta un `DragTarget`); en móvil, a
  /// seleccionarlo.
  Widget _buildModelDropZone(AppState state) {
    final canDrag = state.supportsModelDragAndDrop;
    return InkWell(
      onTap: () => _pickModel(state),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.teal.withValues(alpha: 0.45)),
        ),
        child: Column(
          children: [
            Icon(
              canDrag
                  ? Icons.file_download_outlined
                  : Icons.upload_file_rounded,
              color: AppColors.teal,
              size: 34,
            ),
            const SizedBox(height: 12),
            Text(
              canDrag
                  ? 'Arrastra aquí un archivo .gguf'
                  : 'Selecciona un archivo .gguf',
              style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              canDrag
                  ? 'o pulsa para seleccionarlo · se guarda en tu navegador, '
                      'no se sube a ningún servidor'
                  : 'se queda en tu dispositivo, no se sube a ningún servidor',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: AppColors.textMuted, fontSize: 12, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  /// Progreso de la importación del modelo. Importar varios GB tarda, así que la
  /// barra es determinada cuando se conoce el total.
  Widget _buildModelProgress(AppState state) {
    final progress = state.modelLoadProgress;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Preparando ${state.loadingModelName ?? 'el modelo'}…',
            style: const TextStyle(
                color: AppColors.text,
                fontSize: 14,
                fontWeight: FontWeight.w600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress, // null → indeterminada
              minHeight: 6,
              backgroundColor: AppColors.surface2,
              valueColor: const AlwaysStoppedAnimation(AppColors.teal),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            progress == null
                ? 'Cargando en memoria…'
                : '${(progress * 100).round()} % copiado',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildWelcome(AppState state) {
    // Sugerencias **agnósticas de dominio**: Vierordt no sabe qué modelo ha
    // cargado el usuario ni sobre qué quiere preguntar. Antes eran consultas
    // clínicas concretas (sepsis, malaria, dosis pediátricas), que en un cliente
    // GGUF genérico desorientan.
    final suggestions = [
      'Explícame un concepto complicado de forma sencilla',
      'Resume las ideas principales de mis documentos',
      'Ayúdame a redactar y revisar un texto',
      'Escribe y explica un fragmento de código',
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 20),
          Row(
            children: [
              const VierordtLogo(size: 50),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Anticristo',
                      style: TextStyle(
                          color: AppColors.text,
                          fontSize: 17,
                          fontWeight: FontWeight.w700)),
                  Text(
                      BusquedaInternet.instance.activo
                          ? 'IA local · solo salen las búsquedas que apruebas'
                          : 'IA local · nada sale de tu dispositivo',
                      style: const
                          TextStyle(color: AppColors.textMuted, fontSize: 13)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          // Sin modelo, lo prominente es la zona de carga; con modelo, una nota
          // breve sobre cómo usarlo.
          if (state.isLoadingModel)
            _buildModelProgress(state)
          else if (!state.nativeModelAvailable)
            _buildModelDropZone(state)
          else
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.divider),
              ),
              child: const Text(
                'Escribe lo que quieras: el modelo responde en tu dispositivo, '
                'sin conexión.\n\nAñade PDF, Word, Excel, imágenes o libros en la '
                'pestaña Fuentes y responderá con ellos.',
                style: TextStyle(
                    color: AppColors.textMuted, fontSize: 13, height: 1.5),
              ),
            ),
          const SizedBox(height: 20),
          const Text('Sugerencias rápidas',
              style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5)),
          const SizedBox(height: 10),
          ...suggestions.map((s) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  onTap: () {
                    // Evitamos enviar si el motor está ocupado
                    if (state.isLoading) return;
                    _controller.text = s;
                    _send();
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.divider),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.arrow_forward_ios_rounded,
                            size: 12, color: AppColors.teal),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(s,
                              style: const TextStyle(
                                  color: AppColors.text, fontSize: 13)),
                        ),
                      ],
                    ),
                  ),
                ),
              )),
        ],
      ),
    );
  }

  Widget _buildInput(AppState state) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      padding: EdgeInsets.fromLTRB(
          12, 10, 12, 10 + MediaQuery.of(context).padding.bottom),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          IconButton(
            tooltip: 'Buscar en internet',
            onPressed: state.isLoading ? null : _buscar,
            icon: const Icon(Icons.travel_explore_rounded,
                color: AppColors.textMuted),
          ),
          Expanded(
            child: Container(
              constraints: const BoxConstraints(maxHeight: 120),
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.divider),
              ),
              child: TextField(
                controller: _controller,
                maxLines: null,
                style: const TextStyle(color: AppColors.text, fontSize: 14),
                decoration: const InputDecoration(
                  hintText: 'Escribe tu mensaje…',
                  hintStyle:
                      TextStyle(color: AppColors.textMuted, fontSize: 14),
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  border: InputBorder.none,
                ),
                textInputAction: TextInputAction.newline,
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            // Mientras genera, el botón DETIENE (antes mostraba un indicador de
            // carga y el toque no hacía nada: `_send` sale si `isLoading`).
            onTap: state.isLoading ? state.stopGeneration : _send,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: AppColors.orange,
                shape: BoxShape.circle,
              ),
              child: state.isLoading
                  ? const Tooltip(
                      message: 'Detener',
                      child: Icon(Icons.stop_rounded,
                          color: AppColors.black, size: 22),
                    )
                  : const Icon(Icons.arrow_upward_rounded,
                      color: AppColors.onOrange, size: 22),
            ),
          ),
        ],
      ),
    );
  }
}
