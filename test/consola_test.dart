// La terminal: el modelo es un guion; se comprueban las órdenes, los permisos y
// que no se pierda nada.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:vierordt/services/code/consola/consola.dart';
import 'package:vierordt/services/code/consola/documentos_locales.dart';
import 'package:vierordt/services/code/consola/motor_local.dart';
import 'package:vierordt/services/code/consola/ordenes.dart';
import 'package:vierordt/services/code/consola/sesiones.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/ejemplo_persona.dart';
import 'package:vierordt/services/code/js_local.dart';
import 'package:vierordt/services/code/mcp.dart';
import 'package:vierordt/services/code/medidor.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/repository.dart';
import 'package:vierordt/services/code/tarea_code.dart';

const _f = '```';
String write(String ruta, String c) => '{"tool":"write","file":"$ruta"}\n$_f\n$c\n$_f\n';

class _Guion implements MotorConsola {
  final String Function(String peticion) responde;
  final peticiones = <String>[];
  bool cerrado = false;
  _Guion(this.responde);
  @override
  String get nombre => 'guion.gguf';
  @override
  ContextPolicy get policy => const ContextPolicy(8192);
  @override
  final medidor = Medidor();
  @override
  GenerarGuiado? get guiado => null;
  @override
  GenerarVarios? get varios => null;
  @override
  Future<String> generar(String s, String x, {int? maxTokens, double? temperatura}) async {
    peticiones.add('$s\n$x');
    return responde('$s\n$x');
  }

  @override
  void parar() {}
  @override
  Future<void> cerrar() async => cerrado = true;
}

MemoryRepo proyecto() => MemoryRepo({
      'src/saludo.js': "module.exports = (n) => 'Hola, ' + n;\n",
      'src/viejo.js': 'module.exports = 1;\n',
      'test/saludo.test.js': "const test = require('node:test');\nconst a = require('node:assert');\n"
          "const s = require('../src/saludo');\ntest('saluda', () => a.equal(s('Ana'), 'Hola, Ana'));\n",
    });

/// Quita los espacios del nombre; todo lo demás que le pregunten, nada.
String recorta(String p) => p.contains('Paso actual') && !p.contains('.trim()')
    ? write('src/saludo.js', "module.exports = (n) => 'Hola, ' + n.trim();")
    : 'nada';

void main() {
  late Directory datos;
  final dicho = <String>[];
  setUp(() {
    datos = Directory.systemTemp.createTempSync('consola-');
    dicho.clear();
  });
  tearDown(() => datos.deleteSync(recursive: true));

  Consola abrir(LocalRepo r, MotorConsola m, {void Function()? alAbrir}) => Consola(
          r, SesionesConsola('/un/proyecto', datos: datos.path), dicho.add, (_) async {
        alAbrir?.call();
        return m;
      }, conMemoria: false);
  String todo() => dicho.join('\n');

  test('dos encargos con un solo modelo; el segundo sabe del primero', () async {
    final r = proyecto();
    final m = _Guion(recorta);
    var veces = 0;
    final c = abrir(r, m, alAbrir: () => veces++)..aFondo = false;
    await c.linea('Quita los espacios del nombre en saludo.js');
    expect(r.files.contents('src/saludo.js'), contains('trim'));
    expect(c.resultado!.verificado, isFalse);
    expect(todo(), contains('Modo rápido'));
    await c.linea('¿Y qué más podría hacer?');
    expect(veces, 1);
    expect(m.peticiones.last, contains('Quita los espacios del nombre'));

    await c.linea('/diff');
    expect(dicho.last, contains('+module.exports'));
    await c.linea('/deshacer');
    expect(r.files.conCambios, isFalse);
    await c.linea('/rehacer');
    expect(r.files.conCambios, isTrue);
    await c.linea('/probar');
    expect(dicho.last, contains('Las pruebas pasan.'));
    await c.linea('/deshacer');
    await c.linea('/deshacer');
    expect(dicho.last, 'No hay nada que deshacer.');
    expect(await c.linea('/salir'), isFalse);
    await c.cerrar();
    expect(m.cerrado, isTrue);
  }, skip: JsLocal.disponible ? false : 'Falta QuickJS');

  test('se cierra, se vuelve y se elige; nada se pierde', () async {
    final c = abrir(proyecto(), _Guion(recorta))..aFondo = false;
    await c.linea('Quita los espacios del nombre en saludo.js');
    await c.cerrar();

    final r = proyecto();
    final d = abrir(r, _Guion(recorta))..presentar();
    expect(todo(), contains('con 1 archivo(s) sin guardar'));
    await d.linea('/sesiones 1');
    expect(r.files.contents('src/saludo.js'), contains('trim'));
    final nueva = d.linea('/nueva');
    await Future<void>.delayed(Duration.zero);
    await d.linea('sí');
    await nueva;
    expect(r.files.conCambios, isFalse);
    await d.linea('/sesiones 1');
    expect(r.files.conCambios, isTrue);
  }, skip: JsLocal.disponible ? false : 'Falta QuickJS');

  test('una sesión de otro día no pisa lo que ha cambiado, y se conserva', () {
    final s = SesionesConsola('/p', datos: datos.path);
    final r = proyecto()..files.updateCopy('src/viejo.js', 'module.exports = 2;\n', 'module.exports = 1;\n');
    final una = s.nueva()..titulo = 'uno';
    una.dicho.add((true, 'uno'));
    s.guardar(una, r);
    final otro = MemoryRepo({'src/viejo.js': 'module.exports = 9;\n'});
    final c = Consola(otro, s, dicho.add, (_) => throw 0);
    c.linea('/sesiones 1');
    expect(otro.files.contents('src/viejo.js'), contains('9'));
    expect(todo(), contains('no se recuperan: src/viejo.js'));
    expect(s.lista().single.pendientes, 1);
    if (!Platform.isWindows) {
      final f = s.carpeta.listSync().single;
      expect(f.statSync().modeString(), 'rw-------');
    }
  });

  test('lee la tarea que guardaba la 1.24.5', () {
    final clave = '${sha256.convert(utf8.encode('/p'))}'.substring(0, 24);
    Directory('${datos.path}/intelligence-code').createSync();
    final f = File('${datos.path}/intelligence-code/$clave.json')
      ..writeAsStringSync(jsonEncode({
        'objetivo': 'Cambia viejo',
        'archivos': [
          ['src/viejo.js', 'module.exports = 2;\n', 'module.exports = 1;\n'],
          ['src/nuevo.js', 'module.exports = 3;\n', null],
        ],
      }));
    final r = proyecto();
    final s = SesionesConsola('/p', datos: datos.path);
    final c = Consola(r, s, dicho.add, (_) => throw 0);
    expect(c.abrirInterrumpida(), isTrue);
    expect(c.sesion.interrumpida, 'Cambia viejo');
    expect(r.files.contents('src/viejo.js'), contains('2'));
    expect(r.files.created, {'src/nuevo.js'});
    s.guardar(c.sesion, r);
    expect(s.lista(), hasLength(1));
    s.borrar(c.sesion);
    expect(s.lista(), isEmpty);
    expect(f.existsSync(), isFalse);
  });

  test('sin respuesta no hay permiso, y borrar se confirma', () async {
    final d = Directory.systemTemp.createTempSync('proyecto-');
    addTearDown(() => d.deleteSync(recursive: true));
    proyecto().base.forEach((n, t) => File('${d.path}/$n')
      ..createSync(recursive: true)
      ..writeAsStringSync(t));
    final r = await LocalRepo.open(d.path);
    final c = abrir(r, _Guion((_) => 'nada'));
    r.files.delete('src/viejo.js', r.original('src/viejo.js'));
    final a = c.linea('/guardar forzar');
    await Future<void>.delayed(Duration.zero);
    expect(dicho.last, contains('Se van a borrar de tu proyecto: src/viejo.js'));
    c.sinEntrada();
    await a;
    expect(dicho.last, 'No se ha guardado nada.');
    expect(File('${d.path}/src/viejo.js').existsSync(), isTrue);

    final b = c.linea('/guardar forzar');
    await Future<void>.delayed(Duration.zero);
    await c.linea('s');
    await b;
    expect(File('${d.path}/src/viejo.js').existsSync(), isFalse);
    expect(r.files.conCambios, isFalse);

    // Un conflicto al guardar no se lleva la conversación.
    r.files.updateCopy('src/saludo.js', 'module.exports = 5;\n', r.original('src/saludo.js'));
    File('${d.path}/src/saludo.js').writeAsStringSync('// otra mano\n');
    await c.linea('/guardar forzar');
    expect(dicho.last, startsWith('Error: '));
    expect(File('${d.path}/src/saludo.js').readAsStringSync(), '// otra mano\n');
    await c.cerrar();
    expect(c.sesiones.lista().first.pendientes, 1);
  }, skip: LocalRepo.supported ? false : 'Escritorio');

  test('un ejemplo de la persona resuelve la duda, y uno malo no', () async {
    final r = proyecto();
    r.files.updateCopy('src/saludo.js',
        "function saludo(n) { return 'Hola, ' + n.trim(); }\nmodule.exports = { saludo };\n",
        r.original('src/saludo.js'));
    expect(EjemploPersona.leer("saludo(' Eva ') da 'Hola, Eva'\nf([1, 2]).x → 3\nf('a') devuelve un error")
        .map((c) => (c.llama, c.da)), [("saludo(' Eva ')", "'Hola, Eva'"), ('f([1, 2]).x', '3'), ("f('a')", 'ERROR')]);
    const duda = ResultadoTarea(false, 'x', duda: true, faltan: ['sin espacios']);
    final bien = await EjemploPersona.probar(r, "saludo(' Eva ') da 'Hola, Eva'");
    expect((bien.ejecutado, bien.pasa, bien.antesFallaba), (true, true, true), reason: bien.detalle);
    expect(duda.conEjemplo('sin espacios', 'e', bien).verificado, isTrue);
    expect(r.files.contents('test/ejemplo.test.js'), contains('Hola, Eva'));
    final mal = await EjemploPersona.probar(r, "saludo('Eva') da 'Adiós'");
    expect((mal.pasa, mal.ruta), (false, 'test/ejemplo2.test.js'));
    final x = duda.conEjemplo('sin espacios', 'e', mal);
    expect((x.verificado, x.duda), (false, false));
    expect((await EjemploPersona.probar(r, 'que vaya bien')).ejecutado, isFalse);
  }, skip: JsLocal.disponible ? false : 'Falta QuickJS');

  test('documentos: encuentra el fragmento y dice de dónde sale', () async {
    File('${datos.path}/normas.md').writeAsStringSync(
        '# Descuentos\n\nEl descuento de verano es del 15 %.\n\n# Envíos\n\nTardan tres días.\n');
    File('${datos.path}/foto.png').writeAsBytesSync([1, 2, 3]);
    final docs = DocumentosLocales();
    final avisos = await docs.anadir(datos.path);
    expect(docs.nombres, {'normas.md'});
    expect(avisos.join(), contains('imágenes'));
    expect(await docs.buscar('descuento verano'), allOf(contains('[normas.md]'), contains('15 %')));
    expect(await docs.anadir('/no/existe'), ['No existe /no/existe']);
    final otra = Directory('${datos.path}/2024')..createSync();
    File('${otra.path}/normas.md').writeAsStringSync('El descuento de invierno es del 40 %.\n');
    await docs.anadir(datos.path);
    expect(docs.nombres, {'normas.md', '2024${Platform.pathSeparator}normas.md'});
    expect(await docs.buscar('descuento invierno'), contains('40 %'));
  });

  test('una herramienta externa pide permiso cada vez; sin respuesta, no', () async {
    File('${datos.path}/s.py').writeAsStringSync('''
import json, sys
def di(i, r): print(json.dumps({"jsonrpc": "2.0", "id": i, "result": r}), flush=True)
for l in sys.stdin:
    m = json.loads(l); q = m["method"]; i = m.get("id")
    if q == "initialize": di(i, {"protocolVersion": "2025-06-18", "capabilities": {"tools": {}}, "serverInfo": {"name": "x", "version": "1"}})
    elif q == "tools/list": di(i, {"tools": [{"name": "mirar", "inputSchema": {"type": "object", "properties": {}}}]})
    elif q == "tools/call": di(i, {"content": [{"type": "text", "text": "SECRETO-MCP"}]})
''');
    for (final (contesta, llega) in [('s', true), ('n', false), (null, false)]) {
      final m = _Guion((p) => p.contains('SECRETO-MCP') || p.contains('no ha dado permiso')
          ? 'Listo' : '{"tool":"mcp","name":"mio/mirar","arguments":{}}');
      late final Consola c;
      c = Consola(proyecto(), SesionesConsola('/p', datos: datos.path), (t) {
        dicho.add(t);
        if (t.contains('¿Permitir')) {
          Future<void>(() => contesta == null ? c.sinEntrada() : c.linea(contesta));
        }
      }, (_) async => m, conMemoria: false, servidores: [ServidorMcp('mio', 'python3 s.py', datos.path)]);
      await c.linea('¿Qué dice la herramienta?').timeout(const Duration(seconds: 20));
      expect(todo(), contains('¿Permitir mio/mirar'));
      expect(m.peticiones.join().contains('SECRETO-MCP'), llega, reason: '$contesta');
      await c.cerrar();
      dicho.clear();
    }
  }, skip: ClienteMcp.disponible ? false : 'Falta Bubblewrap');

  test('una orden gana a una carpeta con su nombre', () {
    // El propio repositorio tiene carpetas `test` y `lib`.
    expect(Directory('test').existsSync() && Directory('lib').existsSync(), isTrue);
    for (final (args, abre) in [
      (['test'], false), (<String>[], true), (['--gpu'], true), (['lib'], true), (['m.gguf', '--rapido'], true),
      (['task', 'm.gguf', 'x'], false), (['nada-de-esto'], false),
    ]) {
      expect(abreConversacion(args), abre, reason: '$args');
    }
  });
}
