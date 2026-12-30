// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/chat_screen.dart
import 'dart:async';

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../widgets/movimiento.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/code/estudio.dart';
import 'code_screen.dart';
import 'imagenes_screen.dart';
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
import '../services/voz/voz.dart';
import '../widgets/cara_viva.dart';
import '../widgets/logo_intelligence.dart';

class ChatScreen extends StatefulWidget {
  final String conversationId;
  final String inicial;

  /// Abrir directamente la búsqueda en internet.
  final bool buscar;

  /// Guía de estudio que se crea nada más abrir.
  final Guia? guia;

  const ChatScreen({
    super.key,
    required this.conversationId,
    this.buscar = false,
    this.inicial = '',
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
    if (widget.inicial.isNotEmpty) {
      _controller.text = widget.inicial;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await cargados;
        if (mounted && ModalRoute.of(context)?.isCurrent == true &&
            state.activeConversationId == widget.conversationId &&
            _controller.text == widget.inicial) {
          await _send();
        }
      });
    }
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
    _lejos.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Lejos del final: quien ha subido a leer no debe perder el sitio porque
  /// llegue texto nuevo. Un botón lo lleva de vuelta.
  final _lejos = ValueNotifier(false);

  bool _alDesplazar(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical && n.depth == 0) {
      _lejos.value = n.metrics.maxScrollExtent - n.metrics.pixels > 120;
    }
    return false;
  }

  void _onStateChange() {
    if (mounted && !_lejos.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollBottom());
    }
  }

  /// Lo que hace la IA, para la cara del logo.
  EstadoCara _cara() {
    if (_state.isLoading) {
      final t = _state.streamingText.value;
      // «_Leyendo tus fuentes…_» es un aviso de progreso, no la respuesta.
      return t.isEmpty || (t.startsWith('_') && t.endsWith('_'))
          ? EstadoCara.pensando
          : EstadoCara.respondiendo;
    }
    if (textoLeyendo.value != null) return EstadoCara.respondiendo;
    return _controller.text.trim().isEmpty
        ? EstadoCara.espera
        : EstadoCara.escuchando;
  }

  late final _senales = Listenable.merge(
      [_state, _state.streamingText, _controller, textoLeyendo]);

  /// Con teclado físico, Intro envía y Mayús+Intro cambia de línea.
  static final _conTeclado = const {
    TargetPlatform.windows,
    TargetPlatform.linux,
    TargetPlatform.macOS
  }.contains(defaultTargetPlatform);

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (!_conTeclado ||
        e is! KeyDownEvent ||
        e.logicalKey != LogicalKeyboardKey.enter ||
        HardwareKeyboard.instance.isShiftPressed ||
        _controller.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    _send();
    return KeyEventResult.handled;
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
    _lejos.value = false;
    // Bloqueamos si el texto está vacío o si el motor ya está trabajando
    if (text.isEmpty || state.isLoading) return;
    if (await _enviar(text, internet: internet) && mounted && _controller.text.trim() == text) _controller.clear();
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
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Exportar conversación',
                  style: TextStyle(
                      color: AppColors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.bold)),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_rounded,
                  color: AppColors.orange),
              title: Text('Exportar a PDF',
                  style: TextStyle(color: AppColors.text)),
              onTap: () {
                Navigator.pop(sheetCtx);
                _export(ExportFormat.pdf);
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.description_rounded, color: AppColors.orange),
              title: Text('Exportar a texto',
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
              titleSpacing: 0,
              title: Row(children: [
                // Con el chat vacío la cara ya está en grande en el centro.
                if (state.activeMessages.isNotEmpty) ...[
                  CaraViva(cambios: _senales, estado: _cara, escritura: _controller, size: 32),
                  const SizedBox(width: 10),
                ],
                Expanded(
                    child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ModelManager.instance.activeModelName ?? conv?.title ?? 'Conversación',
                    style: TextStyle(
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
                        decoration: BoxDecoration(
                            color: state.nativeModelAvailable ? AppColors.success : AppColors.muted, shape: BoxShape.circle),
                      ),
                      Flexible(
                        child: Text(
                          state.engineLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12, color: AppColors.textMuted),
                        ),
                      ),
                    ],
                  ),
                ],
              )),
              ]),
              actions: [
                PopupMenuButton<String>(
                  tooltip: 'Opciones del chat',
                  onSelected: (item) {
                    if (item == 'exportar') _showExportSheet();
                    if (item == 'imagen') abrirImagenes(context);
                    if (item == 'code') {
                      Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => CodeScreen(estudio: Estudio.app)));
                    }
                    if (item == 'modelos') {
                      Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => const MisModelosScreen()));
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'modelos', enabled: !state.isLoadingModel, child: const Text('Mis modelos')),
                    PopupMenuItem(value: 'code', enabled: !state.isLoading && !state.isLoadingModel,
                      child: const Text('Intelligence Code')),
                    if (creadorImagenes != null)
                      PopupMenuItem(value: 'imagen', enabled: !state.isLoading && !state.isLoadingModel,
                        child: const Text('Crear una imagen')),
                    PopupMenuItem(value: 'exportar', enabled: state.activeMessages.isNotEmpty,
                      child: const Text('Exportar conversación')),
                  ],
                  icon: const Icon(Icons.more_horiz),
                ),
                _buildStatusBadge(state),
              ],
            ),
            body: Column(
              children: [
                if (state.temporal(widget.conversationId))
                  Container(width: double.infinity, color: AppColors.fondoAviso,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: const Text('Chat temporal · No se pudo guardar. Sin fuentes locales. '
                        'Copia lo importante antes de recargar o cerrar.',
                        style: TextStyle(fontSize: 12))),
                Expanded(
                  child: Stack(children: [
                    ListenableBuilder(
                      listenable: state,
                      builder: (_, __) => _buildMessages(state),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 8,
                      child: Center(
                        child: ValueListenableBuilder(
                          valueListenable: _lejos,
                          builder: (_, lejos, __) => !lejos
                              ? const SizedBox.shrink()
                              : IconButton.outlined(
                                  tooltip: 'Ir al final',
                                  style: IconButton.styleFrom(
                                      backgroundColor: AppColors.surface2),
                                  onPressed: _scrollBottom,
                                  icon: const Icon(
                                      Icons.arrow_downward_rounded,
                                      size: 20)),
                        ),
                      ),
                    ),
                  ]),
                ),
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
            Icon(Icons.library_books_rounded, color: AppColors.orange, size: 20),
      );
    }

    return const SizedBox.shrink(); // No mostrar nada si no aplica.
  }

  Widget _buildMessages(AppState state) {
    final msgs = state.activeMessages
        .where((m) => m.conversationId == widget.conversationId)
        .toList();

    if (msgs.isEmpty) return _buildWelcome(state);

    return NotificationListener<ScrollNotification>(
        onNotification: _alDesplazar,
        child: LayoutBuilder(builder: (_, caja) => ListView.builder(
      controller: _scroll,
      // Columna de lectura: en una pantalla ancha, el texto no se estira.
      padding: EdgeInsets.symmetric(
          horizontal: math.max(16, (caja.maxWidth - _columna) / 2),
          vertical: 20),
      itemCount: msgs.length,
      itemBuilder: (_, i) {
        final m = msgs[i];
        // La burbuja EN STREAMING se actualiza por el canal de grano fino
        // (`streamingText`): solo ESTA burbuja se reconstruye por token, no toda
        // la pantalla. El resto de burbujas son estáticas.
        if (m.id == state.streamingMessageId) {
          return Entrada(key: ValueKey(m.id), child: ValueListenableBuilder<String>(
            valueListenable: state.streamingText,
            builder: (_, live, __) => MessageBubble(
              message: live.isEmpty ? m : m.copyWith(content: live),
              streaming: true,
            ),
          ));
        }
        return Entrada(key: ValueKey(m.id), child: MessageBubble(message: m));
      },
    )));
  }

  static const _columna = 760.0;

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
              color: AppColors.orange,
              size: 34,
            ),
            const SizedBox(height: 12),
            Text(
              canDrag
                  ? 'Arrastra aquí un archivo .gguf'
                  : 'Selecciona un archivo .gguf',
              style: TextStyle(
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
              style: TextStyle(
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
            style: TextStyle(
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
              valueColor: const AlwaysStoppedAnimation(AppColors.orange),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            progress == null
                ? 'Cargando en memoria…'
                : '${(progress * 100).round()} % copiado',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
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
    const sugerencias = [
      (Icons.lightbulb_outline_rounded, 'Explícame un concepto complicado de forma sencilla'),
      (Icons.article_outlined, 'Resume las ideas principales de mis documentos'),
      (Icons.edit_outlined, 'Ayúdame a redactar y revisar un texto'),
      (Icons.code_rounded, 'Escribe y explica un fragmento de código'),
    ];

    return Center(
        child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
        children: [
          CaraViva(cambios: _senales, estado: _cara, escritura: _controller, size: 102),
          const SizedBox(height: 18),
          Text('¿En qué te ayudo?',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: AppColors.text,
                  fontSize: 32,
                  letterSpacing: -1.1,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
              BusquedaInternet.instance.activo
                  ? 'IA local · solo salen las búsquedas que apruebas'
                  : 'IA local · nada sale de tu dispositivo',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
          const SizedBox(height: 24),
          // Sin modelo, lo prominente es la zona de carga; con modelo, una nota
          // breve sobre cómo usarlo.
          if (state.isLoadingModel)
            _buildModelProgress(state)
          else if (!state.nativeModelAvailable)
            _buildModelDropZone(state)
          else
            Text(
              'Añade PDF, Word, Excel, imágenes o libros en Fuentes y '
              'responderá con ellos.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: AppColors.textMuted, fontSize: 13, height: 1.5),
            ),
          const SizedBox(height: 24),
          LayoutBuilder(builder: (context, caja) {
            final dos = caja.maxWidth >= 460;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              for (final (icono, texto) in sugerencias)
                SizedBox(
                  width: dos ? (caja.maxWidth - 10) / 2 : caja.maxWidth,
                  child: Material(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        // Evitamos enviar si el motor está ocupado
                        if (state.isLoading) return;
                        _controller.text = texto;
                        _send();
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(children: [
                          Icon(icono, size: 20, color: AppColors.orange),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(texto,
                                style: TextStyle(
                                    color: AppColors.text,
                                    fontSize: 14,
                                    height: 1.35)),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]);
          }),
        ],
      ),
      ),
    ));
  }

  Widget _buildInput(AppState state) {
    return Center(
      heightFactor: 1,
      child: Container(
        constraints: const BoxConstraints(maxWidth: _columna + 24),
        margin: EdgeInsets.fromLTRB(
            12, 4, 12, 12 + MediaQuery.of(context).padding.bottom),
        child: MarcoEntrada(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            IconButton(
              tooltip: 'Buscar en internet',
              onPressed: state.isLoading ? null : _buscar,
              icon: Icon(Icons.travel_explore_rounded, size: 21, color: AppColors.textMuted)),
            Expanded(child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 180),
            child: Focus(
              onKeyEvent: _tecla,
              canRequestFocus: false,
              child: TextField(
                controller: _controller,
                maxLines: null,
                autofocus: _conTeclado || state.activeMessages.isEmpty && state.nativeModelAvailable,
                style: TextStyle(color: AppColors.text, fontSize: 16),
                decoration: InputDecoration(
                  hintText: 'Escribe tu mensaje…',
                  hintStyle:
                      TextStyle(color: AppColors.placeholder, fontSize: 16),
                  filled: false,
                  contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
                textInputAction: TextInputAction.newline,
              ),
            ),
            )),
            // Mientras genera, el botón detiene. Sin texto se ve apagado.
            ValueListenableBuilder(
              valueListenable: _controller,
              builder: (_, valor, __) => IconButton.filled(
                tooltip: state.isLoading ? 'Detener' : 'Enviar',
                style: IconButton.styleFrom(
                  fixedSize: const Size(44, 44),
                  backgroundColor:
                      state.isLoading || valor.text.trim().isNotEmpty
                          ? AppColors.orange
                          : AppColors.surfaceGrey,
                  foregroundColor:
                      state.isLoading || valor.text.trim().isNotEmpty
                          ? AppColors.onOrange
                          : AppColors.placeholder,
                ),
                onPressed: state.isLoading ? state.stopGeneration : _send,
                icon: AnimatedSwitcher(
                  duration: ritmo(context, 160),
                  transitionBuilder: (child, animation) =>
                      ScaleTransition(scale: animation, child: child),
                  child: Icon(
                    state.isLoading
                        ? Icons.stop_rounded
                        : Icons.arrow_upward_rounded,
                    key: ValueKey(state.isLoading), size: 22)),
              ),
            ),
          ]),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
              child: ElegirFuentes(
                  state: state,
                  conversationId: widget.conversationId,
                  aFondo: _aFondo,
                  alCambiar: (v) => setState(() => _aFondo = v)),
            ),
        ]),
        ),
      ),
    );
  }
}
