// Rápido y a fondo, el cambio que se enseña antes de acabar, los ejemplos de la
// persona y a quién se da la razón cuando prueba y código no coinciden.
import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/casos.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/ejemplo_persona.dart';
import 'package:vierordt/services/code/js_local.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/orden_archivo.dart';
import 'package:vierordt/services/code/repository.dart';
import 'package:vierordt/services/code/tarea_code.dart';

const _f = '```';
String write(String ruta, String c) => '{"tool":"write","file":"$ruta"}\n$_f\n$c\n$_f\n';

MemoryRepo proyecto() => MemoryRepo({
      'src/texto.js': "exports.mayus = (s) => s.toUpperCase();\n",
      'test/texto.test.js': "const test = require('node:test');\nconst a = require('node:assert');\n"
          "const t = require('../src/texto');\ntest('mayus', () => a.equal(t.mayus('a'), 'A'));\n",
    });

const _bien = "exports.mayus = (s) => s.toUpperCase();\n"
    "exports.iniciales = (s) => s.split(' ').map((p) => p[0]).join('').toUpperCase();\n";

void main() {
  if (!JsLocal.disponible) return;
  late List<String> registro;
  late int llamadas;
  setUp(() {
    registro = [];
    llamadas = 0;
  });

  TareaCode tarea(LocalRepo r, String Function(int, String) guion) => TareaCode(
      r, const ContextPolicy(8192),
      (s, x, {maxTokens, temperatura}) async => guion(++llamadas, '$s\n$x'), registro.add, () => false);

  const encargo = 'Añade en src/texto.js la función iniciales(s) que da las iniciales en mayúsculas';

  test('rápido: pasa las pruebas, no gasta más modelo y nunca dice verificado', () async {
    final r = proyecto();
    final t = tarea(r, (n, _) => write('src/texto.js', _bien))..aFondo = false;
    final x = await t.ejecutar(encargo, ModoCode.programar);
    expect((x.verificado, x.duda), (false, true));
    expect(llamadas, 2);
    expect(x.evidencia.join('\n'), contains('Modo rápido'));

    // Un ejemplo de la persona se ejecuta de verdad, y según salga.
    final mal = await EjemploPersona.probar(r, "iniciales('luis sanz') da 'XX'");
    expect((mal.ejecutado, mal.pasa), (true, false));
    expect(x.conEjemplo(x.faltan.first, '', mal).verificado, isFalse);
    final bien = await EjemploPersona.probar(r, "iniciales('luis sanz') da 'LS'");
    expect((bien.ejecutado, bien.pasa), (true, true));
    final y = x.conEjemplo(x.faltan.first, "iniciales('luis sanz') da 'LS'", bien);
    expect(y.faltan, isNot(contains(x.faltan.first)));
  });

  test('a fondo: avisa en cuanto se puede revisar y se puede no esperar', () async {
    final r = proyecto();
    late TareaCode t;
    var avisos = 0;
    t = tarea(r, (n, _) => n <= 2 ? write('src/texto.js', _bien) : 'no sé');
    t.alPasar = () {
      avisos++;
      expect(r.files.contents('src/texto.js'), contains('iniciales'));
      t.bastaDeComprobar();
    };
    final x = await t.ejecutar(encargo, ModoCode.programar);
    expect(avisos, 1);
    expect(x.verificado, isFalse);
  });

  // Un modelo pequeño escribe bien la prueba (el valor lo da el encargo) y mal el código.
  test('si el encargo da el valor, se corrige el código y no se tira la prueba', () async {
    final r = proyecto();
    const prueba = "const test = require('node:test');\nconst a = require('node:assert');\n"
        "const t = require('../src/texto');\ntest('ini', () => a.equal(t.iniciales('ana maria ruiz'), 'AMR'));\n";
    final mal = _bien.replaceFirst('p[0]', 'p');
    final vistos = <String>[];
    final x = await tarea(r, (n, p) {
      vistos.add(p);
      return n <= 2 ? '${write('src/texto.js', mal)}${write('test/ini.test.js', prueba)}' : write('src/texto.js', _bien);
    }).ejecutar("$encargo. Por ejemplo, iniciales('ana maria ruiz') da 'AMR'", ModoCode.programar);
    expect(r.files.contents('src/texto.js').trim(), _bien.trim());
    expect(r.files.names, contains('test/ini.test.js'));
    expect(x.verificado, isTrue, reason: '${x.evidencia}\n${registro.join('\n')}');
    expect(registro, contains('Encargo · se cumple el ejemplo que da'));
  });

  test('con el ejemplo del encargo sin cumplir, nunca se verifica', () async {
    final r = proyecto();
    final x = await tarea(r, (n, _) => write('src/texto.js', _bien.replaceFirst('p[0]', 'p')))
        .ejecutar("$encargo. Por ejemplo, iniciales('ana maria ruiz') da 'AMR'", ModoCode.programar);
    expect((x.verificado, x.duda), (false, false), reason: registro.join('\n'));
    expect(registro, contains('Encargo · no se cumple el ejemplo que da'));
  });

  test('el ejemplo del encargo cuenta también en modo rápido', () async {
    for (final (codigo, duda, dice) in [
      (_bien, true, 'El ejemplo de tu encargo se cumple, y antes'),
      (_bien.replaceFirst('p[0]', 'p'), false, 'NO cumple lo que dice tu encargo'),
    ]) {
      final r = proyecto();
      final x = await (tarea(r, (n, _) => write('src/texto.js', codigo))..aFondo = false)
          .ejecutar("$encargo. Por ejemplo, iniciales('ana maria ruiz') da 'AMR'", ModoCode.programar);
      expect((x.verificado, x.duda), (false, duda));
      expect(x.evidencia.join(), contains(dice));
      expect(r.files.created, isEmpty);
    }
  });

  test('ejemplos del encargo sin escribir la llamada', () {
    List<String> l(String t) => [for (final c in Casos.delEncargo(t)) '${c.llama}=${c.da}'];
    expect(l("Añade una función iniciales(nombre) sin separadores: 'ana maría ruiz' da 'AMR'. Ignora los espacios."),
        ["iniciales('ana maría ruiz')='AMR'"]);
    expect(l("largo(texto: string) cuenta letras: 'sol' devuelve 3 y 'a b' da 2"), ["largo('sol')=3", "largo('a b')=2"]);
    expect(l("romano(n) pasa a números romanos: romano(4) da 'IV'"), ["romano(4)='IV'"]);
    // Lo que describe el fallo no es lo que se quiere.
    expect(l("parte(1.5) da '1.5 B' y debería dar '1 B'; lo demás sale bien"), ["parte(1.5)='1 B'"]);
    expect(l('corta(20.0, 0) da "2" y debe dar "20". Solo eso'), ['corta(20.0, 0)="20"']);
    for (final t in ["micros('a') da 501901 en vez de 501902", 'f(2) da 3, que es un error', 'Ahora f(2) da 3',
        'f(2) da 3 y no 4', 'f(2) da 3 pero debería redondear']) {
      expect(l(t), isEmpty, reason: t);
    }
    expect(l("resumir() agrupa en rangos: [1, 2, 3, 5] da '1-3,5'. Pueden llegar repetidos"), ["resumir([1, 2, 3, 5])='1-3,5'"]);
    expect(l("formatear() usa dos cifras: 3725 da '1:02:05'."), ["formatear(3725)='1:02:05'"]);
    expect(l("formatear() aplica descuento a partir de 100 da 'x'"), isEmpty);
    for (final t in ["f(a) y g(b): 'x' da 'y'", "une(a, b): 'x' da 'y'", "etiqueta(x): 'vip' da 'V' si paga", "'x' da 'y'"]) {
      expect(l(t), isEmpty, reason: t);
    }
  });

  test('un ejemplo con números también cuenta en QuickJS', () async {
    final r = proyecto();
    r.files.updateCopy('src/texto.js', "${r.original('src/texto.js')}exports.largo = (s) => s.length;\n", r.original('src/texto.js'));
    final bien = await EjemploPersona.ejecutar(r, Casos.delEncargo("largo('sol') da 3"));
    expect((bien.pasa, bien.antesFallaba), (true, true), reason: bien.detalle);
    expect((await EjemploPersona.ejecutar(r, Casos.delEncargo("largo('sol') da 4"))).pasa, isFalse);
  });

  test('órdenes de archivos: solo las que no dejan dudas', () {
    const n = ['src/a.js', 'src/b.js', 'lib/b.js', 'test/a.test.js'];
    (String, String?)? l(String t) => switch (OrdenArchivo.leer(t, n)) { final o? => (o.de, o.a), _ => null };
    expect(l('Borra src/a.js'), ('src/a.js', null));
    expect(l('elimina el archivo `a.js`'), ('src/a.js', null));
    expect(l('Renombra src/a.js a c.js'), ('src/a.js', 'src/c.js'));
    expect(l('mueve a.js a lib/'), ('src/a.js', 'lib/a.js'));
    expect(l('Mueve src/a.js a la carpeta lib'), ('src/a.js', 'lib/a.js'));
    expect(l('move src/a.js to core/x/a.js'), ('src/a.js', 'core/x/a.js'));
    for (final t in ['Borra b.js', 'borra la función vieja de src/a.js', 'Borra src/a.js si no se usa', 'no borres src/a.js',
        'mueve a.js a utilidades', 'mueve src/b.js a lib/b.js', 'borra src/z.js', 'quita los espacios']) {
      expect(l(t), isNull, reason: t);
    }
  });

  test('«borra» y «renombra» se hacen y comprueban sin modelo', () async {
    final r = MemoryRepo({
      ...proyecto().base,
      'src/viejo.js': 'module.exports = 1;\n',
      'src/uso.js': "const t = require('./texto');\nmodule.exports = () => t.mayus('x');\n",
    });
    final x = await tarea(r, (n, _) => fail('no hace falta el modelo'))
        .ejecutar('Borra src/viejo.js, que ya no se usa, y renombra src/texto.js a letras.js', ModoCode.programar);
    expect(x.verificado, isTrue, reason: '${x.evidencia}');
    expect(r.files.deleted, unorderedEquals(['src/viejo.js', 'src/texto.js']));
    expect(r.files.contents('src/uso.js'), contains("require('./letras')"));
    expect(r.files.contents('test/texto.test.js'), contains("'../src/letras'"));
  });

  test('si otro archivo lo importa, lo arregla el modelo y no lo vuelve a crear', () async {
    final r = MemoryRepo({
      ...proyecto().base,
      'src/viejo.js': 'exports.x = 1;\n',
      'src/uso.js': "const v = require('./viejo');\nmodule.exports = () => v.x;\n",
    });
    final x = await tarea(r, (n, _) => n == 1 ? 'plan'
        : '${write('src/uso.js', 'module.exports = () => 1;')}{"tool":"delete","file":"src/viejo.js"}\n'
            '${write('src/viejo.js', 'exports.x = 2;')}').ejecutar('Borra src/viejo.js', ModoCode.programar);
    expect(r.files.names, isNot(contains('src/viejo.js')));
    expect(registro, contains('Rechazado · src/viejo.js ya no existe, como pide el encargo.'));
    expect(x.verificado, isTrue, reason: '${x.evidencia}\n${registro.join('\n')}');
  });

  test('en disco, lo que borra o mueve el agente vuelve entero', () async {
    final d = Directory.systemTemp.createTempSync('borra-');
    addTearDown(() => d.deleteSync(recursive: true));
    proyecto().base.forEach((n, t) => File('${d.path}/$n')
      ..createSync(recursive: true)
      ..writeAsStringSync(t));
    final r = await LocalRepo.open(d.path);
    final antes = r.files.foto();
    await tarea(r, (n, _) => fail('sin modelo')).ejecutar('Mueve src/texto.js a src/letras.js', ModoCode.programar);
    expect(r.files.deleted, ['src/texto.js']);
    expect(r.original('src/texto.js'), contains('mayus'));
    expect(r.parche(), contains('-exports.mayus'));
    r.files.volver(antes, r.original);
    expect(r.files.contents('src/texto.js'), contains('mayus'));
  }, skip: LocalRepo.supported ? false : 'Escritorio');

  test('si nada pasa, se entrega la última versión que se puede ejecutar', () async {
    final r = proyecto();
    final x = await tarea(r, (n, _) => write('src/texto.js',
            n <= 2 ? "exports.mayus = (s) => s;" : 'exports.mayus = (s => ${'(' * n}'))
        .ejecutar('Haz más rápida la función mayus', ModoCode.programar);
    expect((x.verificado, x.duda), (false, false));
    expect(r.files.contents('src/texto.js'), contains('=> s;'), reason: registro.join('\n'));
  });

  test('una orden mal escrita no se guarda como si fuera la prueba', () async {
    final r = proyecto();
    var veces = 0;
    final x = await tarea(r, (n, entrada) {
      if (!entrada.contains('escribe SOLO el archivo de pruebas')) {
        return write('src/texto.js', 'exports.mayus = (s) => String(s).toUpperCase();');
      }
      return ++veces == 1
          ? '```json\n["tool":"write","file":"test/nueva_texto.test.js"]\n```'
          : "```js\nconst test = require('node:test');\nconst assert = require('node:assert/strict');\n"
              "const { mayus } = require('../src/texto');\ntest('números', () => assert.equal(mayus(7), '7'));\n```";
    }).ejecutar('Haz que mayus admita números. Escribe pruebas', ModoCode.programar);
    expect(veces, greaterThan(1));
    expect(registro.join('\n'), isNot(contains('SyntaxError')));
    expect(r.files.created.map(r.files.contents).join(), contains("mayus(7), '7'"), reason: x.respuesta);
  });

  test('el ejemplo del encargo corrige desde el principio y hace de prueba', () async {
    final r = proyecto();
    final entradas = <String>[];
    final x = await tarea(r, (n, entrada) {
      entradas.add(entrada);
      if (entrada.contains('escribe SOLO el archivo de pruebas')) return '```js\n["tool"\n```';
      return write('src/texto.js', entrada.contains("inicial('ana') tiene que dar 'A'") || entrada.contains("got \"ana\"")
          ? "exports.mayus = (s) => s.toUpperCase();\nexports.inicial = (s) => s[0].toUpperCase();"
          : 'exports.mayus = (s) => s.toUpperCase();\nexports.inicial = (s) => s;');
    }).ejecutar("Añade inicial(texto), exportada: 'ana' da 'A'. Escribe pruebas", ModoCode.programar);
    expect(r.files.contents('src/texto.js'), contains('s[0]'), reason: registro.join('\n'));
    expect(r.files.created.map(r.files.contents).join(), contains("inicial('ana')"), reason: registro.join('\n'));
    expect(x.duda || x.verificado, isTrue, reason: '${x.evidencia}');
  });

  test('sin saber cuántos argumentos son, el ejemplo no se usa', () {
    final r = proyecto();
    final c = Casos.delEncargo("mayus() pone mayúsculas: 'a' da 'A'");
    expect(EjemploPersona.seguros(r.files, c), hasLength(1));
    r.files.updateCopy('src/texto.js', 'exports.mayus = (s, idioma) => s;', r.original('src/texto.js'));
    expect(EjemploPersona.seguros(r.files, c), isEmpty);
  });
}
