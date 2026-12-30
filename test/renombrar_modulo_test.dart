import 'package:test/test.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/renombrar_modulo.dart';
import 'package:vierordt/services/code/tarea_code.dart';

import '../tool/matriz_code.dart';

const _a = 'datos/limites.ts', _b = 'ui/control.ts';
const _orden = 'Renombra aforo por cupo en @$_b y @$_a.';
const _base = {
  _a: '/* aforo 🌱 */ export const aforo = 30;\r\n',
  _b: "import { aforo } from '../datos/limites.ts';\n"
      "const titulo = 'aforo'; // aforo\n"
      "export const aforoMax = aforo + aforo;\n",
};

class _ConSuite extends MemoryRepo {
  _ConSuite() : super(_base);
  int ensayos = 0;
  bool manual = false;

  @override
  bool get puedeProbar => true;
  @override
  bool get canTest => true;
  @override
  Future<TestResult> test() async {
    ensayos++;
    if (manual && ensayos == 2) {
      files.dePersona.add(_a);
      files.updateCopy(_a, 'mi texto', original(_a));
    }
    return (passed: ensayos == 1, output: 'ensayo $ensayos');
  }
}

Future<ResultadoTarea> ejecutar(MemoryRepo repo, [String orden = _orden]) =>
    TareaCode(repo, const ContextPolicy(4096), (s, x, {maxTokens, temperatura}) async {
      fail('Este encargo no necesita inferencia.');
    }, (_) {}, () => false).ejecutar(orden, ModoCode.programar);

void main() {
  test('corrige el prefijo del ejemplo solo para reemplazos anclados', () async {
    for (final real in [false, true]) {
      const ruta = 'src/dato.js';
      const original = 'export const dato = 7;\n';
      final repo = MemoryRepo({ruta: original, if (real) 'ruta/$ruta': original});
      final objetivo = real ? 'ruta/$ruta' : ruta;
      var turno = 0;
      final eventos = <String>[];
      await TareaCode(repo, const ContextPolicy(4096), (s, x, {maxTokens, temperatura}) async {
        turno++;
        if (repo.files.modified.isNotEmpty) return '{"final":"Hecho"}';
        return '{"tool":"replace","file":"ruta/src/dato.js","old":"dato = 7","new":"dato = 8"}';
      }, eventos.add, () => turno > 8).ejecutar('Cambia 7 por 8 en @$objetivo', ModoCode.programar);
      expect(repo.files.contents(objetivo), contains('dato = 8'), reason: '$objetivo $eventos');
      if (real) expect(repo.files.contents(ruta), original);
      expect(repo.files.names.length, real ? 2 : 1);
    }
  });

  test('no crea un árbol fantasma con la ruta del ejemplo', () async {
    final repo = MemoryRepo({'README.md': 'Proyecto'});
    var turno = 0;
    final eventos = <String>[];
    await TareaCode(repo, const ContextPolicy(4096), (s, x, {maxTokens, temperatura}) async {
      turno++;
      return '{"tool":"write","file":"ruta/archivo.ext","content":"ejemplo"}';
    }, eventos.add, () => turno > 5).ejecutar('Crea src/dato.js', ModoCode.programar);
    expect(repo.files.names, isNot(contains('ruta/archivo.ext')));
    expect(eventos.any((x) => x.contains('ruta/ es un ejemplo')), isTrue);
  });

  test('el modelo tampoco puede escribir fuera del renombrado explícito', () async {
    final repo = MemoryRepo({..._base, _b: '${_base[_b]}function f() { return aforo; }\n',
      'README.md': 'original\n'});
    var llamadas = 0;
    final eventos = <String>[];
    await TareaCode(repo, const ContextPolicy(4096), (s, x, {maxTokens, temperatura}) async {
      llamadas++;
      return '{"tool":"replace","file":"README.md","old":"original","new":"ajeno"}';
    }, eventos.add, () => llamadas > 5).ejecutar(_orden, ModoCode.programar);
    expect(llamadas, greaterThan(0));
    expect(repo.files.contents('README.md'), 'original\n');
    expect(eventos.any((x) => x.contains('no figura entre los archivos')), isTrue);
  });

  test('conserva Unicode, comentarios, cadenas, finales de línea y prefijos', () async {
    final repo = MemoryRepo(_base);
    final r = await ejecutar(repo);
    expect(r.verificado, isFalse);
    expect(repo.files.contents(_a), '/* aforo 🌱 */ export const cupo = 30;\r\n');
    expect(repo.files.contents(_b), "import { cupo } from '../datos/limites.ts';\n"
        "const titulo = 'aforo'; // aforo\n"
        "export const aforoMax = cupo + cupo;\n");
  });

  test('combina importaciones directas y alias sin alterar nombres locales', () async {
    const c = 'ui/otro.ts';
    const linea = "  import { minimo as min, /* 🌱 */ aforo as limite } from '../datos/limites.ts';\r\n";
    const resto = "const aforo = 5;\r\nexport const total = limite + min + aforo;\r\n";
    final repo = MemoryRepo({
      ..._base,
      _a: 'export const minimo = 1;\n${_base[_a]}',
      c: linea + resto,
    });
    await ejecutar(repo, 'Renombra aforo a cupo en @$_a, @$_b y @$c');
    expect(repo.files.contents(c), linea.replaceFirst('aforo', 'cupo') + resto);
    expect(repo.files.contents(_b), contains('cupo + cupo'));
    expect(repo.files.contents(_a), contains('export const cupo = 30;'));
  });

  test('un alias idéntico conserva sus usos y respeta comentarios internos', () async {
    const fuente = "import { /*aforo*/ aforo /*as*/ as aforo } from '../datos/limites.ts';\n"
        "export const total = aforo + aforo;\n";
    final repo = MemoryRepo({..._base, _b: fuente});
    await ejecutar(repo);
    expect(repo.files.contents(_b), fuente.replaceFirst(' aforo /', ' cupo /'));
  });

  test('rechaza alias ambiguos o incompletos sin generar un lote parcial', () {
    for (final lista in ['aforo as', 'aforo as x, otro as x', 'aforo as x, aforo',
                         'aforo as x,', 'aforo as x as y']) {
      final repo = MemoryRepo({..._base, _b: "import { $lista } from '../datos/limites.ts';\n"});
      expect(RenombrarModulo.pedido(_orden)!.calcular(repo.files), isNull, reason: lista);
      expect(repo.files.modified, isEmpty);
    }
  });

  test('nombre en uso, referencia exterior, import errado o archivo en edición', () async {
    final casos = [
      MemoryRepo({..._base, _a: 'const cupo = 8;\n${_base[_a]}'}),
      MemoryRepo({..._base, 'otra.ts': 'usar(aforo);'}),
      MemoryRepo({..._base, _b: _base[_b]!.replaceFirst('limites', 'cajas')}),
      MemoryRepo(_base)..files.dePersona.add(_b),
    ];
    for (final repo in casos) {
      expect((await ejecutar(repo)).verificado, isFalse);
      expect(repo.files.modified, isEmpty);
    }
  });

  test('no confunde peticiones parciales ni código con ámbitos', () {
    expect(RenombrarModulo.pedido('$_orden Y añade otro archivo.'), isNull);
    expect(RenombrarModulo.pedido('Renombra a a b en @uno.js y @uno.js'), isNull);
    final repo = MemoryRepo({..._base, _b: '${_base[_b]}function suma(aforo) { return aforo; }\n'});
    expect(RenombrarModulo.pedido(_orden)!.calcular(repo.files), isNull);
  });

  test('revierte una regresión sin pisar una edición manual simultánea', () async {
    for (final manual in [false, true]) {
      final repo = _ConSuite()..manual = manual;
      expect((await ejecutar(repo)).verificado, isFalse);
      expect(repo.ensayos, 2);
      expect(repo.files.contents(_a), manual ? 'mi texto' : _base[_a]);
      expect(repo.files.contents(_b), _base[_b]);
    }
  });

  test('regresión sobre las variantes de renombrado, sin respuestas del modelo', () async {
    final casos = matrizCode().where((c) => c.id.startsWith('refactor-'));
    expect(casos, isNotEmpty);
    for (final caso in casos) {
      final repo = MemoryRepo(caso.archivos);
      final r = await ejecutar(repo, caso.objetivo);
      expect(caso.acepta(repo.files, r.respuesta), isTrue, reason: caso.id);
    }
  });
}
