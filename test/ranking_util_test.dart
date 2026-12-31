// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:test/test.dart';
import 'package:lili/services/ranking_util.dart';

class _Item {
  final String id;
  const _Item(this.id);
}

void main() {
  group('orderByIds', () {
    test('reordena según idOrder (ranking BM25), no según items', () {
      const items = [_Item('b'), _Item('a'), _Item('c')];
      final ordered = orderByIds(items, ['a', 'b', 'c'], (it) => it.id);
      expect(ordered.map((e) => e.id).toList(), ['a', 'b', 'c']);
    });

    test('omite IDs sin elemento correspondiente', () {
      const items = [_Item('a'), _Item('c')];
      final ordered = orderByIds(items, ['a', 'b', 'c'], (it) => it.id);
      expect(ordered.map((e) => e.id).toList(), ['a', 'c']);
    });

    test('excluye elementos no listados en idOrder', () {
      const items = [_Item('a'), _Item('x')];
      final ordered = orderByIds(items, ['a'], (it) => it.id);
      expect(ordered.map((e) => e.id).toList(), ['a']);
    });

    test('idOrder vacío devuelve vacío', () {
      expect(orderByIds(const [_Item('a')], const [], (it) => it.id), isEmpty);
    });
  });
}
