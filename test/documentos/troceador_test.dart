// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:vierordt/services/documentos/bloque.dart';
import 'package:vierordt/services/documentos/formatos.dart';
import 'package:vierordt/services/documentos/indice_vectores.dart';
import 'package:vierordt/services/documentos/lector_texto.dart';
import 'package:vierordt/services/documentos/limpieza.dart';
import 'package:vierordt/services/documentos/troceador.dart';

void main() {
  group('limpieza', () {
    test('conserva todos los alfabetos y símbolos', () {
      const t = 'Subió un 25 % a 30 €/mes: Привет, 光合作用, São Paulo, a = b × 2²';
      expect(limpiarTexto(t), t);
    });
    test('quita lo invisible y deshace ligaduras', () {
      expect(limpiarTexto('de\u00ADfi\uFB01n\u200B a\u00A0 b'), 'defifin a b');
      expect(limpiarTexto('Riego .......... 12'), 'Riego … 12');
    });
    test('une líneas: palabra partida, chino sin espacio, resto con él', () {
      expect(unirLineas('la informa-', 'ción útil'), 'la información útil');
      expect(unirLineas('franco-', 'Alemán'), 'franco- Alemán');
      expect(unirLineas('停车场位', '于东门'), '停车场位于东门');
      expect(unirLineas('dos', 'tres'), 'dos tres');
    });
  });

  group('trocear', () {
    test('no mezcla secciones largas y anota los títulos', () {
      final f = trocear([
        const Bloque.titulo('Libro'),
        const Bloque.titulo('Uno', nivel: 2),
        Bloque.parrafo('a ' * 300, pagina: 1),
        const Bloque.titulo('Dos', nivel: 2),
        Bloque.parrafo('b ' * 300, pagina: 2),
      ]);
      expect(f.map((e) => e.ruta), ['Libro', 'Libro › Dos']);
      expect(f[1].texto, isNot(contains('a a')));
      expect(f[1].pagina, 2);
    });
    test('una tabla larga repite la cabecera y no parte filas', () {
      final filas = [
        ['Nombre', 'Precio'],
        for (var i = 0; i < 200; i++) ['Artículo número $i', '$i €']
      ];
      final f = trocear([Bloque.tabla(filas)]);
      expect(f.length, greaterThan(3));
      for (final x in f) {
        expect(x.texto, startsWith('| Nombre | Precio |'));
        for (final l in x.texto.split('\n').skip(2)) {
          expect(l, matches(r'^\| Artículo número \d+ \| \d+ € \|$'));
        }
      }
      final t = f.map((e) => e.texto).join();
      expect([for (var i = 0; i < 200; i++) t.contains('| $i €')],
          everyElement(isTrue));
    });
    test('no pierde ni una palabra y respeta el máximo', () {
      final palabras = [for (var i = 0; i < 3000; i++) 'p$i'];
      final f = trocear([Bloque.parrafo(palabras.join(' '))]);
      final vistas = <String>{};
      for (final x in f) {
        expect(x.texto.length, lessThanOrEqualTo(1000));
        vistas.addAll(x.texto.split(RegExp(r'\s+')));
      }
      expect(vistas, containsAll(palabras));
      // Quitando el solape, el texto se recompone.
      expect(
          f
              .map((e) => e.texto.substring(e.solape.clamp(0, e.texto.length)))
              .join(' ')
              .split(RegExp(r'\s+')),
          palabras);
    });
    test('una palabra sin espacios más larga que el máximo', () {
      final f = trocear([Bloque.parrafo('x' * 5000)]);
      expect(f.fold<int>(0, (n, e) => n + e.texto.length - e.solape), 5000);
    });
  });

  group('lectores', () {
    Extraccion lee(String n, String t) =>
        leerDocumento(n, Uint8List.fromList(utf8.encode(t)));
    test('CSV con comillas, saltos dentro y punto y coma', () {
      final t = lee('a.csv', 'a;b\n"x;1";"dos\nlíneas"\n"di ""hola""";3')
          .bloques
          .single;
      expect(t.filas, [
        ['a', 'b'],
        ['x;1', 'dos líneas'],
        ['di "hola"', '3']
      ]);
    });
    test('formatos antiguos y binarios: mensaje que dice qué hacer', () {
      expect(
          () => leerDocumento('x.doc', Uint8List(10)),
          throwsA(isA<DocumentoIlegible>()
              .having((e) => e.mensaje, 'mensaje', contains('.docx'))));
      expect(() => leerDocumento('x.bin', Uint8List(100)),
          throwsA(isA<DocumentoIlegible>()));
      expect(() => leerDocumento('x.docx', Uint8List.fromList([1, 2, 3])),
          throwsA(isA<DocumentoIlegible>()));
    });
    test('un ZIP que declara un tamaño enorme se rechaza', () {
      final z = Archive()
        ..addFile(ArchiveFile.bytes(
            'word/document.xml', Uint8List(400 * 1024 * 1024)));
      expect(
          () => leerDocumento(
              'b.docx', Uint8List.fromList(ZipEncoder().encode(z))),
          throwsA(isA<DocumentoIlegible>()
              .having((e) => e.mensaje, 'm', contains('demasiado grande'))));
    });
    test('juegos de caracteres', () {
      expect(decodificar(Uint8List.fromList([0x31, 0x80])), '1€');
      expect(decodificar(Uint8List.fromList([0xFF, 0xFE, 0x41, 0])), 'A');
      expect(decodificar(Uint8List.fromList([0xEF, 0xBB, 0xBF, 0x41])), 'A');
    });
  });

  test('índice de vectores: ordena, filtra y borra', () {
    final v = IndiceVectores(2);
    for (var i = 0; i < 100; i++) {
      v.poner('r$i', 'ruido', [-1, i / 100]);
    }
    v.poner('a', 'd1', [2, 0]);
    v.poner('b', 'd2', [1, 1]);
    expect(v.buscar([1, 0], 2).map((e) => e.$1), ['a', 'b']);
    expect(v.buscar([1, 0], 1).single.$2, closeTo(1, 1e-6));
    expect(v.buscar([1, 0], 9, documentos: {'d2'}).single.$1, 'b');
    v.quitarDocumento('ruido');
    expect(v.largo, 2);
    expect(v.buscar([1, 0], 9).map((e) => e.$1), ['a', 'b']);
  });

  test('fusión: gana quien sale en las dos listas', () {
    expect(
        fusionar([
          ['a', 'b'],
          ['c', 'b']
        ]).first,
        'b');
  });
}
