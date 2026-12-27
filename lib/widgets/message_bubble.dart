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
import 'logo_intelligence.dart';

class MessageBubble extends StatelessWidget {
  final ChatMessage message;

  /// La respuesta se está generando: hasta que hay texto, la cara piensa.
  final bool streaming;
  const MessageBubble(
      {super.key, required this.message, this.streaming = false});

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == MessageRole.user;

    // La persona, en una burbuja a la derecha; la IA, texto a todo el ancho.
    return Padding(
      padding: EdgeInsets.only(bottom: isUser ? 18 : 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (isUser) const SizedBox(width: 48),
          Flexible(
            fit: isUser ? FlexFit.loose : FlexFit.tight,
            child: Column(
              crossAxisAlignment:
                  isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Container(
                  padding: isUser
                      ? const EdgeInsets.symmetric(horizontal: 16, vertical: 11)
                      : EdgeInsets.zero,
                  decoration: isUser
                      ? BoxDecoration(
                          color: AppColors.userBubble,
                          borderRadius: const BorderRadius.only(topLeft: Radius.circular(17), topRight: Radius.circular(17), bottomLeft: Radius.circular(17), bottomRight: Radius.circular(5)))
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!isUser && message.content.isNotEmpty)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: Row(children: [
                            LogoIntelligence(size: 23, animate: false, estado: EstadoCara.contenta),
                            SizedBox(width: 8),
                            Expanded(child: Text('Intelligence', style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 15))),
                          ]),
                        ),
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
                            code: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 12.5,
                              color: AppColors.text,
                              backgroundColor: AppColors.surfaceGrey,
                            ),
                            // El bloque lo dibuja CodeBlock: sin marco extra.
                            codeblockPadding: EdgeInsets.zero,
                            codeblockDecoration: const BoxDecoration(),
                            p: TextStyle(
                              color: AppColors.text,
                              fontSize: 16,
                              height: 1.6,
                            ),
                            strong: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.text,
                            ),
                            listBullet: TextStyle(
                              color: AppColors.textMuted,
                            ),
                            h3: TextStyle(
                              color: AppColors.text,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              height: 1.9,
                            ),
                          ),
                        ),
                      if (message.isStreaming && message.content.isEmpty)
                        Row(children: [
                          const LogoIntelligence(
                              size: 46, estado: EstadoCara.pensando),
                          const SizedBox(width: 12),
                          Text('Pensando…',
                              style: TextStyle(
                                  color: AppColors.textMuted, fontSize: 15)),
                        ]),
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
                      style: TextStyle(
                          color: AppColors.textMuted, fontSize: 11),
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
                              iconSize: 17,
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
                        iconSize: 16,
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
}
