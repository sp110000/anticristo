// Copyright (c) 2026 Santiago Polo Ballesteros. Ver LICENSE.
import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Recuperación léxica en memoria sin embeddings, sin un segundo modelo.
/// Solo se consideran peticiones de la persona, nunca respuestas de herramientas.
abstract final class BitacoraCode {
  static final _token = RegExp(r'[\p{L}\p{N}_./-]{4,}', unicode: true);
  static Set<String> _terminos(String s) =>
      _token.allMatches(s.toLowerCase()).take(96).map((m) => m[0]!).toSet()
        ..removeAll({'para', 'como', 'este', 'esta', 'archivo', 'cambia', 'quiero',
          'explica', 'corrige', 'mismo', 'proyecto', 'sobre', 'donde', 'ahora'});

  static String recordar(String consulta, Iterable<String> anteriores) {
    final q = _terminos(consulta);
    if (q.isEmpty) return '';
    var mejor = '', puntos = 0;
    for (final texto in anteriores.take(100)) {
      if (texto == consulta || texto.length > 2000) continue;
      final comunes = _terminos(texto).intersection(q);
      final valor = comunes.fold<int>(0, (n, t) => n + (t.contains('.') || t.length >= 8 ? 3 : 1));
      if (valor >= 2 && valor > puntos) {
        puntos = valor;
        mejor = texto;
      }
    }
    return mejor.length <= 240 ? mejor : mejor.substring(0, 240);
  }
}

/// Una única respuesta determinista por sesión de tarea. La clave incluye
/// el prompt ya formateado, el límite y la gramática. No se guarda en disco.
class MedicionCode {
  int llamadas = 0, aciertos = 0, entrada = 0, salida = 0, ms = 0;
  int? kv;
  String? _clave;
  String _valor = '';

  String get resumen => '$llamadas inferencias · $aciertos reutilizadas · '
      '$entrada caracteres de entrada · $salida de salida · $ms ms de inferencia'
      '${kv == null ? "" : " · $kv tokens de prefijo reutilizados"}';

  String clave(String prompt, int limite, String? gramatica) =>
      sha256.convert(utf8.encode(jsonEncode([prompt, limite, gramatica]))).toString();

  String? buscar(String clave) {
    if (_clave != clave) return null;
    aciertos++;
    return _valor;
  }

  void registrar(String? clave, int caracteres, String resultado, int tiempo) {
    llamadas++;
    entrada += caracteres;
    salida += resultado.length;
    ms += tiempo;
    _clave = resultado.isEmpty ? null : clave;
    _valor = resultado;
  }

  void liberar() {
    _clave = null;
    _valor = '';
  }
}
