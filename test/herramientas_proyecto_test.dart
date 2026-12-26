import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:vierordt/services/code/filtro_fuentes.dart';
import 'package:vierordt/services/code/herramientas_proyecto.dart';
import 'package:vierordt/services/code/repository_io.dart' as repo;

/// Proyectos reales y pequeños por lenguaje: el correcto pasa, el roto falla y
/// la carpeta original no cambia.
void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('herr'));
  tearDown(() => dir.deleteSync(recursive: true));

  void escribe(Map<String, String> f) => f.forEach((n, t) =>
      File(p.join(dir.path, n))..createSync(recursive: true)..writeAsStringSync(t));
  List<String> arbol() => [
        for (final e in dir.listSync(recursive: true))
          '${p.relative(e.path, from: dir.path)}:${e is File ? e.readAsStringSync() : ''}'
      ]..sort();

  final aislado = Platform.environment['ANTICRISTO_BWRAP_TEST'] == '1';

  void lenguaje(String nombre, String fuente, String bien, String mal,
      Map<String, String> archivos) {
    test(nombre, () async {
      escribe(archivos);
      final h = HerramientasProyecto(dir.path)..detectar(archivos.keys);
      if (h.lista.isEmpty) return markTestSkipped('${h.faltan}');
      expect(h.lista.single.nombre, nombre);
      final antes = arbol();
      final ok = await (await repo.open(dir.path)).test();
      expect(ok.passed, isTrue, reason: ok.output);
      expect(arbol(), antes);
      escribe({fuente: archivos[fuente]!.replaceFirst(bien, mal)});
      final ko = await (await repo.open(dir.path)).test();
      expect(ko.passed, isFalse, reason: ko.output);
    },
        skip: aislado ? false : 'define ANTICRISTO_BWRAP_TEST=1',
        timeout: const Timeout(Duration(minutes: 4)));
  }

  lenguaje('pytest', 'suma.py', 'a + b', 'a - b', {
    'suma.py': 'def suma(a, b):\n    return a + b\n',
    'tests/test_suma.py':
        'from suma import suma\n\ndef test_suma():\n    assert suma(1, 2) == 3\n',
  });
  lenguaje('go test', 'suma.go', 'a + b', 'a - b', {
    'go.mod': 'module ej\n\ngo 1.21\n',
    'suma.go': 'package ej\n\nfunc Suma(a, b int) int { return a + b }\n',
    'suma_test.go': 'package ej\n\nimport "testing"\n\nfunc TestSuma(t *testing.T) {\n'
        '\tif Suma(1, 2) != 3 {\n\t\tt.Fatal("mal")\n\t}\n}\n',
  });
  lenguaje('cargo test', 'src/lib.rs', 'a + b', 'a - b', {
    'Cargo.toml': '[package]\nname = "ej"\nversion = "0.1.0"\nedition = "2021"\n',
    'src/lib.rs': 'pub fn suma(a: i32, b: i32) -> i32 { a + b }\n',
    'tests/suma.rs': '#[test]\nfn suma() { assert_eq!(ej::suma(1, 2), 3); }\n',
  });
  lenguaje('minitest', 'lib/suma.rb', 'a + b', 'a - b', {
    'lib/suma.rb': 'def suma(a, b) = a + b\n',
    'test/suma_test.rb': "require 'minitest/autorun'\nrequire 'suma'\n"
        'class SumaTest < Minitest::Test\n  def test_suma\n    assert_equal 3, suma(1, 2)\n  end\nend\n',
  });
  lenguaje('make test', 'dato.txt', 'tres', 'dos', {
    'dato.txt': 'tres\n',
    'main.c': 'int main(void) { return 0; }\n',
    'Makefile': 'test:\n\tgrep -q tres dato.txt\n',
  });

  lenguaje('node --test (TypeScript)', 'suma.ts', 'a + b', 'a - b', {
    'suma.ts': 'export function suma(a: number, b: number): number { return a + b; }\n',
    'test/suma.test.ts': "import { test } from 'node:test';\nimport assert from 'node:assert/strict';\n"
        "import { suma } from '../suma.ts';\ntest('suma', () => assert.equal(suma(1, 2), 3));\n",
  });
  lenguaje('java', 'src/ej/Suma.java', 'a + b', 'a - b', {
    'src/ej/Suma.java': 'package ej;\npublic class Suma { public static int suma(int a, int b) { return a + b; } }\n',
    'test/ej/SumaTest.java': 'package ej;\npublic class SumaTest {\n'
        '  public static void main(String[] args) { assert Suma.suma(1, 2) == 3 : "mal"; }\n}\n',
  });
  lenguaje('gcc', 'suma.c', 'a + b', 'a - b', {
    'suma.h': 'int suma(int a, int b);\n',
    'suma.c': '#include "suma.h"\nint suma(int a, int b) { return a + b; }\n',
    'main.c': '#include "suma.h"\nint main(void) { return suma(0, 0); }\n',
    'tests/test_suma.c': '#include <assert.h>\n#include "suma.h"\n'
        'int main(void) { assert(suma(1, 2) == 3); return 0; }\n',
  });
  // Pasa la prueba, pero lee fuera del vector: el vigilante de memoria lo ve.
  lenguaje('gcc', 'lib/total.cpp', 'i < n', 'i <= n', {
    'lib/total.hpp': 'int total(const int *v, int n);\n',
    'lib/total.cpp': '#include "total.hpp"\nint total(const int *v, int n) {\n'
        '  int t = 0;\n  for (int i = 0; i < n; i++) if (v[i] > 0) t++;\n  return t > 2 ? 2 : t;\n}\n',
    'total_test.cpp': '#include <cassert>\n#include <vector>\n#include "lib/total.hpp"\n'
        'int main() { std::vector<int> v{1, 1, 1}; assert(total(v.data(), 3) == 2); }\n',
  });
  lenguaje('dotnet test', 'Suma/Calculo.cs', 'a + b', 'a - b', {
    'Suma/Suma.csproj': _csproj(''),
    'Suma/Calculo.cs': 'public static class Calculo { public static int Suma(int a, int b) => a + b; }\n',
    // Restos de otra compilación: no deben entrar en la copia.
    'Suma/obj/Viejo.cs': 'esto no compila',
    'Suma.Tests/Suma.Tests.csproj': _csproj('<PackageReference Include="Microsoft.NET.Test.Sdk" Version="17.11.1" />'
        '<PackageReference Include="xunit" Version="2.9.2" />'
        '<PackageReference Include="xunit.runner.visualstudio" Version="2.8.2" />'
        '<ProjectReference Include="../Suma/Suma.csproj" />'),
    'Suma.Tests/CalculoTests.cs': 'using Xunit;\npublic class CalculoTests {\n'
        '  [Fact] public void Suma() => Assert.Equal(3, Calculo.Suma(1, 2));\n}\n',
  });
  lenguaje('ctest', 'suma.c', 'a + b', 'a - b', {
    'CMakeLists.txt': 'cmake_minimum_required(VERSION 3.16)\nproject(ej C)\nenable_testing()\n'
        'add_executable(prueba suma.c prueba.c)\nadd_test(NAME suma COMMAND prueba)\n',
    'suma.c': 'int suma(int a, int b) { return a + b; }\n',
    'prueba.c': 'int suma(int, int);\nint main(void) { return suma(1, 2) == 3 ? 0 : 1; }\n',
  });

  // Con las dependencias ya descargadas en el equipo (`mvn test`, `gradle test`).
  lenguaje('mvn test', 'src/main/java/ej/Suma.java', 'a + b', 'a - b', {
    'pom.xml': r'''
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <groupId>ej</groupId><artifactId>ej</artifactId><version>1</version>
  <properties>
    <maven.compiler.release>17</maven.compiler.release>
    <project.build.sourceEncoding>UTF-8</project.build.sourceEncoding>
  </properties>
  <dependencies><dependency>
    <groupId>org.junit.jupiter</groupId><artifactId>junit-jupiter</artifactId><version>5.11.4</version><scope>test</scope>
  </dependency></dependencies>
  <build><plugins><plugin><artifactId>maven-surefire-plugin</artifactId><version>3.5.2</version></plugin></plugins></build>
</project>
''',
    'src/main/java/ej/Suma.java': r'''
package ej; public class Suma { public static int suma(int a, int b) { return a + b; } }
''',
    'src/test/java/ej/SumaTest.java': r'''
package ej;
import static org.junit.jupiter.api.Assertions.assertEquals;
import org.junit.jupiter.api.Test;
class SumaTest { @Test void suma() { assertEquals(3, Suma.suma(1, 2)); } }
''',
  });
  lenguaje('gradle test', 'src/main/kotlin/Suma.kt', 'a + b', 'a - b', {
    'build.gradle.kts': r'''
plugins { kotlin("jvm") version "2.1.20" }
repositories { mavenCentral() }
dependencies { testImplementation(kotlin("test")) }
tasks.test { useJUnitPlatform() }
''',
    'settings.gradle.kts': r'''
rootProject.name = "ej"
''',
    'src/main/kotlin/Suma.kt': r'''
fun suma(a: Int, b: Int) = a + b
''',
    'src/test/kotlin/SumaTest.kt': r'''
import kotlin.test.Test
import kotlin.test.assertEquals
class SumaTest { @Test fun suma() = assertEquals(3, suma(1, 2)) }
''',
  });

  // Con Kotlin en el equipo, su prueba de JUnit se compilaba suelta y fallaba sin motivo.
  for (final construccion in ['build.gradle.kts', 'build.gradle', 'pom.xml']) {
    test('$construccion sin dependencias: lo dice y no prueba los archivos sueltos', () {
      final archivos = {
        construccion: '',
        'src/main/kotlin/Suma.kt': 'fun suma(a: Int, b: Int) = a + b\n',
        'src/test/kotlin/SumaTest.kt': 'class SumaTest\n',
      };
      escribe(archivos);
      // Fuera del proyecto: los programas que trae él no se usan nunca.
      final equipo = Directory.systemTemp.createTempSync('equipo');
      addTearDown(() => equipo.deleteSync(recursive: true));
      for (final x in ['java', 'kotlinc', 'gradle', 'mvn']) {
        File(p.join(equipo.path, 'bin', x)).createSync(recursive: true);
      }
      final h = HerramientasProyecto(dir.path,
          {'PATH': p.join(equipo.path, 'bin'), 'HOME': p.join(equipo.path, 'casa')})
        ..detectar(archivos.keys);
      expect(h.lista.map((x) => x.nombre), isEmpty);
      expect(h.faltan.single, startsWith('Faltan las dependencias'));
      expect(h.admitePruebas(archivos.keys), isFalse);
    }, skip: Platform.isWindows ? 'en Windows no se ejecutan' : false);
  }

  test('la primera prueba que crea el agente ya se ejecuta', () async {
    escribe({'suma.c': 'int suma(int a, int b) { return a - b; }\n'});
    final r = await repo.open(dir.path);
    expect(r.canTest, isFalse);
    expect(r.puedeProbar, isTrue);
    expect((await r.test()).passed, isFalse);
    const prueba = 'int suma(int, int);\nint main(void) { return suma(1, 2) == 3 ? 0 : 1; }\n';
    // Una prueba que solo está en la copia también cuenta.
    final suelta = await r.probarCon({'suma.c': r.files.contents('suma.c'), 'test_x.c': prueba});
    expect(suelta.passed, isFalse);
    expect(suelta.output, contains('test_x.c: código 1'));
    r.files.create('test_suma.c', prueba);
    expect(r.canTest, isTrue);
    expect((await r.test()).passed, isFalse);
    r.files.updateCopy('suma.c', 'int suma(int a, int b) { return a + b; }\n', r.original('suma.c'));
    final ok = await r.test();
    expect(ok.passed, isTrue, reason: ok.output);
    expect(File(p.join(dir.path, 'test_suma.c')).existsSync(), isFalse);
  }, skip: aislado ? false : 'define ANTICRISTO_BWRAP_TEST=1');

  test('no ejecuta el Python del proyecto ni monta enlaces', () {
    final testigo = p.join(dir.path, 'ejecutado');
    escribe({
      'test_x.py': 'def test_x():\n    assert True\n',
      '.venv/bin/python': '#!/bin/sh\ntouch $testigo\n',
      'package.json': '{"devDependencies":{"jest":"1"}}',
    });
    Process.runSync('chmod', ['+x', '${dir.path}/.venv/bin/python']);
    final fuera = Directory.systemTemp.createTempSync('fuera');
    addTearDown(() => fuera.deleteSync(recursive: true));
    File('${fuera.path}/jest/bin/jest.js').createSync(recursive: true);
    Link('${dir.path}/node_modules').createSync(fuera.path);
    final h = HerramientasProyecto(dir.path)..detectar(['test_x.py']);
    expect(File(testigo).existsSync(), isFalse);
    expect(h.lista.where((x) => x.nombre == 'jest'), isEmpty);
    expect(h.lista.expand((x) => x.montajes.keys).where((m) => m.contains('.venv')), isEmpty);
  });

  test('la caché de un proyecto olvidado se borra; las demás carpetas, no', () {
    final base = '${dir.path}/c/anticristo/code-build';
    final antes = DateTime.now().subtract(const Duration(days: 40));
    Directory con(String nombre, {DateTime? usada}) {
      final d = Directory('$base/$nombre')..createSync(recursive: true);
      if (usada != null) File('${d.path}/.usada')..createSync()..setLastModifiedSync(usada);
      return d;
    }
    final olvidada = con('a' * 24, usada: antes);
    final reciente = con('b' * 24, usada: DateTime.now());
    final sinMarca = con('c' * 24);
    final ajena = con('mis-cosas', usada: antes);
    expect(HerramientasProyecto(dir.path, {'XDG_CACHE_HOME': '${dir.path}/c'}).cache().existsSync(), isTrue);
    expect(olvidada.existsSync(), isFalse);
    expect([reciente, sinMarca, ajena].every((d) => d.existsSync()), isTrue);
  });

  test('lo auxiliar nunca incluye credenciales', () {
    final f = FiltroFuentes();
    expect(f.auxiliar('datos/foto.png'), isTrue);
    for (final s in ['.env', '.env.local', '.npmrc', 'a/.netrc', 'id_rsa', 'x/clave.pem']) {
      expect(f.auxiliar(s), isFalse, reason: s);
    }
  });
}

String _csproj(String referencias) => '<Project Sdk="Microsoft.NET.Sdk"><PropertyGroup>'
    '<TargetFramework>net8.0</TargetFramework></PropertyGroup><ItemGroup>$referencias</ItemGroup></Project>\n';
