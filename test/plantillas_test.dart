// «Crea una app…» en un proyecto nuevo: el punto de partida lo pone el código.
import 'package:test/test.dart';
import 'package:vierordt/services/code/accion_modelo.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/js_local.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/plantillas.dart';
import 'package:vierordt/services/code/tarea_code.dart';

const _f = '```';

void main() {
  Future<(ResultadoTarea, List<String>, int)> correr(
      MemoryRepo r, String objetivo, String Function(int) modelo) async {
    final log = <String>[];
    var n = 0;
    final res = await TareaCode(r, const ContextPolicy(2048),
            (s, x, {maxTokens, temperatura}) async => modelo(n++), log.add, () => false)
        .ejecutar(objetivo, ModoCode.programar);
    return (res, log, n);
  }

  test('reconoce qué se pide y si hay detalle', () {
    String? n(String t) => Plantilla.para(t)?.nombre;
    expect(n('crea una app flutter web'), 'Flutter web');
    expect(n('Hazme una página con un reloj'), 'Página web');
    expect(n('crea una aplicación web de notas'), 'Página web');
    expect(n('corrige la suma'), isNull);
    expect(n('crea una función que sume'), isNull);
    expect(n('¿qué es flutter?'), isNull);
    expect(Plantilla.conDetalle('crea una app flutter web'), isFalse);
    expect(Plantilla.conDetalle('crea una app flutter web de lista de compras'), isTrue);
    for (final p in Plantilla.todas) {
      expect(p.valido(p.archivos[p.entrada]!), isTrue, reason: p.nombre);
    }
  });

  test('sin detalle: app de Flutter sin gastar modelo', () async {
    final r = MemoryRepo.nuevo('test');
    final (res, _, llamadas) = await correr(r, 'crea una app flutter web', (_) => '');
    expect(llamadas, 0);
    expect(r.files.names, containsAll(['pubspec.yaml', 'lib/main.dart', 'web/index.html']));
    expect(r.files.names, isNot(contains('src/index.js')));
    expect(res.verificado || res.duda, isFalse);
    expect(res.evidencia.join(), contains('no se puede compilar Flutter'));
  });

  test('con detalle: adapta un archivo, y uno roto no sustituye a la plantilla', () async {
    final bueno = Plantilla.todas.first.archivos['lib/main.dart']!.replaceAll('Mi app', 'Compras');
    var r = MemoryRepo.nuevo('test');
    final (res, _, n) = await correr(r, 'crea una app flutter de compras',
        (i) => i == 0 ? '${_f}dart\nvoid main() { runApp(\n$_f' : '${_f}dart\n$bueno$_f');
    expect(n, 2);
    expect(r.files.contents('lib/main.dart'), contains("'Compras'"));
    expect(res.evidencia.join(), contains('sin comprobar'));

    r = MemoryRepo.nuevo('test');
    final (mal, _, _) = await correr(r, 'crea una app flutter de compras', (_) => 'Instala Flutter');
    expect(r.files.contents('lib/main.dart'), contains('runApp('));
    expect(mal.respuesta, contains('no consiguió'));
  });

  test('en un proyecto empezado con otra cosa avisa y no toca nada', () async {
    final r = MemoryRepo({'src/a.js': 'module.exports = 1;\n'});
    final (res, _, n) = await correr(r, 'crea una app flutter web', (_) => '');
    expect(n, 0);
    expect(r.files.modified, isEmpty);
    expect(res.respuesta, contains('Proyecto nuevo'));
  });

  test('el ejemplo inicial no cuenta como trabajo del agente y no insiste sin fin', () async {
    final r = MemoryRepo.nuevo('test');
    final (res, log, n) = await correr(r, 'añade una función despedida', (_) => 'No sé.');
    expect(res.verificado || res.duda, isFalse);
    expect(res.evidencia, ['No se ha modificado ningún archivo.']);
    expect(n, lessThanOrEqualTo(5)); // el plan y cuatro intentos
    expect(log.where((l) => l.startsWith('PRUEBAS OK')),
        everyElement(contains('antes de cambiar nada')));
  }, skip: JsLocal.disponible ? false : 'sin QuickJS');

  test('entiende «write ruta →», que el modelo copia de las notas', () {
    final a = AccionModelo.leerTodas('write src/index.js →\n${_f}javascript\nlet a = {};\n$_f');
    expect(a.single, {'tool': 'write', 'file': 'src/index.js', 'content': 'let a = {};\n'});
  });

  test('ventana en la web sin saber la memoria', () {
    expect(ContextPolicy.elegir('web', null, bytes: 1100 << 20, kvPorToken: 28672), 4096);
    expect(ContextPolicy.elegir('web', null, bytes: 1900 << 20, kvPorToken: 28672), 2048);
    expect(ContextPolicy.elegir('web', null), 2048);
  });
}
