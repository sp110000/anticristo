// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Guías de estudio a partir de las fuentes de un cuaderno, como en NotebookLM.
// Dart puro.

import '../../models/knowledge_chunk.dart';

enum Guia {
  resumen(
      'Resumen',
      'Haz un resumen claro de las fuentes: primero dos frases con '
          'la idea general y después los puntos principales en una lista, con sus '
          'datos y cifras.'),
  estudio(
      'Guía de estudio',
      'Haz una guía de estudio de las fuentes con tres '
          'apartados: «Ideas clave», «Preguntas para practicar» (de 5 a 8, cada una '
          'con su respuesta debajo) y «Para repasar».'),
  preguntas(
      'Preguntas frecuentes',
      'Escribe de 6 a 10 preguntas que se haría '
          'alguien que lee estas fuentes por primera vez, cada una con su respuesta '
          'breve.'),
  cronologia(
      'Línea de tiempo',
      'Ordena por fecha los hechos que aparecen en las '
          'fuentes, uno por línea: «fecha: hecho». Si no hay fechas, dilo.'),
  glosario(
      'Glosario',
      'Haz un glosario con los términos importantes de las '
          'fuentes y su definición según ellas, por orden alfabético.');

  const Guia(this.nombre, this.instruccion);
  final String nombre, instruccion;

  /// Mensaje visible en la conversación y petición al modelo.
  String get peticion => '$instruccion Usa solo lo que dicen las fuentes.';
}

/// Reparte [chunks] en partes de hasta [letras], para leerlas una a una. Con
/// más de [maximo] partes toma [maximo] repartidas por igual.
({List<List<KnowledgeChunk>> partes, int total}) enPartes(
    List<KnowledgeChunk> chunks, int letras,
    {int maximo = 12}) {
  final r = <List<KnowledgeChunk>>[];
  var n = 0;
  for (final c in chunks) {
    if (r.isEmpty || n + c.content.length > letras) {
      r.add([]);
      n = 0;
    }
    r.last.add(c);
    n += c.content.length;
  }
  if (r.length <= maximo) return (partes: r, total: r.length);
  return (
    partes: [for (var i = 0; i < maximo; i++) r[i * r.length ~/ maximo]],
    total: r.length
  );
}
