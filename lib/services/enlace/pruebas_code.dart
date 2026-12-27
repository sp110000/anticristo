import 'dart:convert';

import 'package:anticristo_js/anticristo_js.dart';

import '../code/code_agent.dart' show TestResult;
import '../code/filtro_fuentes.dart';
import '../code/js_local.dart';
import '../code/suite_js.dart';

/// Solo fuentes de la VM. El receptor nunca crea archivos ni invoca un shell.
abstract final class PruebasCode {
  static const maxBytes = 1024 * 1024;
  static const ruta = '/enlace/code/quickjs';
  static final extension = RegExp(r'\.(?:c?js|json)$');

  static List<int> preparar(Map<String, String> archivos) {
    if (archivos.length > 100) throw const FormatException('El límite es de 100 archivos.');
    if (!archivos.keys.any(JsLocal.esPrueba.hasMatch)) {
      throw const FormatException('Se necesita un archivo .test.js o .test.cjs.');
    }
    var largo = 0;
    for (final e in archivos.entries) {
      largo += e.value.length;
      if (largo > maxBytes) throw const FormatException('El límite es de 1 MiB.');
      if (!FiltroFuentes.rutaValida(e.key) || !extension.hasMatch(e.key) ||
          FiltroFuentes.esSecreto(e.key) || FiltroFuentes.contieneSecreto(e.value) ||
          e.value.contains('\x00')) {
        throw const FormatException('Hay un archivo no admitido o con posibles credenciales.');
      }
    }
    final bytes = utf8.encode(jsonEncode(archivos));
    if (bytes.length > maxBytes) throw const FormatException('El límite es de 1 MiB.');
    return bytes;
  }

  static Map<String,String> leer(String cuerpo) {
    final datos = jsonDecode(cuerpo);
    if (datos is! Map<String, dynamic> || datos.values.any((v) => v is! String)) {
      throw const FormatException('Formato no válido.');
    }
    final archivos = datos.cast<String,String>();
    preparar(archivos);
    return archivos;
  }

  static EjecucionJs iniciar(Map<String,String> archivos) {
    final datos = jsonEncode(jsonEncode(archivos));
    return EjecucionJs('($suiteJs)(JSON.parse($datos))');
  }

  static TestResult resultado(ResultadoJs r) => switch (r.estado) {
    EstadoJs.correcto => JsLocal.informe(r.texto),
    EstadoJs.agotado => (passed: false, output: 'Tiempo agotado en QuickJS.'),
    _ => (passed: false, output: 'La prueba se interrumpió en el PC.'),
  };
}
