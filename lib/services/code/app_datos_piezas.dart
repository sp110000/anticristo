// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/app_datos_piezas.dart
//
// El texto de cada archivo de una app de datos. Lo que va entre @@ se sustituye.
import 'app_datos.dart';

class PiezasApp {
  final AppDatos d;
  PiezasApp(this.d);

  static String _s(String s) => "'${s.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";
  static String _pon(String t, Map<String, String> v) =>
      t.replaceAllMapped(RegExp(r'@@(\w+)@@'), (m) => v[m[1]] ?? (throw StateError('falta ${m[1]}')));

  Map<String, String> archivos() => {
        'pubspec.yaml': pubspec(AppDatos.identificador(d.titulo).toLowerCase()),
        'web/index.html': _pon(indice, {'titulo': d.titulo}),
        'README.md': _readme(),
        'lib/main.dart': _main(),
        'lib/modelos.dart': _modelos(),
        'lib/repositorio.dart': _repositorio(),
        'lib/almacen.dart': _almacen,
        'lib/almacen_io.dart': _pon(_almacenIo, {'carpeta': AppDatos.identificador(d.titulo).toLowerCase()}),
        'lib/almacen_web.dart': _pon(_almacenWeb, {'carpeta': AppDatos.identificador(d.titulo).toLowerCase()}),
        'lib/comunes.dart': _comunes,
        'lib/ejemplos.dart': _ejemplos(),
        for (final e in d.entidades) 'lib/pantallas/${_archivo(e)}.dart': _pantalla(e),
        if (d.pdf) 'lib/documento_pdf.dart': documentoPdf,
        if (d.pdf) 'lib/informe.dart': _informe(),
        'test/repositorio_test.dart': _pruebaRepositorio(),
        'test/app_test.dart': _pruebaApp(),
        if (d.pdf) 'test/informe_test.dart': _pruebaInforme(),
      };

  static String _archivo(Entidad e) => e.id.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

  static String pubspec(String nombre) => '''
name: ${RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(nombre) && !const {'test', 'flutter', 'dart', 'app'}.contains(nombre) ? nombre : 'mi_app'}
description: App creada con Intelligence Code.
publish_to: none
version: 1.0.0+1

environment:
  sdk: ^3.3.0

dependencies:
  flutter:
    sdk: flutter

dev_dependencies:
  flutter_test:
    sdk: flutter

flutter:
  uses-material-design: true
''';

  static const indice = r'''
<!DOCTYPE html>
<html lang="es">
<head>
  <base href="$FLUTTER_BASE_HREF">
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>@@titulo@@</title>
</head>
<body>
  <script src="flutter_bootstrap.js" async></script>
</body>
</html>
''';

  String _readme() => '# ${d.titulo}\n\n${d.resumen}\n\n```bash\nflutter pub get\nflutter test\nflutter run -d chrome\n```\n\n'
      'Para Android, Windows o Linux: `flutter create .` añade esas carpetas sin tocar el código.\n\n'
      'Los datos se guardan solo en el equipo, sin cifrar.\n';

  // ── modelos ──────────────────────────────────────────────────────────────
  String _modelos() => '''
String fechaTexto(DateTime? f) => f == null
    ? ''
    : '\${f.day.toString().padLeft(2, '0')}/\${f.month.toString().padLeft(2, '0')}/\${f.year}';

/// Lee dd/mm/aaaa. Devuelve null si no es una fecha que exista.
DateTime? leerFecha(String s) {
  final m = RegExp(r'^(\\d{1,2})[/-](\\d{1,2})[/-](\\d{4})\$').firstMatch(s.trim());
  if (m == null) return null;
  final dia = int.parse(m[1]!), mes = int.parse(m[2]!), anio = int.parse(m[3]!);
  final f = DateTime(anio, mes, dia);
  return f.day == dia && f.month == mes ? f : null;
}

double? leerDecimal(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

${d.entidades.map(_modelo).join('\n')}''';

  static String _valor(Campo c, {String x = ''}) => switch (c.tipo) {
        TipoCampo.fecha => 'fechaTexto($x${c.id})',
        TipoCampo.entero || TipoCampo.decimal => "$x${c.id}?.toString() ?? ''",
        TipoCampo.sino => "$x${c.id} ? 'Sí' : 'No'",
        _ => '$x${c.id}'
      };

  static String _modelo(Entidad e) {
    final padre = e.padre == null ? null : '${AppDatos.identificador(e.padre!)}Id';
    String deJson(Campo c) => switch (c.tipo) {
          TipoCampo.entero => "(j['${c.id}'] as num?)?.toInt()",
          TipoCampo.decimal => "(j['${c.id}'] as num?)?.toDouble()",
          TipoCampo.fecha => "DateTime.tryParse(j['${c.id}'] as String? ?? '')",
          TipoCampo.sino => "j['${c.id}'] as bool? ?? false",
          _ => "j['${c.id}'] as String? ?? ''"
        };
    final t = e.titulo;
    return '''
class ${e.clase} {
  const ${e.clase}({
    required this.id,
${padre == null ? '' : '    required this.$padre,\n'}${e.campos.map((c) => '    this.${c.id}${c.dart == 'String' ? " = ''" : c.dart == 'bool' ? ' = false' : ''},\n').join()}  });

  factory ${e.clase}.deJson(Map<String, dynamic> j) => ${e.clase}(
    id: j['id'] as String,
${padre == null ? '' : "    $padre: j['$padre'] as String,\n"}${e.campos.map((c) => '    ${c.id}: ${deJson(c)},\n').join()}  );

  final String id;
${padre == null ? '' : '  final String $padre;\n'}${e.campos.map((c) => '  final ${c.dart} ${c.id};\n').join()}
  Map<String, dynamic> aJson() => {
    'id': id,
${padre == null ? '' : "    '$padre': $padre,\n"}${e.campos.map((c) => "    '${c.id}': ${c.id}${c.tipo == TipoCampo.fecha ? '?.toIso8601String()' : ''},\n").join()}  };

  /// Cómo se la nombra en una lista.
  String get titulo {
    final t = ${_valor(t)};
    return t.isEmpty ? ${_s('${e.nombre} sin nombre')} : t;
  }

  bool coincide(String busca) =>
      [${e.campos.map(_valor).join(', ')}].join(' ').toLowerCase().contains(busca.trim().toLowerCase());
}
''';
  }

  // ── repositorio ──────────────────────────────────────────────────────────
  String _repositorio() {
    String id(Entidad e) => '${AppDatos.identificador(e.padre!)}Id';
    return '''
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'almacen.dart';
import 'modelos.dart';

/// Todos los datos de la app. Cada cambio se guarda en el equipo al momento.
class Repositorio extends ChangeNotifier {
  Repositorio(this._almacen);
  final Almacen _almacen;
  int _numero = 0;

  /// Por qué no se han podido leer los datos. Mientras tanto no se guarda nada:
  /// se perdería lo que haya en el archivo.
  String? error;

  ${d.entidades.map((e) => 'final List<${e.clase}> _${e.lista} = [];').join('\n  ')}

  ${d.entidades.map((e) => 'List<${e.clase}> get ${e.lista} => List.unmodifiable(_${e.lista});').join('\n  ')}
${d.entidades.where((e) => e.padre != null).map((e) => '\n  List<${e.clase}> ${e.lista}De(String id) =>\n      _${e.lista}.where((x) => x.${id(e)} == id).toList();').join('\n')}

  String nuevoId() => '\${DateTime.now().microsecondsSinceEpoch}-\${_numero++}';

  Future<void> cargar() async {
    try {
      final texto = await _almacen.leer();
      if (texto != null && texto.isNotEmpty) {
        final j = jsonDecode(texto) as Map<String, dynamic>;
${d.entidades.map((e) => "        final ${e.lista} = [\n          for (final x in j['${e.lista}'] as List? ?? const [])\n            ${e.clase}.deJson(x as Map<String, dynamic>),\n        ];\n").join()}${d.entidades.map((e) => '        _${e.lista}\n          ..clear()\n          ..addAll(${e.lista});\n').join()}      }
      error = null;
    } catch (e) {
      error = 'No se pueden leer los datos guardados: \$e';
    }
    notifyListeners();
  }

  Future<void> _guardar() async {
    if (error != null) throw StateError(error!);
    notifyListeners();
    await _almacen.guardar(jsonEncode({
${d.entidades.map((e) => "      '${e.lista}': [for (final x in _${e.lista}) x.aJson()],\n").join()}    }));
  }
${d.entidades.map((e) => '''

  /// Añade [x], o la cambia si ya estaba.
  Future<void> guardar${e.clase}(${e.clase} x) {
    final i = _${e.lista}.indexWhere((y) => y.id == x.id);
    i < 0 ? _${e.lista}.add(x) : _${e.lista}[i] = x;
    return _guardar();
  }

  Future<void> borrar${e.clase}(String id) {
    _quitar${e.clase}(id);
    return _guardar();
  }

  void _quitar${e.clase}(String id) {
${d.hijas(e).map((h) => '    for (final x in ${h.lista}De(id)) {\n      _quitar${h.clase}(x.id);\n    }\n').join()}    _${e.lista}.removeWhere((x) => x.id == id);
  }''').join('\n')}
}
''';
  }

  static const _almacen = '''
import 'almacen_io.dart' if (dart.library.js_interop) 'almacen_web.dart' as plataforma;

/// Dónde se guardan los datos.
abstract class Almacen {
  Future<String?> leer();
  Future<void> guardar(String texto);

  /// Un archivo en el equipo, o el navegador en la web.
  static Almacen local() => plataforma.AlmacenLocal();
}

/// Para las pruebas.
class AlmacenMemoria implements Almacen {
  AlmacenMemoria([this.texto]);
  String? texto;
  @override
  Future<String?> leer() async => texto;
  @override
  Future<void> guardar(String t) async => texto = t;
}

/// Deja un archivo donde la persona lo encuentre y dice dónde.
Future<String> entregarArchivo(String nombre, List<int> bytes) =>
    plataforma.entregarArchivo(nombre, bytes);
''';

  static const _almacenIo = r'''
import 'dart:io';

import 'almacen.dart';

/// Carpeta privada de la app en cada sistema.
Directory _carpeta() {
  final e = Platform.environment;
  if (Platform.isAndroid || Platform.isIOS) {
    // La carpeta temporal está dentro de la de la app; su madre es fija.
    return Directory('${Directory.systemTemp.parent.path}/${Platform.isIOS ? 'Documents' : 'files'}');
  }
  final base = Platform.isWindows
      ? e['APPDATA']
      : Platform.isMacOS
          ? '${e['HOME']}/Library/Application Support'
          : e['XDG_DATA_HOME'] ?? '${e['HOME']}/.local/share';
  return Directory('$base/@@carpeta@@');
}

class AlmacenLocal implements Almacen {
  final File _archivo = File('${_carpeta().path}/datos.json');

  @override
  Future<String?> leer() async => await _archivo.exists() ? _archivo.readAsString() : null;

  /// Escribe aparte y cambia el nombre: un corte a medias no estropea lo que había.
  @override
  Future<void> guardar(String texto) => _turno = _turno.catchError((_) {}).then((_) async {
        await _archivo.parent.create(recursive: true);
        final nuevo = File('${_archivo.path}.nuevo');
        await nuevo.writeAsString(texto, flush: true);
        await nuevo.rename(_archivo.path);
      });
  Future<void> _turno = Future.value();
}

Future<String> entregarArchivo(String nombre, List<int> bytes) async {
  final casa = Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  final descargas = Directory('$casa/Downloads');
  final dir = casa != null && await descargas.exists() ? descargas : _carpeta();
  await dir.create(recursive: true);
  final f = File('${dir.path}/$nombre');
  await f.writeAsBytes(bytes, flush: true);
  return 'Guardado en ${f.path}';
}
''';

  static const _almacenWeb = r'''
import 'dart:convert';
import 'dart:js_interop';

import 'almacen.dart';

@JS('localStorage.getItem')
external JSString? _leer(JSString clave);
@JS('localStorage.setItem')
external void _escribir(JSString clave, JSString valor);
@JS('document.createElement')
external _Enlace _crear(JSString etiqueta);

extension type _Enlace(JSObject _) implements JSObject {
  external set href(JSString v);
  external set download(JSString v);
  external void click();
}

class AlmacenLocal implements Almacen {
  static final _clave = '@@carpeta@@'.toJS;
  @override
  Future<String?> leer() async => _leer(_clave)?.toDart;
  @override
  Future<void> guardar(String texto) async => _escribir(_clave, texto.toJS);
}

Future<String> entregarArchivo(String nombre, List<int> bytes) async {
  _crear('a'.toJS)
    ..href = 'data:application/octet-stream;base64,${base64Encode(bytes)}'.toJS
    ..download = nombre.toJS
    ..click();
  return 'Descargado: $nombre';
}
''';

  static const _comunes = r'''
import 'package:flutter/material.dart';

import 'modelos.dart';

/// Pregunta antes de borrar.
Future<bool> confirmarBorrado(BuildContext context, String que) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('¿Borrar «$que»?'),
        content: const Text('No se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(
            key: const Key('confirmar'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    ) ??
    false;

/// Un dato con su nombre encima. No ocupa sitio si está vacío.
class Dato extends StatelessWidget {
  const Dato(this.nombre, this.valor, {super.key});
  final String nombre, valor;

  @override
  Widget build(BuildContext context) {
    if (valor.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(nombre, style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          SelectableText(valor, style: t.textTheme.bodyLarge),
        ],
      ),
    );
  }
}

/// Se escribe dd/mm/aaaa o se elige en el calendario.
class CampoFecha extends StatelessWidget {
  const CampoFecha({super.key, required this.control, required this.nombre, this.obligatorio = false});
  final TextEditingController control;
  final String nombre;
  final bool obligatorio;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: control,
    keyboardType: TextInputType.datetime,
    decoration: InputDecoration(
      labelText: obligatorio ? '$nombre *' : nombre,
      hintText: 'dd/mm/aaaa',
      suffixIcon: IconButton(
        tooltip: 'Elegir fecha',
        icon: const Icon(Icons.calendar_today),
        onPressed: () async {
          final f = await showDatePicker(
            context: context,
            initialDate: leerFecha(control.text) ?? DateTime.now(),
            firstDate: DateTime(1900),
            lastDate: DateTime(2100),
          );
          if (f != null) control.text = fechaTexto(f);
        },
      ),
    ),
    validator: (v) {
      final t = v?.trim() ?? '';
      if (t.isEmpty) return obligatorio ? 'Falta este dato' : null;
      return leerFecha(t) == null ? 'Escribe la fecha así: 31/12/2025' : null;
    },
  );
}

/// Lo que se ve cuando todavía no hay nada.
class Vacio extends StatelessWidget {
  const Vacio(this.texto, {super.key});
  final String texto;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(texto, textAlign: TextAlign.center),
    ),
  );
}
''';

  // ── pantallas ────────────────────────────────────────────────────────────
  static const _iconos = ['Icons.folder_shared', 'Icons.list_alt', 'Icons.inventory_2', 'Icons.event_note', 'Icons.label'];

  String _main() => _pon(r'''
import 'package:flutter/material.dart';

import 'almacen.dart';
import 'repositorio.dart';
@@imports@@

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MiApp(repo: Repositorio(Almacen.local())..cargar()));
}

class MiApp extends StatelessWidget {
  const MiApp({super.key, required this.repo});
  final Repositorio repo;

  ThemeData _tema(Brightness b) => ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal, brightness: b),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: @@titulo@@,
    debugShowCheckedModeBanner: false,
    theme: _tema(Brightness.light),
    darkTheme: _tema(Brightness.dark),
    home: Inicio(repo: repo),
  );
}

class Inicio extends StatefulWidget {
  const Inicio({super.key, required this.repo});
  final Repositorio repo;

  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> {
  int _pagina = 0;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.repo,
    builder: (context, _) {
      final error = widget.repo.error;
      if (error != null) {
        return Scaffold(
          appBar: AppBar(title: const Text(@@titulo@@)),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(error),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: widget.repo.cargar, child: const Text('Reintentar')),
                ],
              ),
            ),
          ),
        );
      }
      return @@cuerpo@@;
    },
  );
}
''', {
        'imports': d.raices.map((e) => "import 'pantallas/${_archivo(e)}.dart';").join('\n'),
        'titulo': _s(d.titulo),
        'cuerpo': d.raices.length == 1
            ? '_pagina == 0 ? Lista${d.raices.single.clase}(repo: widget.repo) : const SizedBox()'
            : 'Scaffold(\n        body: IndexedStack(\n          index: _pagina,\n          children: [\n${d.raices.map((e) => '            Lista${e.clase}(repo: widget.repo),\n').join()}'
                '          ],\n        ),\n        bottomNavigationBar: NavigationBar(\n          selectedIndex: _pagina,\n'
                '          onDestinationSelected: (i) => setState(() => _pagina = i),\n          destinations: const [\n'
                '${d.raices.indexed.map((e) => '            NavigationDestination(icon: Icon(${_iconos[e.$1 % 5]}), label: ${_s(e.$2.plural)}),\n').join()}          ],\n        ),\n      )',
      }).replaceFirst(d.raices.length == 1 ? '_pagina == 0 ? ' : '\u0000', '').replaceFirst(d.raices.length == 1 ? ' : const SizedBox()' : '\u0000', '')
      .replaceFirst(d.raices.length == 1 ? '  int _pagina = 0;\n\n' : '\u0000', '');

  String _pantalla(Entidad e) {
    final padre = e.padre == null ? null : '${AppDatos.identificador(e.padre!)}Id';
    final hijas = d.hijas(e).toList();
    final pdf = d.pdf && e.padre == null;
    final otros = e.campos.where((c) => c != e.titulo && c.tipo != TipoCampo.largo).take(2).toList();
    final deTexto = e.campos.where((c) => c.tipo != TipoCampo.sino && c.tipo != TipoCampo.opciones).toList();
    String editor(Campo c) {
      final n = _s(c.nombre), rotulo = _s(c.obligatorio ? '${_may(c.nombre)} *' : _may(c.nombre));
      return switch (c.tipo) {
        TipoCampo.sino => 'SwitchListTile(\n                    contentPadding: EdgeInsets.zero,\n                    title: Text(${_s(_may(c.nombre))}),\n                    value: _${c.id},\n                    onChanged: (v) => setState(() => _${c.id} = v),\n                  )',
        TipoCampo.opciones => 'DropdownButtonFormField<String>(\n                    initialValue: _${c.id}.isEmpty ? null : _${c.id},\n                    isExpanded: true,\n                    decoration: const InputDecoration(labelText: $rotulo),\n                    items: [\n                      for (final o in _opciones${_may(c.id)}) DropdownMenuItem(value: o, child: Text(o)),\n                    ],\n                    onChanged: (v) => _${c.id} = v ?? \'\',\n${c.obligatorio ? "                    validator: (v) => v == null ? 'Elige una opción' : null,\n" : ''}                  )',
        TipoCampo.fecha => 'CampoFecha(\n                    key: const Key(\'campo_${c.id}\'),\n                    control: _${c.id},\n                    nombre: ${_s(_may(c.nombre))},\n                    obligatorio: ${c.obligatorio},\n                  )',
        _ => 'TextFormField(\n                    key: const Key(\'campo_${c.id}\'),\n                    controller: _${c.id},\n'
            '${c.tipo == TipoCampo.largo ? '                    minLines: 2,\n                    maxLines: 6,\n' : ''}'
            '${c.tipo == TipoCampo.entero || c.tipo == TipoCampo.decimal ? '                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),\n' : ''}'
            '                    decoration: const InputDecoration(labelText: $rotulo),\n'
            '${_validador(c, n)}                  )'
      };
    }

    return '''
import 'package:flutter/material.dart';

${pdf ? "import '../almacen.dart';\n" : ''}import '../comunes.dart';
${e.padre == null ? "import '../ejemplos.dart';\n" : ''}${pdf ? "import '../informe.dart';\n" : ''}import '../modelos.dart';
import '../repositorio.dart';
${hijas.map((h) => "import '${_archivo(h)}.dart';\n").join()}
${e.campos.where((c) => c.tipo == TipoCampo.opciones).map((c) => 'const _opciones${_may(c.id)} = [${c.opciones.map(_s).join(', ')}];\n').join()}${e.padre == null ? _lista(e, otros) : ''}
/// Crea o cambia ${e.nombre.toLowerCase()}.
class Formulario${e.clase} extends StatefulWidget {
  const Formulario${e.clase}({super.key, required this.repo, this.inicial${padre == null ? '' : ', required this.$padre'}});
  final Repositorio repo;
  final ${e.clase}? inicial;
${padre == null ? '' : '  final String $padre;\n'}
  @override
  State<Formulario${e.clase}> createState() => _Formulario${e.clase}State();
}

class _Formulario${e.clase}State extends State<Formulario${e.clase}> {
  final _formulario = GlobalKey<FormState>();
${e.campos.map((c) => switch (c.tipo) {
              TipoCampo.sino => '  late bool _${c.id} = widget.inicial?.${c.id} ?? false;\n',
              TipoCampo.opciones => '  late String _${c.id} = _opciones${_may(c.id)}.contains(widget.inicial?.${c.id})\n      ? widget.inicial!.${c.id}\n      : ${c.obligatorio ? '_opciones${_may(c.id)}.first' : "''"};\n',
              TipoCampo.fecha => '  late final _${c.id} = TextEditingController(text: fechaTexto(widget.inicial?.${c.id}));\n',
              TipoCampo.entero || TipoCampo.decimal => "  late final _${c.id} = TextEditingController(text: widget.inicial?.${c.id}?.toString() ?? '');\n",
              _ => "  late final _${c.id} = TextEditingController(text: widget.inicial?.${c.id} ?? '');\n"
            }).join()}
  @override
  void dispose() {
${deTexto.map((c) => '    _${c.id}.dispose();\n').join()}    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_formulario.currentState!.validate()) return;
    final navegador = Navigator.of(context), aviso = ScaffoldMessenger.of(context);
    try {
      await widget.repo.guardar${e.clase}(${e.clase}(
        id: widget.inicial?.id ?? widget.repo.nuevoId(),
${padre == null ? '' : '        $padre: widget.$padre,\n'}${e.campos.map((c) => '        ${c.id}: ${switch (c.tipo) {
                  TipoCampo.sino || TipoCampo.opciones => '_${c.id}',
                  TipoCampo.fecha => 'leerFecha(_${c.id}.text)',
                  TipoCampo.entero => 'int.tryParse(_${c.id}.text.trim())',
                  TipoCampo.decimal => 'leerDecimal(_${c.id}.text)',
                  _ => '_${c.id}.text.trim()'
                }},\n').join()}      ));
      navegador.pop();
    } catch (e) {
      aviso.showSnackBar(SnackBar(content: Text('No se ha podido guardar: \$e')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.inicial == null ? ${_s('Añadir ${e.nombre.toLowerCase()}')} : ${_s('Editar ${e.nombre.toLowerCase()}')})),
    body: Form(
      key: _formulario,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
${e.campos.map((c) => '                Padding(\n                  padding: const EdgeInsets.only(bottom: 16),\n                  child: ${editor(c)},\n                ),\n').join()}                FilledButton(
                  key: const Key('guardar'),
                  onPressed: _guardar,
                  child: const Text('Guardar'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Todo lo que se sabe de ${e.nombre.toLowerCase()}.
class Detalle${e.clase} extends StatelessWidget {
  const Detalle${e.clase}({super.key, required this.repo, required this.id});
  final Repositorio repo;
  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: repo,
    builder: (context, _) {
      final x = repo.${e.lista}.where((x) => x.id == id).firstOrNull;
      if (x == null) return const Scaffold(body: Vacio('Ya no está.'));
      return Scaffold(
        appBar: AppBar(
          title: Text(x.titulo),
          actions: [
${pdf ? '''            IconButton(
              key: const Key('pdf'),
              tooltip: 'Informe en PDF',
              icon: const Icon(Icons.picture_as_pdf),
              onPressed: () async {
                final aviso = ScaffoldMessenger.of(context);
                try {
                  final donde = await entregarArchivo('${e.id}-\${x.id}.pdf', informe${e.clase}(x, repo));
                  aviso.showSnackBar(SnackBar(content: Text(donde)));
                } catch (e) {
                  aviso.showSnackBar(SnackBar(content: Text('No se ha podido crear el PDF: \$e')));
                }
              },
            ),
''' : ''}            IconButton(
              key: const Key('editar'),
              tooltip: 'Editar',
              icon: const Icon(Icons.edit),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => Formulario${e.clase}(repo: repo, inicial: x${padre == null ? '' : ', $padre: x.$padre'}),
                ),
              ),
            ),
            IconButton(
              key: const Key('borrar'),
              tooltip: 'Borrar',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final navegador = Navigator.of(context);
                if (!await confirmarBorrado(context, x.titulo)) return;
                navegador.pop();
                await repo.borrar${e.clase}(x.id);
              },
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
${e.campos.map((c) => '            Dato(${_s(_may(c.nombre))}, ${_valor(c, x: 'x.')}),\n').join()}${hijas.map((h) => '''
            const Divider(),
            Row(
              children: [
                Expanded(child: Text(${_s(h.plural)}, style: Theme.of(context).textTheme.titleMedium)),
                TextButton.icon(
                  key: const Key('nuevo_${h.id}'),
                  icon: const Icon(Icons.add),
                  label: const Text('Añadir'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => Formulario${h.clase}(repo: repo, ${AppDatos.identificador(e.clase)}Id: x.id)),
                  ),
                ),
              ],
            ),
            for (final h in repo.${h.lista}De(x.id))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(h.titulo),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => Detalle${h.clase}(repo: repo, id: h.id)),
                ),
              ),
''').join()}          ],
        ),
      );
    },
  );
}
''';
  }

  static String _may(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  static String _validador(Campo c, String n) {
    final vacio = c.obligatorio ? "'Falta este dato'" : 'null';
    return switch (c.tipo) {
      TipoCampo.entero => "                    validator: (v) => (v ?? '').trim().isEmpty\n                        ? $vacio\n                        : int.tryParse(v!.trim()) == null ? 'Escribe un número entero' : null,\n",
      TipoCampo.decimal => "                    validator: (v) => (v ?? '').trim().isEmpty\n                        ? $vacio\n                        : leerDecimal(v!) == null ? 'Escribe un número' : null,\n",
      _ when c.obligatorio => "                    validator: (v) => (v ?? '').trim().isEmpty ? 'Falta este dato' : null,\n",
      _ => ''
    };
  }

  String _lista(Entidad e, List<Campo> otros) => '''

/// Busca, abre y crea.
class Lista${e.clase} extends StatefulWidget {
  const Lista${e.clase}({super.key, required this.repo});
  final Repositorio repo;

  @override
  State<Lista${e.clase}> createState() => _Lista${e.clase}State();
}

class _Lista${e.clase}State extends State<Lista${e.clase}> {
  String _busca = '';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.repo,
    builder: (context, _) {
      final todas = widget.repo.${e.lista};
      final vistas = todas.where((x) => x.coincide(_busca)).toList()
        ..sort((a, b) => a.titulo.toLowerCase().compareTo(b.titulo.toLowerCase()));
      return Scaffold(
        appBar: AppBar(title: const Text(${_s(e.plural)})),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: '${e.id}',
          key: const Key('nuevo_${e.id}'),
          icon: const Icon(Icons.add),
          label: const Text('Añadir'),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => Formulario${e.clase}(repo: widget.repo)),
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                key: const Key('buscar_${e.id}'),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Buscar'),
                onChanged: (v) => setState(() => _busca = v),
              ),
            ),
            Expanded(
              child: todas.isEmpty
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('Todavía no hay nada.'),
                        TextButton(
                          key: const Key('ejemplos_${e.id}'),
                          onPressed: () => cargarEjemplos(widget.repo),
                          child: const Text('Cargar datos inventados'),
                        ),
                      ],
                    )
                  : vistas.isEmpty
                  ? const Vacio('Nada coincide con la búsqueda.')
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 88),
                      itemCount: vistas.length,
                      itemBuilder: (context, i) => ListTile(
                        title: Text(vistas[i].titulo),
${otros.isEmpty ? '' : '                        subtitle: Text(\n                          [${otros.map((c) => _valor(c, x: 'vistas[i].')).join(', ')}].where((t) => t.isNotEmpty).join(\' · \'),\n                        ),\n'}                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(builder: (_) => Detalle${e.clase}(repo: widget.repo, id: vistas[i].id)),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      );
    },
  );
}
''';

  // ── datos inventados e informe ───────────────────────────────────────────
  static String _muestra(Campo c, int i) => switch (c.tipo) {
        TipoCampo.entero => '${10 + i * 7}',
        TipoCampo.decimal => '${20 + i * 3}.5',
        TipoCampo.fecha => 'DateTime(${2024 + i}, ${i * 3 + 2}, ${i * 5 + 7})',
        TipoCampo.sino => '${i.isEven}',
        TipoCampo.opciones => _s(c.opciones[i % c.opciones.length]),
        TipoCampo.largo => _s('Texto inventado ${i + 1} para probar cómo se ve ${c.nombre.toLowerCase()}.'),
        _ => _s('${_may(c.nombre)} de ejemplo ${i + 1}'),
      };

  String _ejemplos() {
    final orden = <Entidad>[];
    void mete(Entidad e) {
      orden.add(e);
      d.hijas(e).forEach(mete);
    }

    d.raices.forEach(mete);
    return '''
import 'modelos.dart';
import 'repositorio.dart';

/// Datos inventados para ver la app con algo dentro. Ninguno es real.
Future<void> cargarEjemplos(Repositorio repo) async {
${d.raices.map((r) {
      String crea(Entidad e, String? padre, int i, String v, String sangria) {
        final h = d.hijas(e).toList();
        return '${sangria}final $v = ${e.clase}(\n$sangria  id: repo.nuevoId(),\n'
            '${padre == null ? '' : '$sangria  ${AppDatos.identificador(e.padre!)}Id: $padre.id,\n'}'
            '${e.campos.map((c) => '$sangria  ${c.id}: ${_muestra(c, i)},\n').join()}$sangria);\n'
            '${sangria}await repo.guardar${e.clase}($v);\n'
            '${h.map((x) => crea(x, v, i, '$v${x.clase}', sangria)).join()}';
      }

      return [for (var i = 0; i < 3; i++) crea(r, null, i, '${r.id}${i + 1}', '  ')].join();
    }).join()}}
''';
  }

  String _informe() => '''
import 'documento_pdf.dart';
import 'modelos.dart';
import 'repositorio.dart';

${d.raices.map((e) {
        String hijas(Entidad p, String x, String s) => d.hijas(p).map((h) {
              final v = '$x${h.clase}'.replaceAll('.', '');
              return '''
${s}if (repo.${h.lista}De($x.id).isNotEmpty) p.apartado(${_s(h.plural)});
${s}for (final $v in repo.${h.lista}De($x.id)) {
$s  p.subtitulo($v.titulo);
${h.campos.map((c) => '$s  p.dato(${_s(_may(c.nombre))}, ${_valor(c, x: '$v.')});\n').join()}${hijas(h, v, '$s  ')}$s}
''';
            }).join();
        return '''
/// Informe completo de ${e.nombre.toLowerCase()}, listo para guardar o imprimir.
List<int> informe${e.clase}(${e.clase} x, Repositorio repo) {
  final p = DocumentoPdf(${_s(d.titulo)});
  p.titulo(x.titulo);
${e.campos.map((c) => '  p.dato(${_s(_may(c.nombre))}, ${_valor(c, x: 'x.')});\n').join()}${hijas(e, 'x', '  ')}  return p.bytes();
}
''';
      }).join('\n')}''';

  /// PDF 1.4 con la Helvetica que lleva todo lector: sin paquetes ni fuentes.
  static const documentoPdf = r'''
import 'dart:convert';

/// Un PDF sencillo: título, apartados y datos, con salto de línea y de página.
class DocumentoPdf {
  DocumentoPdf(this.cabecera);
  final String cabecera;
  final List<StringBuffer> _paginas = [];
  double _y = 0;

  static const _ancho = 595.0, _alto = 842.0, _margen = 56.0;

  // Anchos de Helvetica del 32 al 126, en milésimas.
  static const _anchos = [
    278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556, 556, 556,
    556, 556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556, 1015, 667, 667, 722, 722, 667, 611, 778,
    722, 278, 500, 667, 556, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 278,
    278, 278, 469, 556, 333, 556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500, 222, 833, 556, 556,
    556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500, 334, 260, 334, 584,
  ];
  static const _especiales = {
    '€': 0x80, '…': 0x85, '‘': 0x91, '’': 0x92, '“': 0x93, '”': 0x94, '•': 0x95, '–': 0x96, '—': 0x97,
  };

  static double _mide(String s, double t) =>
      s.runes.fold(0.0, (a, c) => a + (c >= 32 && c <= 126 ? _anchos[c - 32] : 600)) * t / 1000;

  static List<String> _parte(String s, double t, double ancho) {
    final out = <String>[];
    for (final parrafo in s.split('\n')) {
      var linea = '';
      for (var p in parrafo.split(RegExp(r'\s+'))) {
        // Una palabra más ancha que la hoja se corta.
        while (_mide(p, t) > ancho) {
          var n = p.length;
          while (n > 1 && _mide(p.substring(0, n), t) > ancho) {
            n--;
          }
          if (linea.isNotEmpty) out.add(linea);
          linea = '';
          out.add(p.substring(0, n));
          p = p.substring(n);
        }
        final junta = linea.isEmpty ? p : '$linea $p';
        if (_mide(junta, t) > ancho) {
          out.add(linea);
          linea = p;
        } else {
          linea = junta;
        }
      }
      out.add(linea);
    }
    return out;
  }

  /// Texto en WinAnsi. Lo que no existe ahí sale como «?».
  static String _pdf(String s) {
    final b = StringBuffer('(');
    for (final c in s.runes) {
      final n = c < 32 ? 32 : c < 127 || (c >= 160 && c < 256) ? c : _especiales[String.fromCharCode(c)] ?? 63;
      if (n == 40 || n == 41 || n == 92) {
        b.write('\\${String.fromCharCode(n)}');
      } else if (n < 127) {
        b.writeCharCode(n);
      } else {
        b.write('\\${n.toRadixString(8).padLeft(3, '0')}');
      }
    }
    b.write(')');
    return b.toString();
  }

  void _escribe(String s, double t, {bool negrita = false, double sangria = 0, double antes = 0}) {
    _y -= antes;
    for (final l in _parte(s, t, _ancho - 2 * _margen - sangria)) {
      if (_paginas.isEmpty || _y - t * 1.4 < _margen) {
        _paginas.add(StringBuffer());
        _y = _alto - _margen;
        final pie = '$cabecera · ${_paginas.length}';
        _paginas.last.writeln('BT /F1 9 Tf $_margen 30 Td ${_pdf(pie)} Tj ET');
      }
      _y -= t * 1.4;
      _paginas.last.writeln(
        'BT /F${negrita ? 2 : 1} $t Tf ${_margen + sangria} ${_y.toStringAsFixed(1)} Td ${_pdf(l)} Tj ET',
      );
    }
  }

  void titulo(String s) => _escribe(s, 20, negrita: true);
  void apartado(String s) => _escribe(s, 14, negrita: true, antes: 14);
  void subtitulo(String s) => _escribe(s, 11, negrita: true, antes: 8);
  void dato(String nombre, String valor) {
    if (valor.trim().isEmpty) return;
    _escribe(nombre, 9, antes: 4);
    _escribe(valor, 11);
  }

  List<int> bytes() {
    if (_paginas.isEmpty) _escribe(' ', 11);
    final n = _paginas.length;
    final objetos = [
      '<< /Type /Catalog /Pages 2 0 R >>',
      '<< /Type /Pages /Count $n /Kids [${[for (var i = 0; i < n; i++) '${5 + i * 2} 0 R'].join(' ')}] >>',
      '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>',
      '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>',
      for (final (i, p) in _paginas.indexed) ...[
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $_ancho $_alto] /Contents ${6 + i * 2} 0 R '
            '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> >>',
        '<< /Length ${p.length} >>\nstream\n${p}endstream',
      ],
    ];
    final b = StringBuffer('%PDF-1.4\n');
    final donde = <int>[];
    for (final (i, o) in objetos.indexed) {
      donde.add(b.length);
      b.write('${i + 1} 0 obj\n$o\nendobj\n');
    }
    final indice = b.length;
    b.write('xref\n0 ${objetos.length + 1}\n0000000000 65535 f \n');
    for (final d in donde) {
      b.write('${d.toString().padLeft(10, '0')} 00000 n \n');
    }
    b.write('trailer\n<< /Size ${objetos.length + 1} /Root 1 0 R >>\nstartxref\n$indice\n%%EOF\n');
    return latin1.encode(b.toString());
  }
}
''';

  // ── pruebas ──────────────────────────────────────────────────────────────
  String _pruebaRepositorio() {
    final r = d.raices.first, h = d.hijas(r).firstOrNull, t = r.titulo;
    final deTexto = t.dart == 'String';
    return '''
import 'package:flutter_test/flutter_test.dart';
import '../lib/almacen.dart';
import '../lib/ejemplos.dart';
import '../lib/modelos.dart';
import '../lib/repositorio.dart';

void main() {
  test('las fechas que no existen no se aceptan', () {
    expect(leerFecha('29/02/2024'), DateTime(2024, 2, 29));
    expect(leerFecha('29/02/2023'), isNull);
    expect(leerFecha('hola'), isNull);
    expect(fechaTexto(DateTime(2024, 3, 5)), '05/03/2024');
  });

  test('lo guardado sigue ahí al volver a abrir', () async {
    final almacen = AlmacenMemoria();
    final repo = Repositorio(almacen);
    await cargarEjemplos(repo);
    final otro = Repositorio(almacen);
    await otro.cargar();
    expect(otro.error, isNull);
${d.entidades.map((e) => '    expect(otro.${e.lista}.map((x) => x.aJson()), repo.${e.lista}.map((x) => x.aJson()));\n    expect(otro.${e.lista}, hasLength(3));\n').join()}  });

  test('cambia y borra solo lo que se pide', () async {
    final repo = Repositorio(AlmacenMemoria());
    await cargarEjemplos(repo);
    final x = repo.${r.lista}.first;
    await repo.guardar${r.clase}(${r.clase}(id: x.id, ${t.id}: ${deTexto ? "'Cambiado'" : _muestra(t, 2)}));
    expect(repo.${r.lista}, hasLength(3));
${deTexto ? "    expect(repo.${r.lista}.first.${t.id}, 'Cambiado');\n    expect(repo.${r.lista}.where((y) => y.coincide('cambiado')), hasLength(1));\n" : ''}    await repo.borrar${r.clase}(x.id);
    expect(repo.${r.lista}.map((y) => y.id), isNot(contains(x.id)));
    expect(repo.${r.lista}, hasLength(2));
${h == null ? '' : '    // Lo que dependía de lo borrado también se va; lo demás no.\n    expect(repo.${h.lista}De(x.id), isEmpty);\n    expect(repo.${h.lista}, hasLength(2));\n'}  });

  test('un archivo estropeado no se sobrescribe', () async {
    final almacen = AlmacenMemoria('{esto no es json');
    final repo = Repositorio(almacen);
    await repo.cargar();
    expect(repo.error, isNotNull);
    await expectLater(() async => cargarEjemplos(repo), throwsStateError);
    expect(almacen.texto, '{esto no es json');
  });
}
''';
  }

  String _pruebaApp() {
    final r = d.raices.first, t = r.titulo;
    final escribe = r.campos.where((c) => c.obligatorio && c.tipo != TipoCampo.sino && c.tipo != TipoCampo.opciones);
    String dato(Campo c) => switch (c.tipo) { TipoCampo.fecha => '05/03/2024', TipoCampo.entero => '7', TipoCampo.decimal => '7.5', _ => 'Prueba ${c.id}' };
    final conNombre = escribe.contains(t);
    return '''
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/almacen.dart';
import '../lib/ejemplos.dart';
import '../lib/main.dart';
import '../lib/repositorio.dart';

void main() {
  for (final tamano in const [Size(360, 640), Size(1280, 800)]) {
    testWidgets('añade, abre y borra en \${tamano.width.toInt()} px', (tester) async {
      tester.view
        ..physicalSize = tamano
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = Repositorio(AlmacenMemoria());
      await tester.pumpWidget(MiApp(repo: repo));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nuevo_${r.id}')));
      await tester.pumpAndSettle();
${escribe.isEmpty ? '' : '''
      // Sin lo obligatorio no se guarda.
      await tester.ensureVisible(find.byKey(const Key('guardar')));
      await tester.tap(find.byKey(const Key('guardar')));
      await tester.pumpAndSettle();
      expect(repo.${r.lista}, isEmpty);
'''}${escribe.map((c) => "      await tester.ensureVisible(find.byKey(const Key('campo_${c.id}')));\n      await tester.enterText(find.byKey(const Key('campo_${c.id}')), '${dato(c)}');\n").join()}      await tester.ensureVisible(find.byKey(const Key('guardar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('guardar')));
      await tester.pumpAndSettle();
      expect(repo.${r.lista}, hasLength(1));
      await tester.tap(find.text(repo.${r.lista}.single.titulo));
      await tester.pumpAndSettle();
${conNombre ? "      expect(find.text('${dato(t)}'), findsWidgets);\n" : ''}      await tester.tap(find.byKey(const Key('borrar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmar')));
      await tester.pumpAndSettle();
      expect(repo.${r.lista}, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('busca entre los datos', (tester) async {
    final repo = Repositorio(AlmacenMemoria());
    await cargarEjemplos(repo);
    await tester.pumpWidget(MiApp(repo: repo));
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNWidgets(3));
    await tester.enterText(find.byKey(const Key('buscar_${r.id}')), 'esto no está');
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNothing);
  });
}
''';
  }

  String _pruebaInforme() {
    final r = d.raices.first;
    return '''
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import '../lib/almacen.dart';
import '../lib/documento_pdf.dart';
import '../lib/ejemplos.dart';
import '../lib/informe.dart';
import '../lib/repositorio.dart';

void main() {
  test('el informe es un PDF con los datos dentro', () async {
    final repo = Repositorio(AlmacenMemoria());
    await cargarEjemplos(repo);
    final t = latin1.decode(informe${r.clase}(repo.${r.lista}.first, repo));
    expect(t, startsWith('%PDF-1.4'));
    expect(t.trimRight(), endsWith('%%EOF'));
    // La tabla del final apunta al sitio exacto de cada objeto.
    final indice = int.parse(RegExp(r'startxref\\n(\\d+)').firstMatch(t)![1]!);
    final filas = RegExp(r'^(\\d{10}) 00000 n', multiLine: true).allMatches(t.substring(indice)).toList();
    expect(filas, isNotEmpty);
    for (final (i, f) in filas.indexed) {
      expect(t.substring(int.parse(f[1]!)), startsWith('\${i + 1} 0 obj'));
    }
  });

  test('un texto largo pasa de página y no pierde los acentos', () {
    final p = DocumentoPdf('Prueba')..titulo('Señal (única)');
    p.dato('Notas', 'palabra ' * 4000);
    final t = latin1.decode(p.bytes());
    expect(RegExp(r'/Count (\\d+)').firstMatch(t)![1], isNot('1'));
    expect(t, contains(r'Se\\361al \\(\\372nica\\)'));
  });
}
''';
  }
}
