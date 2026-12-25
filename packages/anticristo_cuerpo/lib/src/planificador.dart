// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:convert';
import 'dart:io';

import 'ficha.dart';
import 'mision.dart';

/// Pregunta a un modelo. Recibe los mensajes (`role`, `content`) y devuelve su respuesta.
typedef Modelo = Future<String> Function(List<Map<String, String>> mensajes);

class Plan {
  const Plan({this.mision, this.noPuedo, this.errores = const [], required this.intentos});
  final Mision? mision;

  /// El modelo dice que el encargo no se puede hacer con esta máquina, y por qué.
  final String? noPuedo;
  final List<String> errores;
  final int intentos;
}

/// Convierte lo que pide una persona en una misión comprobada. El modelo solo escribe el plan:
/// no lo ejecuta, no puede cambiar la ficha y no ve cómo se mueve la máquina.
class Planificador {
  Planificador(this.f, this.modelo, {this.intentosMax = 4, this.biblioteca});

  final Ficha f;
  final Modelo modelo;
  final int intentosMax;
  final String? biblioteca;

  String get instrucciones {
    String n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
    final t = f.tipo, vuela = t.vuela;
    return '''
Preparas la misión de una máquina: ${f.nombre} (${t.name}). Tú no la mueves: escribes un plan en JSON, un programa lo comprueba y una persona lo aprueba.

La base está en x=0, y=0. x son metros hacia el este (negativo: oeste). y son metros hacia el norte (negativo: sur).
Zona permitida, por sus esquinas: ${f.zona.map((p) => '(${n(p.$1)}, ${n(p.$2)})').join(' ')}. Deja siempre ${n(f.margen)} m hasta el borde.
${f.prohibidas.isEmpty ? '' : 'Zonas prohibidas, también por el camino en línea recta entre dos puntos: ${f.prohibidas.map((c) => 'a menos de ${n(c.$3 + f.margen)} m de (${n(c.$1)}, ${n(c.$2)})').join('; ')}.\n'}${vuela ? 'Altura: de ${n(f.alturaMin)} a ${n(f.alturaMax)} m sobre la base.\n' : ''}Velocidad: normal ${n(f.velocidad)} m/s, máxima ${n(f.velocidadMax)} m/s.

Pasos que existen, y ninguno más:
${[
      if (vuela) '{"accion":"despegar","altura":metros}  (siempre el primero)',
      '{"accion":"ir","x":metros,"y":metros${vuela ? ',"altura":metros' : ''},"velocidad":m/s}  (en línea recta)',
      '{"accion":"esperar","segundos":número}  (${t.puedeParar ? 'quieto' : 'dando vueltas'})',
      '{"accion":"volver"}  (en línea recta a la base${vuela ? ', y aterriza' : ''}; solo al final)',
      if (t == Tipo.dron) '{"accion":"aterrizar"}  (baja donde esté; solo al final)',
      if (!vuela) '{"accion":"parar"}  (solo al final)',
    ].join('\n')}

Responde solo con un objeto JSON: {"motivo":"una frase","pasos":[...]}
Si el encargo pide algo que estos pasos no pueden hacer, o salirse de los límites, no lo arregles por tu cuenta: responde {"no_puedo":"por qué"}''';
  }

  Future<Plan> planea(String encargo, {double bateria = 1}) async {
    final mensajes = [
      {'role': 'system', 'content': instrucciones},
      {'role': 'user', 'content': encargo.length > 2000 ? encargo.substring(0, 2000) : encargo},
    ];
    var errores = <String>[];
    for (var i = 1; i <= intentosMax; i++) {
      final r = await modelo(mensajes);
      final j = _objeto(r);
      final no = j?['no_puedo'];
      if (no is String && no.trim().isNotEmpty && !j!.containsKey('pasos')) {
        return Plan(noPuedo: no.trim(), intentos: i);
      }
      if (j == null) {
        errores = ['No hay un objeto JSON completo en la respuesta.'];
      } else {
        final (m, e) = Mision.lee(jsonEncode(j), f, bateria: bateria, biblioteca: biblioteca);
        if (m != null) return Plan(mision: m, intentos: i);
        errores = e;
      }
      // Solo el último intento: arrastrarlos todos llena la memoria del modelo de errores.
      mensajes
        ..removeRange(2, mensajes.length)
        ..add({'role': 'assistant', 'content': j == null ? r.substring(0, r.length.clamp(0, 1500)) : jsonEncode(j)})
        ..add({
          'role': 'user',
          'content': 'El plan no vale:\n${errores.take(6).map((e) => '- $e').join('\n')}\n'
              'Corrige eso y devuelve el objeto JSON entero.',
        });
    }
    return Plan(errores: errores, intentos: intentosMax);
  }

  /// El último objeto completo: los modelos que razonan escriben borradores antes.
  static Map<String, Object?>? _objeto(String s) {
    Map<String, Object?>? bueno;
    for (var i = s.indexOf('{'); i >= 0 && i < s.length; i = s.indexOf('{', i)) {
      var hondo = 0, texto = false, fin = -1;
      for (var k = i; k < s.length; k++) {
        final c = s[k];
        if (texto) {
          if (c == r'\') {
            k++;
          } else if (c == '"') {
            texto = false;
          }
        } else if (c == '"') {
          texto = true;
        } else if (c == '{') {
          hondo++;
        } else if (c == '}' && --hondo == 0) {
          fin = k + 1;
          break;
        }
      }
      if (fin < 0) {
        i++;
        continue;
      }
      try {
        final j = jsonDecode(s.substring(i, fin));
        if (j is Map<String, Object?> && (j.containsKey('pasos') || j.containsKey('no_puedo'))) bueno = j;
        i = fin;
      } on FormatException {
        i++;
      }
    }
    return bueno;
  }
}

/// Un modelo servido en este mismo equipo con la API compatible con OpenAI: la de Anticristo
/// (`anticristo-code serve`) o cualquier otra. Va en otro proceso: si se cae, no se lleva nada.
Modelo modeloLocal(Uri base, {String? clave, String modelo = 'anticristo'}) {
  if (!(InternetAddress.tryParse(base.host)?.isLoopback ?? base.host == 'localhost')) {
    throw ArgumentError('El modelo tiene que estar en este equipo.');
  }
  return (mensajes) async {
    final c = HttpClient()..findProxy = (_) => 'DIRECT';
    try {
      final q = await c.postUrl(base.resolve('${base.path.endsWith('/') ? base.path : '${base.path}/'}chat/completions'));
      q.headers.contentType = ContentType.json;
      if (clave != null) q.headers.set('authorization', 'Bearer $clave');
      q.write(jsonEncode({
        'model': modelo,
        'messages': mensajes,
        'temperature': 0,
        'max_tokens': 1500,
        'response_format': {'type': 'json_object'},
      }));
      final r = await q.close();
      final t = await r.transform(utf8.decoder).join();
      if (r.statusCode != 200) throw HttpException('El modelo respondió ${r.statusCode}: $t');
      return ((jsonDecode(t) as Map)['choices'] as List).first['message']['content'] as String? ?? '';
    } finally {
      c.close(force: true);
    }
  };
}
