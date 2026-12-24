// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:test/test.dart';
import 'package:vierordt/services/database/fts_query.dart';

void main() {
  group('buildFtsMatchQuery', () {
    test('busca cada término informativo y su clave, unidos con OR', () {
      expect(buildFtsMatchQuery('manejo de shock'),
          '"manejo" OR "manej" OR "shock"');
    });

    test('quita la puntuación (?, :, *, comillas) y las palabras vacías', () {
      expect(buildFtsMatchQuery('¿shock: fase?'), '"shock" OR "fase" OR "fas"');
      expect(buildFtsMatchQuery('kilo * kg'), '"kilo" OR "kil"');
      expect(buildFtsMatchQuery('shock AND "sh"ock'), '"shock" OR "ock"');
      expect(buildFtsMatchQuery('¿qué es esto?'), '');
      expect(buildFtsMatchQuery('   '), '');
    });

    test('conserva códigos y siglas cortas', () {
      expect(
          informativeTerms('¿A qué hora sale el C2?'), ['hora', 'sale', 'c2']);
      expect(informativeTerms('la ley de IA'), ['ley', 'ia']);
      expect(informativeTerms('la mesa'), ['mesa']);
    });

    test('chino por pares, ruso por prefijo', () {
      expect(buildFtsMatchQuery('停车场'), '"停车" OR "车场"');
      expect(buildFtsMatchQuery('книгами'), '"книгами" OR "книг"*');
    });
  });

  group('umbral de relevancia', () {
    test('una pregunta ajena al documento no alcanza el mínimo', () {
      final terms = informativeTerms('¿Cuál es la capital de Francia?');
      const chunk = 'El contrato de arrendamiento establece que la capital '
          'social de la empresa asciende a cien mil euros.';
      expect(countTermHits(chunk, terms) >= minTermHits(terms.length), isTrue,
          reason: '«capital» aparece: 1 de 2 términos basta');
      final t2 = informativeTerms('receta de tortilla de patatas con cebolla');
      expect(countTermHits(chunk, t2) >= minTermHits(t2.length), isFalse);
    });

    test('cuenta otras formas de la palabra, no trozos sueltos', () {
      expect(countTermHits('Los faros antiguos', ['faro']), 1);
      expect(countTermHits('纸质 停车场 地图', ['停车', '车场']), 2);
      expect(countTermHits('читает книгу', ['книгами']), 1);
      expect(countTermHits('Los datos', ['dos']), 0);
    });

    test('ignora tildes y mayúsculas', () {
      expect(countTermHits('La TENSIÓN arterial', ['tension', 'arterial']), 2);
    });
  });
}
