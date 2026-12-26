import 'package:test/test.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';

void main() {
  test('ventana única y espacio compartido por documentos e historial', () {
    expect(ContextPolicy.window('web', null), 2048);
    expect(ContextPolicy.window('windows', null), 4096);
    expect(ContextPolicy.window('linux', 16000), 16384);
    expect(ContextPolicy.window('linux', 64000), 32768);
    const small = ContextPolicy(2048);
    const large = ContextPolicy(8192);
    expect(small.documents(5000), 2000);
    expect(large.documents(12000), greaterThan(2000));
    expect(small.remaining('x' * 6000, 'pregunta'), 0);
    expect(large.remaining('abc', 'def'), large.inputChars - 6);
  });

  test('la ventana es la mayor que cabe con ese modelo en ese equipo', () {
    int v(String? eq, int? ram, double gb, int kv) => ContextPolicy.elegir(eq, ram,
        bytes: (gb * (1 << 30)).round(), kvPorToken: kv);
    // Coder 1.5B: 1,1 GB y 28 kB por token.
    expect(v('android', 5700, 1.1, 28672), 8192);
    expect(v('android', 3700, 1.1, 28672), 8192);
    expect(v('android', 2900, 1.0, 28672), 2048);
    expect(v('windows', 8000, 1.1, 28672), 32768);
    // 9B de 5,6 GB: en 8 GB casi no cabe; en 16, sí.
    expect(v('linux', 8000, 5.6, 131072), 2048);
    expect(v('linux', 16000, 5.6, 131072), 32768);
    expect(v('macos', 12000, 5.6, 131072), 16384);
    // Sin datos del modelo, o en el navegador, por tramos.
    expect(ContextPolicy.elegir('android', 5700), 2048);
    expect(v('web', 16000, 1.1, 28672), 4096);
    // En un teléfono caben más archivos, pero no se le hacen leer documentos largos.
    expect(const ContextPolicy(8192, maxDocuments: 6000).documents(20000), 6000);
  });

  test('no hay acceso a disco, sustituciones ambiguas ni cambios sin permiso', () async {
    final files = CodeWorkspace()..add('a', 'x x y');
    var reviews = 0;
    Future<bool> deny(String file, String old, String next) async {
      reviews++;
      return false;
    }
    for (final old in ['x', 'y']) {
      await files.execute({'tool':'replace','file':'a','old':old,'new':'z'}, deny);
    }
    expect(reviews, 1);
    expect(files.contents('a'), 'x x y');
    expect(files.modified, isEmpty);
    expect(await files.execute({'tool':'read','file':'../a'}, deny),
        'Archivo no disponible');
    expect(await files.execute({'tool':'shell'}, deny), 'Herramienta desconocida');
  });

  test('búsqueda, edición aprobada y verificación en el siguiente turno', () async {
    final files = CodeWorkspace()..add('a', 'hola');
    final agent = CodeAgent(files, const ContextPolicy(2048));
    final replies = [
      '{"tool":"search","query":"hola"}',
      '{"tool":"replace","file":"a","old":"hola","new":"adiós"}',
      '{"tool":"read","file":"a"}',
      '{"final":"listo"}'
    ];
    final answer = await agent.run('cambia el saludo',
      generate: (system, input) async {
        if (replies.length == 3) expect(input, contains('a:1: hola'));
        if (replies.length == 1) expect(input, contains('1: adiós'));
        return replies.removeAt(0);
      },
      review: (file, old, next) async => true,
      log: (_) {}, cancelled: () => false);
    expect(answer, 'listo');
    expect(files.modified, contains('a'));
  });

  test('cancelación y límite de pasos incluso con JSON inválido', () async {
    final agent = CodeAgent(CodeWorkspace(), const ContextPolicy(2048));
    var calls = 0;
    Future<String> run(bool stop) => agent.run('tarea',
        generate: (_, input) async => 'error ${++calls}',
        review: (file, old, next) async => false,
        log: (_) {}, cancelled: () => stop);
    expect(await run(true), 'Cancelado');
    expect(calls, 0);
    await run(false);
    expect(calls, 8);
  });
}
