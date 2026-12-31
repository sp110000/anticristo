// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:test/test.dart';
import 'package:lili/models/source_citation.dart';
import 'package:lili/services/citation_util.dart';

void main() {
  group('parseCitedChunkIds', () {
    test('parsea IDs separados por coma preservando el orden', () {
      expect(parseCitedChunkIds('a,b,c'), ['a', 'b', 'c']);
    });

    test('ignora espacios y entradas vacías', () {
      expect(parseCitedChunkIds(' a , , b ,'), ['a', 'b']);
    });

    test('null o vacío devuelve lista vacía', () {
      expect(parseCitedChunkIds(null), isEmpty);
      expect(parseCitedChunkIds(''), isEmpty);
      expect(parseCitedChunkIds('   '), isEmpty);
    });
  });

  group('orderCitations', () {
    SourceCitation c(String id) => SourceCitation(
        chunkId: id, documentName: 'Doc $id', content: 'Texto $id');

    test('respeta el orden del campo de auditoría, no el del mapa', () {
      final available = {'b': c('b'), 'a': c('a'), 'c': c('c')};
      final result = orderCitations('a,b,c', available);
      expect(result.map((e) => e.chunkId).toList(), ['a', 'b', 'c']);
    });

    test('omite los IDs cuyo fragmento ya no existe', () {
      final available = {'a': c('a'), 'c': c('c')}; // falta 'b'
      final result = orderCitations('a,b,c', available);
      expect(result.map((e) => e.chunkId).toList(), ['a', 'c']);
    });

    test('sin IDs o sin fragmentos disponibles devuelve lista vacía', () {
      expect(orderCitations(null, {'a': c('a')}), isEmpty);
      expect(orderCitations('a,b', const {}), isEmpty);
    });

    test(
        'documento borrado: todos sus fragmentos eliminados -> degrada a vacío',
        () {
      // Al borrar un documento, deleteDocument elimina sus chunks de
      // knowledge_chunks, pero AuditLogs.ragChunksIds conserva los IDs. Con el
      // mapa de fragmentos vacío (ninguno sobrevive), la cita degrada a [] y la
      // UI cae al fallback de nombres de documento (sin crash).
      expect(orderCitations('a,b,c', const {}), isEmpty);
    });

    test('borrado parcial: solo sobreviven los fragmentos aún presentes', () {
      // Se borró el documento de 'b'; 'a' y 'c' pertenecen a otro documento vivo.
      final available = {'a': c('a'), 'c': c('c')};
      expect(orderCitations('a,b,c', available).map((e) => e.chunkId).toList(),
          ['a', 'c']);
    });

    test('mantiene documento y contenido del fragmento citado', () {
      final result = orderCitations('x', {'x': c('x')});
      expect(result.single.documentName, 'Doc x');
      expect(result.single.content, 'Texto x');
    });
  });
}
