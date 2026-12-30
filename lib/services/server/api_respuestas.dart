// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/server/api_respuestas.dart
//
// `POST /v1/responses`, la API que usa Codex. La petición se traduce a la de chat
// y de ahí sale el mismo prompt; aquí solo cambia la forma de contarlo.
//
// No se guarda ninguna conversación: el programa manda todo cada vez, y
// `previous_response_id` se rechaza en vez de contestar sin contexto.

import 'dart:convert';

import '../generation_coordinator.dart';
import 'api_openai.dart';
import 'formatos_api.dart';

class ApiRespuestas {
  /// Herramientas de texto libre (`type: custom`, como el parche de Codex): al
  /// modelo se le ofrecen con un solo parámetro.
  final Set<String> libres;

  /// Nombre que ve el modelo → (espacio, nombre) de las agrupadas.
  final Map<String, (String, String)> agrupadas;

  /// La misma petición en la forma de `/v1/chat/completions`.
  final Map<String, dynamic> chat;
  ApiRespuestas._(this.libres, this.agrupadas, this.chat);

  factory ApiRespuestas.leer(Map<String, dynamic> c) {
    if (c['previous_response_id'] != null) {
      throw const FormatException('Este servidor no guarda conversaciones: manda todos los '
          'mensajes en «input» en vez de «previous_response_id».');
    }
    final libres = <String>{}, agrupadas = <String, (String, String)>{};
    final tools = <Map<String, dynamic>>[];
    void ofrece(Map t, [String? espacio]) {
      final n = t['name'];
      if (t['type'] == 'namespace' && t['tools'] is List) {
        for (final x in (t['tools'] as List).whereType<Map>()) {
          ofrece(x, '$n');
        }
        return;
      }
      if (n is! String || t['type'] != 'function' && t['type'] != 'custom') return;
      final visto = espacio == null || espacio == 'null' ? n : '$espacio.$n';
      if (espacio != null) agrupadas[visto] = (espacio, n);
      final libre = t['type'] == 'custom';
      if (libre) libres.add(visto);
      tools.add({
        'type': 'function',
        'function': {
          'name': visto,
          if (t['description'] != null) 'description': t['description'],
          'parameters': libre
              ? {
                  'type': 'object',
                  'properties': {'input': {'type': 'string', 'description': 'The full text for this tool.'}},
                  'required': ['input'],
                }
              : t['parameters'] ?? const {'type': 'object', 'properties': {}},
        },
      });
    }

    for (final t in (c['tools'] as List? ?? const []).whereType<Map>()) {
      ofrece(t);
    }
    final formato = (c['text'] as Map?)?['format'];
    final eleccion = c['tool_choice'];
    return ApiRespuestas._(libres, agrupadas, {
      'messages': [
        if (c['instructions'] case final String i when i.isNotEmpty) {'role': 'system', 'content': i},
        ..._mensajes(c['input'], libres),
      ],
      if (tools.isNotEmpty) 'tools': tools,
      if (eleccion is String) 'tool_choice': eleccion,
      if (eleccion is Map && eleccion['name'] is String)
        'tool_choice': {'type': 'function', 'function': {'name': eleccion['name']}},
      if (formato is Map && formato['type'] == 'json_schema')
        'response_format': {'type': 'json_schema', 'json_schema': {'schema': formato['schema']}},
      if (formato is Map && formato['type'] == 'json_object') 'response_format': {'type': 'json_object'},
      if (c['max_output_tokens'] is num) 'max_tokens': c['max_output_tokens'],
      for (final k in ['temperature', 'top_p', 'seed', 'stop', 'stream'])
        if (c[k] != null) k: c[k],
    });
  }

  static String _texto(Object? x) {
    if (x is String) return x;
    if (x is List) {
      return x.whereType<Map>().map((p) => p['text'] ?? p['refusal']).whereType<String>().join('\n');
    }
    return x == null ? '' : jsonEncode(x);
  }

  static List<Map<String, dynamic>> _mensajes(Object? input, Set<String> libres) {
    if (input is String) return [{'role': 'user', 'content': input}];
    final out = <Map<String, dynamic>>[];
    void llama(String nombre, Object? argumentos) {
      final f = {'type': 'function', 'function': {'name': nombre, 'arguments': argumentos}};
      // Lo que dijo y lo que llamó en la misma vuelta es un solo turno.
      if (out.isNotEmpty && out.last['role'] == 'assistant') {
        out.last['tool_calls'] = [...(out.last['tool_calls'] as List? ?? const []), f];
      } else {
        out.add({'role': 'assistant', 'content': '', 'tool_calls': [f]});
      }
    }

    for (final m in (input as List? ?? const []).whereType<Map>()) {
      switch (m['type'] ?? 'message') {
        case 'message':
          out.add({'role': m['role'] ?? 'user', 'content': _texto(m['content'])});
        case 'function_call':
          final e = m['namespace'];
          llama(e is String ? '$e.${m['name']}' : '${m['name']}', m['arguments']);
        case 'custom_tool_call':
          llama('${m['name']}', {'input': m['input']});
        case 'function_call_output' || 'custom_tool_call_output':
          out.add({'role': 'tool', 'content': _texto(m['output'])});
        // El razonamiento de otro modelo (cifrado) no le dice nada a este.
      }
    }
    return out;
  }
}

class FormatoRespuestas extends FormatoApi {
  final ApiRespuestas peticion;
  FormatoRespuestas(this.peticion);

  int _n = 0;
  final _dicho = StringBuffer();
  bool _abierto = false;

  String get _id => 'resp_$sello';
  String get _idTexto => 'msg_$sello';

  String _evento(String tipo, Map<String, dynamic> j) =>
      'event: $tipo\ndata: ${jsonEncode({'type': tipo, 'sequence_number': _n++, ...j})}\n\n';

  Map<String, dynamic> _respuesta(String estado, List<Map<String, dynamic>> salida,
          {GenerationUsage? uso, String? error}) =>
      {
        'id': _id,
        'object': 'response',
        'created_at': creado,
        'status': estado,
        'model': 'vierordt',
        'output': salida,
        'error': error == null ? null : {'code': 'server_error', 'message': error},
        'incomplete_details': estado == 'incomplete' ? {'reason': 'max_output_tokens'} : null,
        'parallel_tool_calls': true,
        'store': false,
        'usage': uso == null
            ? null
            : {
                'input_tokens': uso.promptTokens ?? 0,
                'input_tokens_details': {'cached_tokens': 0},
                'output_tokens': uso.completionTokens ?? 0,
                'output_tokens_details': {'reasoning_tokens': 0},
                'total_tokens': (uso.promptTokens ?? 0) + (uso.completionTokens ?? 0),
              },
      };

  Map<String, dynamic> _parte(String t) => {'type': 'output_text', 'text': t, 'annotations': const []};
  Map<String, dynamic> _mensaje(String t, String estado) => {
        'id': _idTexto,
        'type': 'message',
        'status': estado,
        'role': 'assistant',
        'content': [if (estado == 'completed') _parte(t)],
      };

  List<Map<String, dynamic>> _llamadas(LectorLlamadas l) => [
        for (final (i, x) in l.llamadas.indexed)
          if (peticion.libres.contains(x.nombre))
            {
              'id': 'ctc_${sello}_$i', 'type': 'custom_tool_call', 'status': 'completed',
              'call_id': 'call_${sello}_$i', 'name': peticion.agrupadas[x.nombre]?.$2 ?? x.nombre,
              if (peticion.agrupadas[x.nombre]?.$1 case final e?) 'namespace': e,
              'input': _entrada(x.argumentos),
            }
          else
            {
              'id': 'fc_${sello}_$i', 'type': 'function_call', 'status': 'completed',
              'call_id': 'call_${sello}_$i', 'name': peticion.agrupadas[x.nombre]?.$2 ?? x.nombre,
              if (peticion.agrupadas[x.nombre]?.$1 case final e?) 'namespace': e,
              'arguments': x.argumentos,
            }
      ];

  static String _entrada(String argumentos) {
    final j = jsonDecode(argumentos);
    final v = j is Map ? j['input'] ?? j.values.firstOrNull : j;
    return v is String ? v : jsonEncode(v);
  }

  @override
  List<String> empezar() => [
        _evento('response.created', {'response': _respuesta('in_progress', const [])}),
        _evento('response.in_progress', {'response': _respuesta('in_progress', const [])}),
      ];

  @override
  List<String> texto(String t) {
    // Los saltos sueltos antes de una llamada no son un mensaje.
    if (!_abierto && t.trim().isEmpty) return const [];
    _dicho.write(t);
    final abre = !_abierto;
    _abierto = true;
    return [
      if (abre) ...[
        _evento('response.output_item.added', {'output_index': 0, 'item': _mensaje('', 'in_progress')}),
        _evento('response.content_part.added',
            {'item_id': _idTexto, 'output_index': 0, 'content_index': 0, 'part': _parte('')}),
      ],
      _evento('response.output_text.delta',
          {'item_id': _idTexto, 'output_index': 0, 'content_index': 0, 'delta': t}),
    ];
  }

  @override
  List<String> acabar(LectorLlamadas l, GenerationUsage uso) {
    final t = '$_dicho', llamadas = _llamadas(l);
    final salida = [if (_abierto) _mensaje(t, 'completed'), ...llamadas];
    final estado = uso.truncated && llamadas.isEmpty ? 'incomplete' : 'completed';
    return [
      if (_abierto) ...[
        _evento('response.output_text.done',
            {'item_id': _idTexto, 'output_index': 0, 'content_index': 0, 'text': t}),
        _evento('response.content_part.done',
            {'item_id': _idTexto, 'output_index': 0, 'content_index': 0, 'part': _parte(t)}),
        _evento('response.output_item.done', {'output_index': 0, 'item': _mensaje(t, 'completed')}),
      ],
      for (final (i, x) in llamadas.indexed) ...() {
        final n = i + (_abierto ? 1 : 0);
        final libre = x['type'] == 'custom_tool_call';
        final clave = libre ? 'input' : 'arguments';
        final base = libre ? 'response.custom_tool_call_input' : 'response.function_call_arguments';
        return [
          _evento('response.output_item.added',
              {'output_index': n, 'item': {...x, 'status': 'in_progress', clave: ''}}),
          _evento('$base.delta', {'item_id': x['id'], 'output_index': n, 'delta': x[clave]}),
          _evento('$base.done', {'item_id': x['id'], 'output_index': n, clave: x[clave]}),
          _evento('response.output_item.done', {'output_index': n, 'item': x}),
        ];
      }(),
      _evento('response.$estado', {'response': _respuesta(estado, salida, uso: uso)}),
    ];
  }

  @override
  List<String> error(String mensaje) =>
      [_evento('response.failed', {'response': _respuesta('failed', const [], error: mensaje)})];

  @override
  Map<String, dynamic> completa(String texto, LectorLlamadas l, GenerationUsage uso) {
    final llamadas = _llamadas(l);
    return _respuesta(uso.truncated && llamadas.isEmpty ? 'incomplete' : 'completed',
        [if (texto.trim().isNotEmpty) _mensaje(texto, 'completed'), ...llamadas], uso: uso);
  }
}
