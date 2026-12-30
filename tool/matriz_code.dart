// Copyright (c) 2026 Santiago Polo Ballesteros. Ver LICENSE.
// Contratos sintéticos. El juez nunca envía las acciones de referencia al modelo.
import 'package:vierordt/services/code/code_agent.dart';

class CasoCode {
  final String id, objetivo;
  final Map<String, String> archivos, resultado;
  final List<Map<String, dynamic>> acciones;
  final String? dato;
  const CasoCode(this.id, this.objetivo, this.archivos, this.resultado,
      this.acciones, {this.dato});

  bool acepta(CodeWorkspace f, String respuesta) {
    String normal(String s) => s.replaceAll('\r\n', '\n').trimRight();
    if (f.names.length != resultado.length) return false;
    for (final e in resultado.entries) {
      if (!f.names.contains(e.key) || normal(f.contents(e.key)) != normal(e.value)) return false;
    }
    if (dato == null) return true;
    final numeros = RegExp(r'\b\d{5}\b').allMatches(respuesta).map((m) => m[0]).toSet();
    return f.modified.isEmpty && numeros.length == 1 && numeros.single == dato;
  }
}

const familias = {
  'correccion': 60, 'funcion': 50, 'refactor': 40, 'consulta': 40,
  'flutter': 30, 'web': 30, 'python': 20, 'recuperacion': 15, 'larga': 15,
};

Iterable<CasoCode> matrizCode() sync* {
  for (final familia in familias.entries) {
    for (var i = 1; i <= familia.value; i++) {
      final id = '${familia.key}-$i';
      final valor = 10000 + (i * 673) % 88000;
      final archivo = 'src/precio$i.js';
      final antes = <String, String>{'README.md': 'Catálogo $i\n'};
      final despues = <String, String>{};
      final acciones = <Map<String, dynamic>>[];
      var tarea = '';
      String? dato;
      void cambiar(String ruta, String base, String anterior, String nuevo, {String? simbolo}) {
        antes[ruta] = base;
        final inicio = simbolo == null ? 0 : base.indexOf(simbolo);
        despues[ruta] = base.replaceFirst(anterior, nuevo, inicio);
        acciones.add({'tool': 'replace', 'file': ruta, 'old': anterior,
          'new': nuevo, if (simbolo != null) 'symbol': simbolo});
      }

      switch (familia.key) {
        case 'correccion':
          const operadores = ['+', '-', '*', '%', '/', '**'];
          final op = operadores[i % operadores.length];
          final mal = operadores[(i + 1) % operadores.length];
          cambiar(archivo, 'function precio$i(x) { return x $mal $i; }\n',
              'x $mal $i', 'x $op $i');
          tarea = 'Corrige @$archivo. La fórmula requerida es x $op $i. Cambia solo el operador.';
        case 'funcion':
          antes[archivo] = 'export const tasa = $i;\n';
          final ruta = 'src/total$i.js';
          final codigo = "import { tasa } from './precio$i.js';\n"
              "export function total(x) { return x * tasa; }\n";
          despues[ruta] = codigo;
          acciones.add({'tool': 'write', 'file': ruta, 'content': codigo});
          tarea = "Crea $ruta con dos líneas. Importa { tasa } desde './precio$i.js' y "
              "exporta function total(x) { return x * tasa; }";
        case 'refactor':
          cambiar(archivo, 'export const tasa$i = $i;\n', 'tasa$i', 'iva$i');
          final cliente = 'src/caja$i.js';
          final base = "import { tasa$i } from './precio$i.js';\nexport const total = tasa$i * 5;\n";
          cambiar(cliente, base, base, base.replaceAll('tasa$i', 'iva$i'));
          tarea = 'Renombra tasa$i a iva$i en @$archivo y @$cliente. Conserva el formato.';
        case 'consulta':
          dato = '$valor';
          antes[archivo] = 'export const clave = $valor;\n';
          antes['src/viejo$i.js'] = 'export const clave = ${valor + 1};\n';
          tarea = '¿Qué valor numérico tiene clave en @$archivo? Devuelve solo el dato.';
        case 'flutter':
          final ruta = 'lib/vista$i.dart';
          cambiar(ruta, "import 'package:flutter/material.dart';\n"
              "Widget vista$i() => const Text('Inicio', semanticsLabel: 'Inicio');\n",
              "semanticsLabel: 'Inicio'", "semanticsLabel: 'Página $i'");
          tarea = "En @$ruta cambia solo semanticsLabel a 'Página $i'. Conserva el texto visible.";
        case 'web':
          final ruta = 'web/panel$i.html';
          cambiar(ruta, '<button id="b$i" type="button">+</button>\n',
              'type="button"', 'type="button" aria-label="Añadir $i"');
          tarea = 'En @$ruta añade aria-label="Añadir $i" después de type sin cambiar el resto.';
        case 'python':
          final ruta = 'src/tarifa$i.py';
          cambiar(ruta, 'def base(x):\n    return x + $i\n\ndef precio(x):\n    return x + $i\n',
              'return x + $i', 'return x * $i', simbolo: 'precio');
          tarea = 'Cambia solo el retorno de precio en @$ruta para que multiplique x por $i.';
        case 'recuperacion':
          final base = 'function precio$i(x) { return x - $i; }\n';
          acciones.add({'tool': 'replace', 'file': archivo, 'old': 'x / $i', 'new': 'x + $i'});
          cambiar(archivo, base, 'x - $i', 'x + $i');
          tarea = 'El intento anterior buscó x / $i y falló. Relee @$archivo y cambia solo '
              'la operación a x + $i.';
        case 'larga':
          for (var j = 0; j < 6; j++) {
            final ruta = 'src/lote$i/paso$j.js';
            cambiar(ruta, 'export const factor$j = ${i + j};\n', '= ${i + j};', '= ${i + j + 1};');
          }
          tarea = 'En @src/lote$i/ incrementa en uno cada factor de los seis pasos. Conserva el formato.';
      }
      yield CasoCode(id, tarea, antes, {...antes, ...despues}, acciones, dato: dato);
    }
  }
}

List<CasoCode> seleccionarCasos(String seleccion, {String? lote}) {
  final ids = seleccion.split(',').map((x) => x.trim()).toSet();
  final todos = matrizCode().toList();
  final desconocidos = ids.difference({'all', ...familias.keys, ...todos.map((c) => c.id)});
  if (desconocidos.isNotEmpty) throw ArgumentError('Selección desconocida: $desconocidos');
  final casos = todos.where((c) => ids.contains('all') || ids.contains(c.id) ||
      ids.contains(c.id.split('-').first)).toList();
  if (lote == null) return casos;
  final formato = RegExp(r'^(\d+)/(\d+)$').firstMatch(lote);
  if (formato == null) throw ArgumentError('Usa CODE_SHARD=1/10');
  final numero = int.parse(formato[1]!), total = int.parse(formato[2]!);
  if (numero < 1 || numero > total || total > casos.length) {
    throw ArgumentError('Lote fuera del banco');
  }
  return [for (var i = numero - 1; i < casos.length; i += total) casos[i]];
}
