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
  test('conserva Unicode, comentarios, cadenas, finales de línea y prefijos', () async {
    final repo = MemoryRepo(_base);
    final r = await ejecutar(repo);
    expect(r.verificado, isFalse);
    expect(repo.files.contents(_a), '/* aforo 🌱 */ export const cupo = 30;\r\n');
    expect(repo.files.contents(_b), "import { cupo } from '../datos/limites.ts';\n"
        "const titulo = 'aforo'; // aforo\n"
        "export const aforoMax = cupo + cupo;\n");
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
