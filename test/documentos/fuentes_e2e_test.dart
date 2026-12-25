// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Preguntar a los documentos con un modelo REAL por el camino de la app
// (`AppState.sendMessage`). Preguntas que cruzan documentos, con búsqueda normal
// y «Leer a fondo». Sin las variables se omite:
//
//   VIERORDT_LLM_LIB=… VIERORDT_TEST_MODEL=… [VIERORDT_EMBED_MODEL=…]
//   [CASOS=0,3] [MODOS=normal,fondo] flutter test test/documentos/fuentes_e2e_test.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/app_state.dart';
import 'package:vierordt/services/database/database.dart';
import 'package:vierordt/services/database_service.dart';
import 'package:vierordt/services/documentos/contexto_documentos.dart';
import 'package:vierordt/services/documentos/guias.dart';
import 'package:vierordt/services/import/document_importer.dart';
import 'package:vierordt/services/model_manager.dart';
import 'package:vierordt/services/storage/model_file_ref.dart';

import '../rag_eval/motores_prueba.dart';

/// Preguntas que exigen datos de documentos distintos, y las cadenas que
/// tienen que llegar al modelo.
const _cruzadas = <(String, List<String>)>[
  (
    '¿Qué cuesta más, la entrada a la plantación de té china o el tranvía 28?',
    ['六十元', '3,10']
  ),
  (
    '¿Cuánto tiempo prestan los libros la biblioteca rusa y la japonesa?',
    ['двадцать один', '三週間']
  ),
  (
    '¿Cuánto suman la cuota de Íñigo Núñez y el barro de la clase de cerámica?',
    ['20,00', '8 €']
  ),
  (
    '¿Quién mantiene los montacargas y quién se encarga de la energía en la '
        'empresa del aceite?',
    ['Quirós', 'Olmedo']
  ),
  (
    'Necesito dos plazos: cuánto tarda en secar la cola de almidón y hasta qué '
        'hora abre la piscina',
    ['doce horas', '20:30']
  ),
  (
    'Compara la temperatura del pan de centeno con el puerto del servidor',
    ['230', '8443']
  ),
];

/// Cadenas: para saber qué buscar en segundo lugar hay que leer lo primero. Los
/// demás autores son distractores con la misma frase.
const _autores = [
  ('puente de Arganza', 'Berta Solís', 'Praga', 'tortuga'),
  ('faro de Mourelo', 'Iker Landa', 'Oporto', 'loro'),
  ('teatro Bretón', 'Nora Quiles', 'Trieste', 'galgo'),
  ('mercado de Santa Olalla', 'Tomás Ferrer', 'Gante', 'gato'),
  ('estación de Valdehierro', 'Ada Rosales', 'Cracovia', 'burro'),
  ('presa del Cárabo', 'Hugo Medrano', 'Lieja', 'canario'),
  ('biblioteca de Peñalta', 'Clara Osuna', 'Dresde', 'hurón'),
  ('molino de Cuatrovientos', 'Bruno Tapia', 'Turín', 'erizo'),
];
String get _obras => _autores
    .map((a) => 'El ${a.$1} es obra de ${a.$2}, que la terminó tras varios '
        'años de trabajo y muchos problemas con la cimentación del terreno.')
    .join('\n\n');
String get _vidas => _autores.reversed
    .map((a) => '${a.$2} estudió en ${a.$3} y volvió a los pocos años para '
        'abrir su propio despacho, donde trabajó hasta jubilarse.')
    .join('\n\n');
String get _animales => _autores
    .map((a) => 'En el despacho de ${a.$2} vivía un ${a.$4} que aparece en '
        'casi todas las fotografías que se conservan de la época.')
    .join('\n\n');
final _cadenas = <(String, List<String>)>[
  for (final a in _autores.take(4)) ...[
    ('¿En qué ciudad estudió quien construyó el ${a.$1}?', ['en ${a.$3}']),
    ('¿Qué animal tenía en su despacho quien hizo el ${a.$1}?', ['un ${a.$4}'])
  ]
];

void main() {
  final e = Platform.environment;
  final modelo = e['VIERORDT_TEST_MODEL'];
  final skip = modelo == null || e['VIERORDT_LLM_LIB'] == null
      ? 'define VIERORDT_LLM_LIB y VIERORDT_TEST_MODEL'
      : null;

  test('cuaderno: respuesta citada, guía y a fondo', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AppState.testMode = true;
    final tmp = await Directory.systemTemp.createTemp('fuentes_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => tmp.path);
    await DatabaseService.instance
        .initialize(base: AppDatabase(NativeDatabase.memory()));
    await prepararMotores();
    final s = AppState();
    final archivos = [
      ...Directory('test/rag_eval/pdfs').listSync().whereType<File>(),
      ...Directory('test/rag_eval/archivos').listSync().whereType<File>()
    ].where((f) => !f.path.contains('huerta.')).toList();
    await s.importarArchivos([
      for (final f in archivos)
        ArchivoElegido(f.path.split('/').last, f.lengthSync(), f.readAsBytes),
      // Un archivo por ficha: cada una es un fragmento.
      for (final (n, t) in [
        ('obra', _obras),
        ('biografia', _vidas),
        ('recuerdo', _animales)
      ])
        for (final (i, x) in t.split('\n\n').indexed)
          ArchivoElegido('$n ${i + 1}.txt', x.length,
              () async => Uint8List.fromList(utf8.encode(x)))
    ]);
    final f = File(modelo!);
    await ModelManager.instance.importAndLoadModel(ModelFileRef(
        token: f.path,
        fileName: f.path.split('/').last,
        sizeBytes: f.lengthSync()));

    Future<String> preguntar(String q,
        {Set<String>? docs, bool aFondo = false, Guia? guia}) async {
      final c = docs == null
          ? null
          : await s.crearCuaderno('x', documentos: [
              for (final d in s.documents)
                if (docs.contains(d.name)) d.id
            ]);
      final conv = await s.newConversation(cuaderno: c?.id);
      await s.loadMessages(conv.id);
      final sw = Stopwatch()..start();
      final fin = Completer<void>();
      void mira() {
        if (!s.isLoading && !fin.isCompleted && s.activeMessages.length > 1) {
          fin.complete();
        }
      }

      s.streamingText.addListener(() {
        if (s.streamingText.value.startsWith('_') &&
            s.streamingText.value.endsWith('_')) {
          stdout.writeln('   ${s.streamingText.value}');
        }
      });
      await s.sendMessage(q, aFondo: aFondo, guia: guia);
      s.addListener(mira);
      mira();
      await fin.future;
      s.removeListener(mira);
      final m = s.activeMessages.last;
      stdout.writeln('\n## $q ${aFondo ? '[a fondo]' : ''} '
          '${sw.elapsed.inSeconds} s\n${m.content}\n→ ${m.sources}');
      return m.content;
    }

    final modos = (e['MODOS'] ?? 'cuaderno').split(',');
    if (modos.contains('cuaderno')) {
      final r = await preguntar('¿Cuántos meses de garantía tiene la cafetera?',
          docs: {'cafetera_brisa.pdf'});
      expect(r, contains('fuente:'));
      await preguntar('¿Quién ganó el mundial de fútbol de 2010?',
          docs: {'cafetera_brisa.pdf'});
    }
    if (modos.contains('guia')) {
      await preguntar(Guia.preguntas.nombre,
          docs: {'huertos_villaclara.pdf'}, guia: Guia.preguntas);
    }
    final cuales = e['CASOS']?.split(',').map(int.parse).toSet();
    for (final fondo in [
      if (modos.contains('normal')) false,
      if (modos.contains('fondo')) true
    ]) {
      for (final (grupo, lista) in [
        ('cruzadas', _cruzadas),
        ('cadenas', _cadenas)
      ]) {
        var hay = 0, total = 0;
        final sw = Stopwatch()..start();
        for (final (i, (q, claves)) in lista.indexed) {
          if (!(cuales?.contains(i) ?? true)) continue;
          final leido = fondo
              ? (await s.leerAFondo(q)).fragmentos
              : await ContextoDocumentos.para(q, letras: 8000);
          final t = leido.map((c) => c.content).join('\n');
          final n = claves.where(t.contains).length;
          hay += n;
          total += claves.length;
          stdout.writeln('${fondo ? 'fondo ' : 'normal'} $n/${claves.length} '
              '${leido.length} fragmentos · $q');
        }
        stdout.writeln(
            'TOTAL $grupo ${fondo ? 'fondo' : 'normal'}: $hay de $total datos '
            '· ${sw.elapsed.inSeconds} s');
      }
    }
    if (modos.contains('respuesta')) {
      for (final (q, _) in [..._cruzadas, ..._cadenas.take(2)]) {
        await preguntar(q, aFondo: true);
      }
    }
    await DatabaseService.instance.db.close();
    await tmp.delete(recursive: true);
  }, skip: skip, timeout: const Timeout(Duration(minutes: 30)));
}
