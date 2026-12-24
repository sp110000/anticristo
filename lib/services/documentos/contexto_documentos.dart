// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Qué parte de los documentos ve el modelo en cada pregunta:
//  · si las fuentes elegidas caben, enteras (como LM Studio): nada se pierde;
//  · si se pide un resumen o una visión general, una muestra de cada sección
//    (buscar «resume» no encuentra nada);
//  · si no, los fragmentos que mejor responden.

import '../../models/knowledge_chunk.dart';
import '../database/fts_query.dart';
import '../database_service.dart';
import '../rag_service.dart';
import 'claves.dart';

class ContextoDocumentos {
  /// Tope para pasar documentos enteros aunque el modelo admita más: leer 12.000
  /// letras (unos 3.500 tokens) ya son varios segundos en un equipo sin gráfica.
  static const maxEntero = 12000;

  /// [letras]: lo que cabe en el modelo. [documentos]: fuentes elegidas en un
  /// cuaderno; `null` busca en todas, y entonces una pregunta ajena a ellas no
  /// recibe contexto. [anterior]: la pregunta previa, para «¿y cuánto cuesta?».
  static Future<List<KnowledgeChunk>> para(
    String pregunta, {
    required int letras,
    Set<String>? documentos,
    String? anterior,
  }) async {
    if (letras <= 0 || (documentos?.isEmpty ?? false)) return const [];
    final db = DatabaseService.instance;
    final general = esGeneral(pregunta);
    if (documentos != null || general) {
      final tamanos = await db.letrasPorDocumento();
      final ids = documentos ?? tamanos.keys.toSet();
      final total = ids.fold(0, (n, d) => n + (tamanos[d] ?? 0));
      if (documentos != null && total <= letras && total <= maxEntero) {
        return [for (final d in ids) ...await db.getDocumentChunks(d)];
      }
      if (general) {
        final tope = letras < maxEntero ? letras : maxEntero;
        return [
          for (final d in ids)
            ...panorama(await db.getDocumentChunks(d), tope ~/ ids.length)
        ];
      }
    }
    // Una pregunta corta que sigue a otra («¿y en invierno?») se busca junto a
    // la anterior: sola no dice de qué habla.
    final consulta = anterior != null && informativeTerms(pregunta).length <= 2
        ? '$anterior $pregunta'
        : pregunta;
    return RagService.instance.retrieve(consulta,
        topK: (letras ~/ 900).clamp(3, documentos == null ? 5 : 8),
        documentos: documentos);
  }

  /// ¿Pide una visión de conjunto en lugar de un dato?
  static bool esGeneral(String pregunta) {
    final p = plegar(pregunta);
    final fuentes = RegExp(
            r'documento|archivo|fuente|libro|articulo|pdf|texto|apuntes|informe|'
            r'cuaderno|document|file|source|book|paper|article|notes|report|livre|livro|arquivo')
        .hasMatch(p);
    if (RegExp(r'\b(de que (trata|va|habla)|what (is|are) .{0,40}about|'
            r'de quoi parle|do que (se )?trata)')
        .hasMatch(p)) {
      return true;
    }
    return fuentes &&
        RegExp(r'\b(resum|sintetiz|sintesis|ideas (principales|clave)|puntos clave|'
                r'panorama|vision general|esquema|summar|overview|key (points|ideas)|'
                r'main (points|ideas)|resuma|resumir)')
            .hasMatch(p);
  }

  /// Fragmentos repartidos por todo el documento: el primero, el comienzo de
  /// cada sección y, si sobra sitio, otros a intervalos regulares.
  static List<KnowledgeChunk> panorama(List<KnowledgeChunk> todos, int letras) {
    if (todos.isEmpty) return const [];
    final elegidos = <int>{0};
    var usado = todos.first.content.length;
    void probar(int i) {
      if (elegidos.contains(i)) return;
      final n = todos[i].content.length;
      if (usado + n > letras) return;
      elegidos.add(i);
      usado += n;
    }

    final inicios = <int>[];
    String? ruta;
    for (var i = 0; i < todos.length; i++) {
      final r = todos[i].metadata?['ruta_titulos'] as String?;
      if (r != null && r != ruta) inicios.add(i);
      ruta = r;
    }
    // Muchas secciones: se reparten para no quedarse solo con las primeras.
    for (final lista in [inicios, List.generate(todos.length, (i) => i)]) {
      for (var paso = lista.length; paso >= 1; paso ~/= 2) {
        for (var j = 0; j < lista.length; j += paso) {
          probar(lista[j]);
        }
      }
    }
    return [for (final i in elegidos.toList()..sort()) todos[i]];
  }
}
