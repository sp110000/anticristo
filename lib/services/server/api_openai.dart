// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/server/api_openai.dart
//
// Traducción entre la API de OpenAI y el texto que entiende un modelo local:
// parámetros, herramientas (`tools`) y sus llamadas. Lógica pura.
//
// La API NO ejecuta herramientas: el modelo pide una llamada y la ejecuta el
// programa que se ha conectado (Cline, Continue, OpenCode…), con sus permisos.

import 'dart:convert';

import '../chat_template.dart';
import '../generation_coordinator.dart';

class ApiOpenAi {
  /// Texto de un mensaje: cadena o lista de partes `{type:text, text}`.
  static String texto(Object? content) {
    if (content is String) return content;
    if (content is List) {
      return content
          .whereType<Map>()
          .where((p) => p['type'] == 'text')
          .map((p) => '${p['text'] ?? ''}')
          .join('\n');
    }
    return '';
  }

  /// Herramientas que se ofrecen al modelo (ninguna con `tool_choice: none`).
  static List<Map> herramientas(Map<String, dynamic> cuerpo) =>
      cuerpo['tool_choice'] == 'none'
          ? const []
          : [
              for (final t in (cuerpo['tools'] as List? ?? const []).whereType<Map>())
                if (t['function'] case final Map f when f['name'] is String) f
            ];

  static List<TemplateTurn> turnos(Map<String, dynamic> cuerpo) {
    final out = <TemplateTurn>[];
    void anade(String rol, String t) {
      if (t.trim().isEmpty) return;
      // Varias respuestas de herramientas seguidas forman un solo turno: hay
      // plantillas que exigen alternar persona y asistente.
      if (rol == 'user' && out.isNotEmpty && out.last.role == 'user') {
        out.last = TemplateTurn('user', '${out.last.content}\n$t');
      } else {
        out.add(TemplateTurn(rol, t));
      }
    }

    for (final m in (cuerpo['messages'] as List? ?? const []).whereType<Map>()) {
      switch (m['role']) {
        case 'system' || 'developer':
          anade('system', texto(m['content']));
        case 'assistant':
          anade('assistant', [
            texto(m['content']),
            for (final c in (m['tool_calls'] as List? ?? const []).whereType<Map>())
              if (c['function'] case final Map f)
                '<tool_call>\n${jsonEncode({'name': f['name'], 'arguments': _objeto(f['arguments'])})}\n</tool_call>'
          ].where((t) => t.trim().isNotEmpty).join('\n'));
        case 'tool' || 'function':
          anade('user', '<tool_response>\n${texto(m['content'])}\n</tool_response>');
        default:
          anade('user', texto(m['content']));
      }
    }
    final h = herramientas(cuerpo);
    final extra = [
      if (h.isNotEmpty) _instrucciones(h, cuerpo['tool_choice']),
      if (_pideJson(cuerpo['response_format'] as Map?) case final t?) t,
    ].join('\n\n');
    if (extra.isNotEmpty && out.isNotEmpty) {
      out.first.role == 'system'
          ? out.first = TemplateTurn('system', '${out.first.content}\n\n$extra')
          : out.insert(0, TemplateTurn('system', extra));
    }
    return out;
  }

  static Object? _objeto(Object? argumentos) {
    if (argumentos is! String) return argumentos ?? const {};
    try {
      return jsonDecode(argumentos);
    } on FormatException {
      return argumentos;
    }
  }

  // Formato de Hermes, con el que se han entrenado Qwen y otras familias.
  static String _instrucciones(List<Map> h, Object? eleccion) {
    final obligada = switch (eleccion) {
      {'function': {'name': final String n}} => n,
      _ => null,
    };
    return '# Tools\n\nYou may call one or more functions to assist with the user query.\n\n'
        'You are provided with function signatures within <tools></tools> XML tags:\n<tools>\n'
        '${h.map((f) => jsonEncode({'type': 'function', 'function': f})).join('\n')}\n</tools>\n\n'
        'For each function call, return a json object with function name and arguments within '
        '<tool_call></tool_call> XML tags:\n<tool_call>\n'
        '{"name": <function-name>, "arguments": <args-json-object>}\n</tool_call>'
        '${obligada != null ? '\n\nYou must call the function $obligada.' : eleccion == 'required' ? '\n\nYou must call at least one function.' : ''}';
  }

  static GenerationOptions opciones(Map<String, dynamic> cuerpo, GenerationUsage uso) {
    double? n(String k) => (cuerpo[k] as num?)?.toDouble();
    final parada = cuerpo['stop'];
    return GenerationOptions(
      // Sin tope pedido, hasta que el modelo acabe (el motor lo ajusta a la
      // ventana): con el tope del chat, un archivo largo quedaría a medias.
      maxTokens: ((cuerpo['max_completion_tokens'] ?? cuerpo['max_tokens']) as num?)?.toInt() ?? 8192,
      temperature: n('temperature'),
      topP: n('top_p'),
      seed: (cuerpo['seed'] as num?)?.toInt(),
      // Repetir es normal en código y en los argumentos de una herramienta.
      repeatPenalty: n('repeat_penalty') ?? (herramientas(cuerpo).isEmpty ? null : 1.0),
      stop: [
        // El resultado lo pone el programa conectado, no el modelo.
        if (herramientas(cuerpo).isNotEmpty) '<tool_response>',
        if (parada is String && parada.isNotEmpty) parada,
        if (parada is List) ...parada.whereType<String>().where((s) => s.isNotEmpty),
      ],
      usage: uso,
      nativa: nativa(cuerpo),
    );
  }

  /// La petición para el motor que habla con cada modelo en su formato, o `null` si no
  /// hay herramientas ni se pide JSON: ahí el prompt de siempre ya es el suyo.
  static ConversacionNativa? nativa(Map<String, dynamic> cuerpo) {
    final h = herramientas(cuerpo);
    final formato = cuerpo['response_format'] as Map?;
    final json = switch (formato?['type']) {
      'json_schema' => (formato!['json_schema'] as Map?)?['schema'] ?? const {'type': 'object'},
      'json_object' => const {'type': 'object'},
      _ => null,
    };
    final entrada = (cuerpo['messages'] as List? ?? const []).whereType<Map>().toList();
    final conHistoria = entrada.any((m) => m['role'] == 'tool' || m['tool_calls'] is List);
    if (h.isEmpty && json == null && !conHistoria) return null;

    // Las plantillas suelen admitir un solo mensaje de sistema, y el primero.
    final sistema = <String>[], resto = <Map>[];
    for (final m in entrada) {
      final esSistema = m['role'] == 'system' || m['role'] == 'developer';
      if (esSistema && resto.isEmpty) {
        sistema.add(texto(m['content']));
      } else {
        resto.add({
          ...m,
          if (esSistema) 'role': 'user',
          if (m['content'] is List) 'content': texto(m['content']),
        });
      }
    }
    if (resto.isEmpty) return null;
    if (_pideJson(formato) case final t?) sistema.add(t);
    final eleccion = cuerpo['tool_choice'];
    return ConversacionNativa(jsonEncode({
      'messages': [
        if (sistema.any((t) => t.trim().isNotEmpty))
          {'role': 'system', 'content': sistema.where((t) => t.trim().isNotEmpty).join('\n\n')},
        ...resto,
      ],
      if (h.isNotEmpty) 'tools': [for (final f in h) {'type': 'function', 'function': f}],
      if (h.isNotEmpty && eleccion != null) 'tool_choice': eleccion,
      if (cuerpo['parallel_tool_calls'] is bool) 'parallel_tool_calls': cuerpo['parallel_tool_calls'],
      if ((cuerpo['chat_template_kwargs'] as Map?)?['enable_thinking'] case final bool b) 'enable_thinking': b,
      // Con herramientas la gramática es la de las llamadas.
      if (h.isEmpty && json != null) 'json_schema': json,
    }));
  }

  static String? _pideJson(Map? formato) => switch (formato?['type']) {
        'json_object' => 'Reply with a single valid JSON value and nothing else.',
        'json_schema' => 'Reply with a single valid JSON value and nothing else.\n'
            'It must follow this JSON Schema: ${jsonEncode((formato!['json_schema'] as Map?)?['schema'])}',
        _ => null,
      };
}

/// Separa el texto de las llamadas a herramientas mientras se genera.
class LectorLlamadas {
  /// Nombres ofrecidos y sus parámetros (JSON Schema).
  final Map<String, Map> _ofrecidas;
  LectorLlamadas(List<Map> herramientas)
      : _ofrecidas = {
          for (final h in herramientas)
            h['name'] as String: ((h['parameters'] as Map?)?['properties'] as Map?) ?? const {}
        };

  static const _abre = '<tool_call>', _cierra = '</tool_call>';
  var _pendiente = '';
  final llamadas = <({String nombre, String argumentos})>[];

  /// Añade [trozo] y devuelve el texto que ya se puede enseñar.
  String leer(String trozo) {
    if (_ofrecidas.isEmpty) return trozo;
    _pendiente += trozo;
    final t = _leer();
    _linea = '$_linea$t'.split('\n').last;
    return t;
  }

  String _leer() {
    final salida = StringBuffer();
    while (true) {
      final i = _pendiente.indexOf(_abre);
      final s = _suelta('$_linea$salida'.split('\n').last.trim().isEmpty);
      if (s >= 0 && (i < 0 || s < i)) {
        salida.write(_pendiente.substring(0, s));
        _pendiente = _pendiente.substring(s);
        return '$salida';
      }
      if (i < 0) {
        // Lo que podría ser el principio de la marca se retiene.
        var n = _abre.length - 1;
        while (n > 0 && !_pendiente.endsWith(_abre.substring(0, n))) {
          n--;
        }
        final corte = _pendiente.length - n;
        salida.write(_pendiente.substring(0, corte));
        _pendiente = _pendiente.substring(corte);
        return '$salida';
      }
      final f = _pendiente.indexOf(_cierra, i);
      if (f < 0) {
        salida.write(_pendiente.substring(0, i));
        _pendiente = _pendiente.substring(i);
        return '$salida';
      }
      final bloque = _pendiente.substring(i + _abre.length, f);
      salida.write(_pendiente.substring(0, i));
      // Lo que no se entiende se devuelve tal cual: ocultarlo sería peor.
      if (!_llamada(bloque)) salida.write('$_abre$bloque$_cierra');
      _pendiente = _pendiente.substring(f + _cierra.length);
    }
  }

  /// Lo que quedaba al terminar. Un modelo pequeño puede no cerrar la última
  /// marca.
  String terminar() {
    final p = _pendiente;
    _pendiente = '';
    if (p.startsWith(_abre) && _llamada(p.substring(_abre.length))) return '';
    return _sinMarca(p) ? '' : p;
  }

  /// La línea a medias que ya se ha enseñado.
  var _linea = '';

  /// Qwen 2.5 Coder y otros escriben la llamada sin la marca: el objeto suelto o
  /// en un bloque de código. Dónde empieza algo que puede serlo, o -1.
  int _suelta(bool alPrincipio) {
    for (final m in RegExp(r'^[ \t]*(?=`|\{)', multiLine: true).allMatches(_pendiente)) {
      if (m.start == 0 && !alPrincipio) continue;
      final corto = _pendiente.substring(m.end, m.end + 200 > _pendiente.length ? null : m.end + 200)
          .replaceAll(RegExp(r'\s'), '');
      for (final cerca in const ['', '```', '```json', '```tool_call']) {
        for (final n in _ofrecidas.keys) {
          final e = '$cerca{"name":"$n",';
          if (corto.startsWith(e) || e.startsWith(corto)) return m.end;
        }
      }
    }
    return -1;
  }

  /// Solo si la respuesta acaba ahí y no hay nada más que llamadas: un ejemplo
  /// en medio de una explicación no es una orden.
  bool _sinMarca(String t) {
    final antes = llamadas.length;
    var resto = t.trim();
    while (resto.isNotEmpty) {
      final m = RegExp(r'^```(?:json|tool_call)?\s*(?=\{)').firstMatch(resto);
      if (m != null) resto = resto.substring(m.end);
      final fin = _finObjeto(resto);
      if (fin < 0 || !_soloLlamada(resto.substring(0, fin))) {
        llamadas.length = antes;
        return false;
      }
      resto = resto.substring(fin).trimLeft();
      if (m != null && resto.startsWith('```')) resto = resto.substring(3).trimLeft();
    }
    return llamadas.length > antes;
  }

  bool _soloLlamada(String objeto) {
    try {
      final j = jsonDecode(objeto);
      return j is Map && j.length == 2 && j['name'] is String &&
          (j.containsKey('arguments') || j.containsKey('parameters')) && _llamada(objeto);
    } on FormatException {
      return false;
    }
  }

  static int _finObjeto(String t) {
    if (!t.startsWith('{')) return -1;
    var hondo = 0, texto = false;
    for (var i = 0; i < t.length; i++) {
      final c = t[i];
      if (texto) {
        if (c == r'\') i++;
        if (c == '"') texto = false;
      } else if (c == '"') {
        texto = true;
      } else if (c == '{') {
        hondo++;
      } else if (c == '}' && --hondo == 0) {
        return i + 1;
      }
    }
    return -1;
  }

  bool _llamada(String bloque) {
    final b = bloque.trim();
    // Qwen3.5 y posteriores: <function=x><parameter=y>valor</parameter></function>
    final f = RegExp(r'^<function=([^>\s]+)>').firstMatch(b);
    if (f != null) {
      final tipos = _ofrecidas[f[1]];
      if (tipos == null) return false;
      return _guardar(f[1]!, {
        for (final m in RegExp(r'<parameter=([^>\s]+)>\n?([\s\S]*?)\n?</parameter>').allMatches(b))
          m[1]!: _valor(m[2]!, (tipos[m[1]] as Map?)?['type'])
      });
    }
    try {
      final j = jsonDecode(b);
      if (j is! Map || !_ofrecidas.containsKey(j['name'])) return false;
      final a = j['arguments'] ?? j['parameters'] ?? const {};
      final args = a is String ? jsonDecode(a) : a;
      return args is Map && _guardar(j['name'] as String, args);
    } on FormatException {
      return false;
    }
  }

  bool _guardar(String nombre, Map argumentos) {
    llamadas.add((nombre: nombre, argumentos: jsonEncode(argumentos)));
    return true;
  }

  /// En ese formato todo llega como texto: se convierte según el esquema.
  static Object? _valor(String t, Object? tipo) {
    if (tipo == null || tipo == 'string') return t;
    try {
      return jsonDecode(t.trim());
    } on FormatException {
      return t;
    }
  }
}
