// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/message_bubble.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart';
import '../app_colors.dart';
import '../models/message.dart';
import '../screens/documento_screen.dart';
import '../services/database_service.dart';
import '../services/documentos/citador.dart';
import '../services/voz/voz.dart';
import 'code_block.dart';
import 'enlace.dart';
import 'source_citations.dart';
import 'streaming_dots.dart';
import 'vierordt_logo.dart';

class MessageBubble extends StatelessWidget {
  final ChatMessage message;

  /// La respuesta se está generando: el oso del avatar se anima.
  final bool streaming;
  const MessageBubble(
      {super.key, required this.message, this.streaming = false});

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == MessageRole.user;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!isUser) _avatar(),
          if (!isUser) const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment:
                  isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.78),
                  decoration: BoxDecoration(
                    color: isUser ? AppColors.userBubble : AppColors.aiBubble,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16),
                      topRight: const Radius.circular(16),
                      bottomLeft: Radius.circular(isUser ? 16 : 4),
                      bottomRight: Radius.circular(isUser ? 4 : 16),
                    ),
                    border:
                        isUser ? null : Border.all(color: AppColors.divider),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (message.content.isNotEmpty)
                        MarkdownBody(
                          data: message.content,
                          selectable: false,
                          // Nunca se pide una imagen a la red: una respuesta
                          // podría usar su dirección para sacar datos.
                          sizedImageBuilder: (c) => Text(c.alt ?? ''),
                          onTapLink: (_, url, __) =>
                              url != null && url.startsWith('fuente:')
                                  ? _abrirFuente(context, url)
                                  : mostrarEnlace(context, url),
                          builders: {'pre': CodeBlockBuilder()},
                          styleSheet: MarkdownStyleSheet(
                            // Código en línea con la letra empaquetada: la
                            // «monospace» genérica no existe en web sin red.
                            code: const TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 12.5,
                              color: AppColors.text,
                              backgroundColor: AppColors.surfaceGrey,
                            ),
                            // El bloque lo dibuja CodeBlock: sin marco extra.
                            codeblockPadding: EdgeInsets.zero,
                            codeblockDecoration: const BoxDecoration(),
                            p: TextStyle(
                              color: isUser ? Colors.black : AppColors.text,
                              fontSize: 14,
                              height: 1.5,
                            ),
                            strong: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isUser ? Colors.black87 : AppColors.teal,
                            ),
                            listBullet: TextStyle(
                              color: isUser ? Colors.black54 : AppColors.teal,
                            ),
                            h3: TextStyle(
                              color: isUser ? Colors.black : AppColors.text,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              height: 2,
                            ),
                          ),
                        ),
                      if (message.isStreaming) ...[
                        const SizedBox(height: 6),
                        const StreamingDots(),
                      ],
                    ],
                  ),
                ),
                if (!isUser &&
                    message.sources != null &&
                    message.sources!.isNotEmpty)
                  SourceCitations(message: message),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      DateFormat('HH:mm').format(message.timestamp),
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 10),
                    ),
                    // Copiar la respuesta entera (Markdown incluido).
                    if (!isUser &&
                        !message.isStreaming &&
                        message.content.isNotEmpty)
                      if (vozDisponible)
                        ValueListenableBuilder<String?>(
                          valueListenable: textoLeyendo,
                          builder: (context, leyendo, _) {
                            final esta = leyendo == sinMarcas(message.content);
                            return IconButton(
                              tooltip: esta
                                  ? 'Detener la lectura'
                                  : 'Leer en voz alta (voz del dispositivo)',
                              visualDensity: VisualDensity.compact,
                              iconSize: 15,
                              color:
                                  esta ? AppColors.orange : AppColors.textMuted,
                              icon: Icon(esta
                                  ? Icons.stop_circle_outlined
                                  : Icons.volume_up_outlined),
                              onPressed: () => esta
                                  ? detenerVoz()
                                  : leerEnVozAlta(sinMarcas(message.content)),
                            );
                          },
                        ),
                    if (!isUser &&
                        !message.isStreaming &&
                        message.content.isNotEmpty)
                      IconButton(
                        tooltip: 'Copiar respuesta',
                        visualDensity: VisualDensity.compact,
                        iconSize: 14,
                        color: AppColors.textMuted,
                        icon: const Icon(Icons.copy_rounded),
                        onPressed: () {
                          Clipboard.setData(
                              ClipboardData(text: sinMarcas(message.content)));
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                            const SnackBar(
                              content: Text('Respuesta copiada'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (isUser) const SizedBox(width: 8),
          if (isUser) _userAvatar(),
        ],
      ),
    );
  }

  /// Marca `[n]`: abre el documento por el fragmento que respalda la frase.
  Future<void> _abrirFuente(BuildContext context, String url) async {
    final n = int.tryParse(url.substring('fuente:'.length));
    final citas =
        await DatabaseService.instance.getMessageCitations(message.id);
    if (!context.mounted) return;
    final c = citas.where((c) => c.numero == n).firstOrNull;
    if (c == null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text('Ese documento ya no está en tus fuentes.')));
    } else {
      await abrirCita(context, c);
    }
  }

  Widget _avatar() => const VierordtLogo(size: 30);

  Widget _userAvatar() => Container(
        width: 30,
        height: 30,
        decoration: const BoxDecoration(
          color: AppColors.black,
          shape: BoxShape.circle,
        ),
        child:
            const Icon(Icons.person_rounded, size: 16, color: AppColors.white),
      );
}
