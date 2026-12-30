import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// SDKs come from the desktop environment, never from project settings.
class SdkWorkspace {
  final String root;
  final String sdk;
  final bool flutter;
  final String cache;
  final bool standalone;
  SdkWorkspace(this.root, this.sdk, this.flutter, this.cache, this.standalone);

  static Future<SdkWorkspace?> detect(String root,
      {Map<String, String>? entorno}) async {
    final manifest = File('$root/pubspec.yaml');
    if (FileSystemEntity.typeSync(manifest.path, followLinks: false) !=
        FileSystemEntityType.file) {
      return null;
    }
    final texto = await manifest.readAsString();
    // Un paquete de Dart sin pruebas se abre como un proyecto cualquiera; en
    // Flutter el analizador ya sirve aunque no haya ninguna.
    if (!esFlutter(texto) && !Directory('$root/test').existsSync()) return null;
    return buscar(root, texto, entorno: entorno, standalone: !esFlutter(texto) &&
        File('$root/test/run.dart').existsSync() &&
        !File('$root/.dart_tool/package_config.json').existsSync());
  }

  static bool esFlutter(String pubspec) => RegExp(r'sdk:\s*flutter\b').hasMatch(pubspec);

  /// SDK para un `pubspec.yaml` que puede no estar todavía en el disco.
  static SdkWorkspace buscar(String root, String pubspec,
      {Map<String, String>? entorno, bool standalone = false}) {
    final flutter = esFlutter(pubspec);
    final env = entorno ?? Platform.environment;
    final home = env['HOME']!;
    final candidate = flutter ? env['FLUTTER_ROOT'] : env['DART_SDK'];
    final bin = flutter ? 'flutter' : 'dart';
    final paths = [
      if (candidate != null) '$candidate/bin/$bin',
      for (final path in (env['PATH'] ?? '').split(':'))
        if (path.startsWith('/')) '$path/$bin',
    ];
    final binary = paths.map(File.new).firstWhere((f) => f.existsSync(),
        orElse: () => throw StateError('Configura el SDK de $bin en PATH'));
    var sdk = p.dirname(p.dirname(binary.resolveSymbolicLinksSync()));
    // El lanzador de Flutter intenta actualizar engine.stamp. En una copia
    // de solo lectura invocamos directamente el Dart incluido en Flutter.
    if (!flutter && File('$sdk/bin/cache/dart-sdk/bin/dart').existsSync()) {
      sdk = Directory('$sdk/bin/cache/dart-sdk').resolveSymbolicLinksSync();
    }
    final cache = p.normalize(env['PUB_CACHE'] ?? '$home/.pub-cache');
    if (sdk == '/' || sdk == home || p.isWithin(root, sdk) ||
        !p.isAbsolute(cache) || cache == '/' || cache == home) {
      throw StateError('Ruta de SDK o caché no válida');
    }
    return SdkWorkspace(root, sdk, flutter, cache, standalone);
  }

  String get label => flutter ? 'flutter test --no-pub' :
      standalone ? 'dart test/run.dart' : 'dart test';
  String get dart => flutter ? '$sdk/bin/cache/dart-sdk/bin/dart' : '$sdk/bin/dart';

  List<String> get command => flutter
      ? [dart, '$sdk/bin/cache/flutter_tools.snapshot', '--no-version-check',
          'test', '--no-pub', '--reporter', 'expanded', '--concurrency=1']
      : [dart, if (standalone) 'test/run.dart' else ...['test', '-r', 'expanded']];

  Map<String, String> get environment => {
    'PATH': '$sdk/bin:/usr/bin:/bin', 'PUB_CACHE': cache,
    'CI': 'true', 'DART_SUPPRESS_ANALYTICS': 'true',
    'FLUTTER_SUPPRESS_ANALYTICS': 'true', 'BOT': 'true',
    if (flutter) 'FLUTTER_ROOT': sdk,
  };

  List<String> mounts(String dir) => [
    '--ro-bind', sdk, sdk,
    if (!standalone)
      for (final part in ['hosted', 'hosted-hashes', 'git'])
        if (Directory('$cache/$part').existsSync())
          ...['--ro-bind', '$cache/$part', '$cache/$part'],
    if (flutter) ...['--bind', '$dir/.lock', '$sdk/bin/cache/lockfile'],
  ];

  bool passed(String output) => standalone ? output.contains('TESTS_OK') :
      output.contains('All tests passed') && RegExp(r'\+[1-9]').hasMatch(output);

  /// Resuelve las dependencias con lo que ya hay en la caché, sin red.
  List<String> get resolver => [dart, 'pub', 'get', '--offline'];

  /// App web de verdad: lo que de verdad demuestra que el proyecto compila.
  List<String> compilarWeb({bool debug = false}) => [
    dart, '$sdk/bin/cache/flutter_tools.snapshot', '--no-version-check', 'build', 'web',
    debug ? '--debug' : '--release', '--no-pub', '--no-web-resources-cdn'];

  /// Añade a [tmp] lo que hace falta y no está en el índice. Nunca pisa ni
  /// resucita un archivo de [indexados]: el que falta en la copia es porque se ha
  /// borrado, y el que está puede ser distinto del disco.
  Future<void> prepare(Directory tmp,
      {bool completa = false, Set<String> indexados = const {}, bool cambiaPubspec = false}) async {
    var bytes = 0;
    var count = 0;
    Future<void> copy(String name) async {
      if (indexados.contains(name)) return;
      final file = File('$root/$name');
      if (!file.existsSync()) return;
      if (file.resolveSymbolicLinksSync() != file.path ||
          ++count > 5000 || (bytes += file.lengthSync()) > 128000000) {
        throw StateError('Recurso externo o demasiado grande: $name');
      }
      final dest = File('${tmp.path}/$name');
      await dest.parent.create(recursive: true);
      await file.copy(dest.path);
    }

    for (final name in ['pubspec.yaml', 'pubspec.lock', 'dart_test.yaml', 'catalog/models.json',
      'tool/gramaticas_code.dart', 'tool/e2e_web/gramaticas.json',
      if (!cambiaPubspec) ...['.dart_tool/package_config.json', '.dart_tool/package_graph.json'],
      '.dart_tool/version', '.flutter-plugins-dependencies']) {
      await copy(name);
    }
    final config = File('${tmp.path}/.dart_tool/package_config.json');
    if (config.existsSync()) {
      final data = jsonDecode(await config.readAsString()) as Map;
      for (final item in data['packages'] as List) {
        final uri = Uri.parse(item['rootUri'] as String);
        if (uri.scheme == 'file' && p.isWithin(root, uri.toFilePath())) {
          item['rootUri'] = Uri.directory('/work/${p.relative(uri.toFilePath(), from: root)}').toString();
        }
      }
      await config.writeAsString(jsonEncode(data));
    }
    for (final folder in ['lib', 'test', 'assets', 'packages', 'third_party',
      if (completa) ...['web', 'bin']]) {
      final dir = Directory('$root/$folder');
      if (!dir.existsSync() || dir.resolveSymbolicLinksSync() != dir.path) continue;
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        final name = p.relative(entity.path, from: root);
        if (p.split(name).any((s) => s.startsWith('.') || s == 'build')) continue;
        if (folder == 'lib' || folder == 'test' || folder == 'web' || folder == 'bin') {
          // Todo: datos de las pruebas, iconos y scripts de la página.
        } else if (folder != 'assets' && !name.endsWith('.dart') &&
            !name.endsWith('pubspec.yaml')) {
          continue;
        }
        await copy(name);
      }
    }
    if (flutter) await File('${tmp.path}/.lock').create();
  }
}
