// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/models/source_citation.dart

/// Cita de una fuente que respalda una respuesta del asistente.
///
/// **No duplica** el fragmento: es una vista de solo lectura que se resuelve al
/// mostrar, a partir de los IDs de chunk ya guardados en la auditoría
/// (`AuditLogs.ragChunksIds`) y del contenido vivo de `knowledge_chunks`.
class SourceCitation {
  /// Identificador (UUID) del fragmento de conocimiento citado.
  final String chunkId;

  /// Documento al que pertenece.
  final String documentId;

  /// Nombre del documento del que procede el fragmento.
  final String documentName;

  /// Texto completo del fragmento (para poder expandir la fuente).
  final String content;

  /// Dónde está dentro del documento («pág. 12», «lib/a.dart · líneas
  /// 10–42»), o `null` si no se sabe (fragmentos indexados antes).
  final String? ubicacion;

  /// Número de la marca en la respuesta (`[1]`), si se conoce.
  final int? numero;

  const SourceCitation({
    required this.chunkId,
    this.documentId = '',
    required this.documentName,
    required this.content,
    this.ubicacion,
    this.numero,
  });

  /// Ubicación legible a partir de los metadatos de un fragmento.
  static String? ubicacionDe(Map<String, dynamic>? m) {
    if (m == null) return null;
    if (m['tipo'] == 'codigo' && m['ruta'] != null) {
      return '${m['ruta']} · líneas ${m['lineaInicio']}–${m['lineaFin']}';
    }
    if (m['tipo'] == 'internet') return m['sitio'] as String?;
    final ruta = m['ruta_titulos'] as String?;
    final sitio = m['pagina'] != null
        ? 'pág. ${m['pagina']}'
        : m['lugar'] as String? ?? '';
    if (ruta == null || ruta.isEmpty) return sitio.isEmpty ? null : sitio;
    final titulo = ruta.split(' › ').last;
    return sitio.isEmpty ? titulo : '$sitio · $titulo';
  }

  @override
  bool operator ==(Object other) =>
      other is SourceCitation &&
      other.chunkId == chunkId &&
      other.documentName == documentName &&
      other.content == content;

  @override
  int get hashCode => Object.hash(chunkId, documentName, content);
}
