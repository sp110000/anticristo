// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:test/test.dart';
import 'package:vierordt/models/knowledge_chunk.dart';
import 'package:vierordt/services/documentos/citador.dart';
import 'package:vierordt/services/documentos/contexto_documentos.dart';
import 'package:vierordt/services/documentos/guias.dart';
import 'package:vierordt/services/documentos/investigador.dart';

KnowledgeChunk c(String id, String t, {String? ruta}) => KnowledgeChunk(
    id: id,
    documentId: 'd',
    documentName: 'doc.pdf',
    content: t,
    chunkIndex: 0,
    embedding: const [],
    metadata: {if (ruta != null) 'ruta_titulos': ruta});

void main() {
  const fs = [
    'El faro mide 38 metros y se construyó en 1902 con piedra de la isla.',
    'La cuota anual del huerto es de 1.250,50 euros y se paga en enero.',
  ];

  group('citar', () {
    test('marca la frase con el fragmento que la respalda', () {
      final r = citar(
          'El faro se construyó en 1902. La cuota del huerto es de 1250,50 euros.',
          fs);
      expect(
          r.texto,
          'El faro se construyó en 1902. [1](fuente:1) '
          'La cuota del huerto es de 1250,50 euros. [2](fuente:2)');
      expect(r.usados, [0, 1]);
      expect(r.sinRespaldo, 0);
      expect(sinMarcas(r.texto),
          'El faro se construyó en 1902. La cuota del huerto es de 1250,50 euros.');
    });
    test('una cifra cambiada se queda sin cita y se cuenta', () {
      final r =
          citar('El faro se construyó en 1920 con piedra de la isla.', fs);
      expect(r.usados, isEmpty);
      expect(r.sinRespaldo, 1);
      expect(r.texto, isNot(contains('fuente:')));
    });
    test('quita las citas que escribe el modelo y respeta el código', () {
      final r = citar(
          'El faro mide 38 metros [2] (Fragmento 1).\n```\nx = a [1]\n```', fs);
      expect(r.texto,
          'El faro mide 38 metros. [1](fuente:1)\n```\nx = a [1]\n```');
    });
    test('la misma fuente en frases seguidas se marca una vez', () {
      final r =
          citar('El faro mide 38 metros. El faro es de piedra de la isla.', fs);
      expect('fuente:1'.allMatches(r.texto), hasLength(1));
    });
    test('la inicial de un nombre no parte la frase', () {
      const f = 'Energía | 2.950 € | C. Olmedo es responsable de energía';
      final r = citar('El responsable de la energía es C. Olmedo.', [f]);
      expect(
          r.texto, 'El responsable de la energía es C. Olmedo. [1](fuente:1)');
      expect(
          citar(
              'La Dra. Ruiz dirige energía. C. Olmedo es responsable de energía.',
              [f]).texto,
          contains('C. Olmedo es responsable de energía. [1](fuente:1)'));
    });
    test('números con separador de miles', () {
      expect(cifrasDe('1.250,50 y 1250 y 3.000.000'),
          {'1250.50', '1250', '3000000'});
    });
  });

  test('pide una visión general', () {
    for (final q in [
      'Resume las ideas principales de mis documentos',
      '¿De qué trata?',
      'Summarize this paper',
      'Hazme un esquema del libro'
    ]) {
      expect(ContextoDocumentos.esGeneral(q), isTrue, reason: q);
    }
    for (final q in [
      '¿Cuánto mide el faro?',
      'Resume en una frase qué es la fotosíntesis',
      '¿En qué documento se habla del faro?'
    ]) {
      expect(ContextoDocumentos.esGeneral(q), isFalse, reason: q);
    }
  });

  test('panorama: reparte por secciones y respeta el tope', () {
    final l = [
      for (var i = 0; i < 100; i++) c('$i', 'x' * 100, ruta: 'S${i ~/ 10}')
    ];
    final p = ContextoDocumentos.panorama(l, 1000);
    expect(p, hasLength(10));
    expect(p.map((e) => e.metadata!['ruta_titulos']).toSet(), hasLength(10));
  });

  test('partes: todas si caben, repartidas si no', () {
    final l = [for (var i = 0; i < 100; i++) c('$i', 'x' * 100)];
    expect(enPartes(l, 1000).partes.expand((e) => e), l);
    final p = enPartes(l, 300);
    expect(p.total, 34);
    expect(p.partes, hasLength(12));
  });

  group('Investigador', () {
    final base = {
      'faro': [c('1', 'El faro es obra de Ana Ruiz.')],
      'ana': [c('2', 'Ana Ruiz nació en Lugo.')],
    };
    FuentesConsulta f() => FuentesConsulta(
        (q) async => [
              for (final e in base.entries)
                if (q.toLowerCase().contains(e.key)) ...e.value
            ],
        (x) async => [c('9', 'sigue')]);

    test('encadena búsquedas hasta LISTO', () async {
      final r = [
        '<think>falta</think>\n- «Ana Ruiz nacimiento»\n',
        'ABRIR: 2',
        'LISTO'
      ].iterator;
      final h = await Investigador(f(), (_) async => (r..moveNext()).current)
          .investigar('¿Dónde nació la autora del faro?');
      expect(h.fragmentos.map((e) => e.id), ['1', '2', '9']);
    });
    test('una respuesta sin sentido termina, no se repite', () async {
      var n = 0;
      final h = await Investigador(f(), (_) async {
        n++;
        return n == 1 ? '' : 'BUSCAR: faro';
      }).investigar('faro');
      expect(n, 2); // la pedida y la que no aporta nada
      expect(h.fragmentos.single.id, '1');
    });
  });
}
