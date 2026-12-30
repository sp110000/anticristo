// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/server/formatos_api.dart
//
// Cómo se cuenta una misma generación en cada API: chat, texto crudo (enlace
// entre equipos) y respuestas (la que usa Codex). El servidor solo mueve bytes.

import 'dart:convert';

import '../generation_coordinator.dart';
import 'api_openai.dart';

abstract class FormatoApi {
  final int creado = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final String sello = '${DateTime.now().microsecondsSinceEpoch}';

  /// Trozos del flujo (SSE), ya listos para escribir.
  List<String> empezar();
  List<String> texto(String t);
  List<String> acabar(LectorLlamadas l, GenerationUsage uso);
  List<String> error(String mensaje);

  /// La respuesta de una vez.
  Map<String, dynamic> completa(String texto, LectorLlamadas l, GenerationUsage uso);

  static String datos(Object j) => 'data: ${jsonEncode(j)}\n\n';
}

class FormatoChat extends FormatoApi {
  /// Texto sin conversación (`/v1/completions`).
  final bool crudo;

  /// El programa pide las medidas al final del flujo.
  final bool conUso;
  FormatoChat({this.crudo = false, this.conUso = false});

  String get _id => 'chatcmpl-$sello';

  static Map<String, dynamic> _uso(GenerationUsage u) => {
        if (u.promptTokens case final n?) 'prompt_tokens': n,
        'completion_tokens': u.completionTokens,
        if (u.promptTokens case final n?) 'total_tokens': n + (u.completionTokens ?? 0),
      };

  static String _motivo(LectorLlamadas l, GenerationUsage u) =>
      l.llamadas.isNotEmpty ? 'tool_calls' : u.truncated ? 'length' : 'stop';

  List<Map<String, dynamic>> _llamadas(LectorLlamadas l) => [
        for (final (i, x) in l.llamadas.indexed)
          {
            'id': 'call_${sello}_$i',
            'type': 'function',
            'function': {'name': x.nombre, 'arguments': x.argumentos},
          }
      ];

  String _trozo(Map<String, dynamic> delta, {String? fin, GenerationUsage? uso}) => FormatoApi.datos({
        'id': _id,
        'object': crudo ? 'text_completion' : 'chat.completion.chunk',
        'created': creado,
        'model': 'vierordt',
        'choices': [
          {'index': 0, if (crudo) 'text': delta['content'] ?? '' else 'delta': delta, 'finish_reason': fin},
        ],
        if (crudo && uso != null) 'usage': _uso(uso),
      });

  @override
  List<String> empezar() => crudo ? const [] : [_trozo({'role': 'assistant'})];
  @override
  List<String> texto(String t) => [_trozo({'content': t})];
  @override
  List<String> acabar(LectorLlamadas l, GenerationUsage uso) => [
        if (l.llamadas.isNotEmpty)
          _trozo({
            'tool_calls': [for (final (i, x) in _llamadas(l).indexed) {'index': i, ...x}]
          }),
        _trozo({}, fin: _motivo(l, uso), uso: uso),
        if (conUso && !crudo)
          FormatoApi.datos({
            'id': _id, 'object': 'chat.completion.chunk', 'created': creado, //
            'model': 'vierordt', 'choices': const [], 'usage': _uso(uso),
          }),
        'data: [DONE]\n\n',
      ];
  @override
  List<String> error(String mensaje) =>
      [FormatoApi.datos({'error': {'message': mensaje, 'type': 'vierordt_error'}})];

  @override
  Map<String, dynamic> completa(String texto, LectorLlamadas l, GenerationUsage uso) => {
        'id': _id,
        'object': crudo ? 'text_completion' : 'chat.completion',
        'created': creado,
        'model': 'vierordt',
        'choices': [
          {
            'index': 0,
            if (crudo)
              'text': texto
            else
              'message': {
                'role': 'assistant',
                'content': l.llamadas.isNotEmpty && texto.trim().isEmpty ? null : texto,
                if (l.llamadas.isNotEmpty) 'tool_calls': _llamadas(l),
              },
            'finish_reason': _motivo(l, uso),
          },
        ],
        'usage': _uso(uso),
      };
}
