import 'dart:typed_data';

import 'cambios.dart';
import 'code_agent.dart';
import 'lenguajes.dart';
import 'repository_stub.dart'
    if (dart.library.io) 'repository_io.dart' as platform;

abstract class LocalRepo {
  static bool get supported => platform.supported;
  static Future<LocalRepo> open(String root) => platform.open(root);
  CodeWorkspace get files;

  /// Qué no está disponible en este proyecto y por qué (vacío si nada falta).
  List<String> get avisos;
  /// Nombre visible del proyecto (la carpeta o el ZIP del que viene).
  String get nombre;
  String get suite;

  /// Hay pruebas y un entorno real capaz de ejecutarlas.
  bool get canTest;

  /// Hay entorno para el lenguaje del proyecto aunque todavía no haya pruebas.
  bool get puedeProbar;
  Future<String> recall();
  Future<void> remember(String summary);
  Future<void> forget();

  /// Memoria del proyecto tal como se guarda; `null` si no hay.
  Future<String?> leerMemoria();
  Future<void> escribirMemoria(String texto);
  GitSession? get git;

  /// ¿Puede tocarlo el agente? Nunca las pruebas ni la configuración que ya
  /// existían; sí lo que se haya creado en esta copia.
  bool editable(String name);

  /// ¿Puede editarlo la persona a mano? Todo menos el código generado.
  bool editableAMano(String name);

  /// Contenido en el proyecto original ('' si el archivo es nuevo).
  String original(String name);

  /// Bytes de una imagen u otro archivo del proyecto que no es texto.
  Uint8List? recurso(String name);
  Iterable<String> get nombresRecursos;

  /// Hay analizador o compilador para algún archivo del proyecto.
  bool get puedeComprobar;

  /// Pasa el analizador por los archivos cambiados. Solo cuentan los errores
  /// que no estaban en el original; `null` si no hay con qué comprobar.
  Future<TestResult?> comprobar();

  /// Compila la aplicación completa; `null` si aquí no se sabe o no se puede.
  Future<TestResult?> compilar() async => null;

  /// Prueba la copia actual.
  Future<TestResult> test();

  /// Prueba otro conjunto de contenidos con el mismo aislamiento, sin tocar la
  /// copia. Sirve para saber si unas pruebas nuevas detectan el cambio.
  Future<TestResult> probarCon(Map<String, String> contenidos);

  /// Ejecuta [guion] en Python dentro de una copia aislada con [contenidos] y
  /// devuelve lo que escribe; `null` si aquí no se puede.
  Future<String?> guionPython(String guion, Map<String, String> contenidos);

  /// Lo que solo mira la revisión de seguridad y Code no abre: los .lock y los
  /// flujos de `.github`.
  Future<Map<String, String>> paraRevisar();

  /// Escribe los cambios en el proyecto. Sin suite verificable exige que quien
  /// llama lo pida expresamente con [sinPruebas].
  Future<void> save({bool sinPruebas = false});
  void cancel();

  /// Trae a la copia lo que ha cambiado en el disco desde que se abrió. Lo que han
  /// cambiado los dos se une; si es en las mismas líneas lanza [StateError] y no
  /// toca nada. Devuelve esas rutas.
  Future<List<String>> sincronizar();
}

abstract class GitSession {
  String get head;
  Future<String> status();
  Future<String> inspect(String command);
  Future<String> diff(List<String> paths);
  Future<String> commit(Foto expected, {required String mensaje});
  Future<String> rama();

  /// Crea una rama en el commit actual y pasa a ella.
  Future<void> crearRama(String nombre);
}

/// Reglas de protección comunes a todos los proyectos.
class Proteccion {
  static final _prueba = RegExp(
      r'(^|/)(test|tests|__tests__|spec|integration_test|[^/]+\.(\w*)Tests?)/|(^|/)test_[^/]*$|'
      r'[._](test|spec)\.[a-z]+$|Tests?\.(php|java|kt|cs|swift)$');
  static final _generado = RegExp(r'\.(g|freezed)\.dart$|\.min\.js$');
  static final _configuracion = RegExp(
      r'(^|/)(package(-lock)?\.json|pubspec\.yaml|dart_test\.yaml|'
      r'analysis_options\.yaml|tsconfig\.json|pyproject\.toml|'
      r'(jest|vitest|babel|eslint|vite)[^/]*|go\.(mod|sum)|Cargo\.(toml|lock)|'
      r'composer\.(json|lock)|Gemfile|Makefile|CMakeLists\.txt|conftest\.py|'
      r'setup\.(py|cfg)|tox\.ini|build\.gradle(\.kts)?|pom\.xml|'
      r'[^/]+\.(csproj|sln|slnx|props|targets)|global\.json|nuget\.config)$', caseSensitive: false);

  static bool esPrueba(String ruta) => _prueba.hasMatch(ruta) || Lenguaje.esPrueba(ruta);

  /// Archivo que el ejecutor de pruebas recoge (no un ayudante).
  static final _suite = RegExp(
      r'[._](test|spec)\.[a-z]+$|(^|/)test_[^/]*\.(py|rb|c|cc|cpp|cxx)$|'
      r'(^|/)test/run\.dart$|Tests?\.(php|java|kt|cs|swift)$|^tests/[^/]+\.rs$');
  static bool esSuite(String ruta) => _suite.hasMatch(ruta) || Lenguaje.esPrueba(ruta);

  static bool esGenerado(String ruta) => _generado.hasMatch(ruta);

  /// Lo que decide si las pruebas pasan: el agente no lo toca.
  static bool vedadoAlAgente(String ruta) =>
      esPrueba(ruta) || esGenerado(ruta) || _configuracion.hasMatch(ruta);

  /// Comprobaciones que hace un archivo de pruebas, para no debilitarlo.
  static int comprobaciones(String texto) =>
      RegExp(r'\bassert\w*\b\s*[.(]|\bexpect(Later)?\s*\(|\bself\.assert|\bthrow\b')
          .allMatches(texto)
          .length;
}
