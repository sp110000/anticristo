// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/plantillas.dart
//
// Puntos de partida que ya funcionan para «crea una app de…». Un modelo de 1–4B
// no levanta un proyecto desde cero: copia el ejemplo que tiene delante. Aquí el
// proyecto lo pone el código y el modelo solo adapta un archivo.

class Plantilla {
  final String nombre;
  final RegExp _pide;
  final Map<String, String> archivos;

  /// El único archivo que adapta el modelo.
  final String entrada;
  final String lenguaje;

  /// Cómo verla en marcha, para la persona.
  final String uso;
  final bool Function(String) valido;
  const Plantilla._(this.nombre, this._pide, this.archivos, this.entrada,
      this.lenguaje, this.uso, this.valido);

  static final _crear = RegExp(
      r'\b(cre[ae]\w*|haz\w*|hacer|constru\w+|desarroll\w+|gener\w+|quiero|necesito|create|build|make)\b',
      caseSensitive: false);
  static final _proyecto = RegExp(
      r'\b(app|apps|aplicaci[oó]n|aplicaciones|proyecto|juego|p[aá]gina|sitio|landing|project|game|website)(?![\wáéíóúñ])',
      caseSensitive: false);

  /// Plantilla que pide [encargo], o `null`.
  static Plantilla? para(String encargo) => !_crear.hasMatch(encargo) || !_proyecto.hasMatch(encargo)
      ? null
      : todas.where((p) => p._pide.hasMatch(encargo)).firstOrNull;

  static final _relleno = RegExp(
      r'^(una?|el|la|los|las|de|del|en|con|para|por|favor|me|que|y|mi|nuev[oa]|simple|sencill[oa]|b[aá]sic[oa]|'
      r'vac[ií][oa]|ejemplo|flutter|dart|web|html|css|js|javascript|m[oó]vil|hola|an?|the|in|new|please|with)$',
      caseSensitive: false);

  /// ¿Dice qué debe hacer la app, o solo con qué se hace?
  static bool conDetalle(String encargo) => encargo
      .split(RegExp(r'[^\wáéíóúñÁÉÍÓÚÑ]+'))
      .any((w) => w.isNotEmpty && !_relleno.hasMatch(w) && !_crear.hasMatch(w) && !_proyecto.hasMatch(w));

  static bool _equilibrado(String t) => const ['{}', '()', '[]'].every(
      (p) => p[0].allMatches(t).length == p[1].allMatches(t).length);

  static bool _dartValido(String t) =>
      RegExp(r'\bmain\s*\(').hasMatch(t) && t.contains('runApp(') && _equilibrado(t) &&
      // Un paquete que no está en pubspec.yaml no compila.
      RegExp(r'''import\s+['"]([^'"]+)''').allMatches(t)
          .every((m) => m[1]!.startsWith('dart:') || m[1]!.startsWith('package:flutter/'));

  static bool _htmlValido(String t) =>
      RegExp(r'<html[\s>]', caseSensitive: false).hasMatch(t) &&
      RegExp(r'</html>\s*$', caseSensitive: false).hasMatch(t) &&
      '<script'.allMatches(t).length == '</script>'.allMatches(t).length &&
      '<style'.allMatches(t).length == '</style>'.allMatches(t).length;

  static final todas = [
    Plantilla._('Flutter web', RegExp(r'\bflutter\b', caseSensitive: false), {
      'pubspec.yaml': _pubspec,
      'lib/main.dart': _main,
      'web/index.html': _indiceFlutter,
      'README.md': '# Mi app\n\nPara verla, con Flutter instalado:\n\n'
          '```bash\nflutter pub get\nflutter run -d chrome\n```\n',
    }, 'lib/main.dart', 'dart',
        'Aquí no se puede compilar Flutter. Para verla: descarga el ZIP y, en un equipo con '
        'Flutter, ejecuta «flutter pub get» y «flutter run -d chrome».', _dartValido),
    Plantilla._('Página web',
        RegExp(r'\b(web|html|landing|sitio|website|p[aá]gina)(?![\wáéíóúñ])', caseSensitive: false), {
      'index.html': _html,
      'README.md': '# Mi página\n\nAbre `index.html` en el navegador.\n',
    }, 'index.html', 'html', 'Ábrela en la pestaña «Vista».', _htmlValido),
  ];

  static const _pubspec = '''
name: mi_app
description: App creada con Intelligence Code.
publish_to: none
version: 1.0.0+1

environment:
  sdk: ^3.0.0

dependencies:
  flutter:
    sdk: flutter

flutter:
  uses-material-design: true
''';

  static const _main = r'''
import 'package:flutter/material.dart';

void main() => runApp(const MiApp());

class MiApp extends StatelessWidget {
  const MiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mi app',
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      home: const Inicio(),
    );
  }
}

class Inicio extends StatefulWidget {
  const Inicio({super.key});

  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> {
  final _texto = TextEditingController();
  final _elementos = <String>[];

  void _agregar() {
    final t = _texto.text.trim();
    if (t.isEmpty) return;
    setState(() => _elementos.add(t));
    _texto.clear();
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mi app')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _texto,
              decoration: const InputDecoration(labelText: 'Escribe algo'),
              onSubmitted: (_) => _agregar(),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: _elementos.length,
                itemBuilder: (context, i) => ListTile(
                  title: Text(_elementos[i]),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete),
                    onPressed: () => setState(() => _elementos.removeAt(i)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _agregar,
        child: const Icon(Icons.add),
      ),
    );
  }
}
''';

  static const _indiceFlutter = r'''
<!DOCTYPE html>
<html>
<head>
  <base href="$FLUTTER_BASE_HREF">
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Mi app</title>
</head>
<body>
  <script src="flutter_bootstrap.js" async></script>
</body>
</html>
''';

  static const _html = '''
<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Mi página</title>
  <style>
    body { font-family: system-ui, sans-serif; max-width: 40rem; margin: 2rem auto; padding: 0 1rem; }
    button { padding: .5rem 1rem; }
  </style>
</head>
<body>
  <h1>Mi página</h1>
  <p>Has pulsado <strong id="cuenta">0</strong> veces.</p>
  <button id="boton">Pulsar</button>
  <script>
    let cuenta = 0;
    document.getElementById('boton').addEventListener('click', () => {
      cuenta++;
      document.getElementById('cuenta').textContent = cuenta;
    });
  </script>
</body>
</html>
''';
}
