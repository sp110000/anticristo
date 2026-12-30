// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/imagenes_screen.dart
//
// Crear una imagen con un texto, o retocar una foto. Todo en este equipo. No se
// guarda nada solo: la imagen se pierde al salir si la persona no la guarda.

import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_colors.dart';
import '../services/ruta_local.dart';
import '../services/imagenes/creador_imagenes.dart';
import '../services/imagenes/modelo_imagen.dart';
import '../services/imagenes/pixeles.dart';
import '../widgets/movimiento.dart';
import '../widgets/pedir_texto.dart';

/// El de este equipo; `null` donde la app no trae el motor.
final CreadorImagenes? creadorImagenes = crearCreadorImagenes();

void abrirImagenes(BuildContext context, {String encargo = ''}) {
  final c = creadorImagenes;
  if (c == null) return;
  Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => ImagenesScreen(creador: c, encargo: encargo)));
}

class ImagenesScreen extends StatefulWidget {
  final CreadorImagenes creador;

  /// Con qué texto empieza.
  final String encargo;
  const ImagenesScreen({super.key, required this.creador, this.encargo = ''});

  @override
  State<ImagenesScreen> createState() => _ImagenesScreenState();
}

enum _Fase { mirando, sinModelo, bajando, lista, creando }

class _ImagenesScreenState extends State<ImagenesScreen> {
  late final _encargo = TextEditingController(text: widget.encargo);
  var _fase = _Fase.mirando;
  var _tamano = TamanoImagen.cuadrada;
  double? _parte;
  bool _cancelar = false;
  Uint8List? _foto, _hecha;
  String? _error;
  Duration? _tardo;

  @override
  void initState() {
    super.initState();
    _mirar();
  }

  @override
  void dispose() {
    _cancelar = true;
    if (_fase == _Fase.creando) widget.creador.parar();
    _encargo.dispose();
    super.dispose();
  }

  Future<void> _mirar() async {
    final hay = await widget.creador.instalado();
    if (mounted) setState(() => _fase = hay ? _Fase.lista : _Fase.sinModelo);
  }

  void _avance(double? x) {
    if (mounted) setState(() => _parte = x);
  }

  Future<void> _instalar() async {
    setState(() {
      _fase = _Fase.bajando;
      _parte = 0;
      _cancelar = false;
      _error = null;
    });
    try {
      await widget.creador.instalar(alAvanzar: _avance, cancelado: () => _cancelar);
    } catch (e) {
      _error = 'No se pudo descargar: $e';
    }
    await _mirar();
  }

  Future<void> _borrar() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
              title: const Text('¿Borrar el modelo de imágenes?'),
              content: Text('Libera ${_gb(ModeloImagen.bytes)}. Para volver a usarlo hay que descargarlo otra vez.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
                TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Borrar')),
              ],
            ));
    if (ok != true) return;
    await widget.creador.desinstalar();
    await _mirar();
  }

  Future<void> _elegirFoto() async {
    try {
      final b = await elegirOEscribir<Uint8List>(context,
          selector: () async {
            final r = await FilePicker.pickFiles(type: FileType.image, withData: true);
            return r?.files.firstOrNull?.bytes;
          },
          porRuta: leerRuta,
          titulo: 'Foto para retocar',
          pista: '/home/usuario/foto.jpg');
      if (b == null) return;
      await leerFoto(b, TamanoImagen.pequena); // se avisa ahora si no se puede leer
      if (mounted) setState(() => _foto = b);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se puede abrir esa imagen. Usa PNG, JPEG o WebP.');
    }
  }

  Future<void> _crear() async {
    final que = _encargo.text.trim();
    if (que.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _fase = _Fase.creando;
      _parte = null;
      _error = null;
    });
    final reloj = Stopwatch()..start();
    try {
      final foto = _foto == null ? null : await leerFoto(_foto!, _tamano);
      final r = await widget.creador.crear(que,
          ancho: foto?.ancho ?? _tamano.ancho,
          alto: foto?.alto ?? _tamano.alto,
          semilla: math.Random().nextInt(1 << 31),
          referencia: foto,
          alAvanzar: _avance);
      if (r != null) {
        _hecha = await aPng(r);
        _tardo = reloj.elapsed;
      }
    } catch (e) {
      _error = 'No se pudo crear: ${e is StateError ? e.message : e}';
    }
    if (mounted) setState(() => _fase = _Fase.lista);
  }

  Future<void> _guardar() async {
    const nombre = 'imagen.png';
    try {
      final ruta = await elegirOEscribir<String>(context,
          selector: () => FilePicker.saveFile(
              dialogTitle: 'Guardar imagen', fileName: nombre, bytes: _hecha),
          porRuta: (r) async {
            await escribirRuta(r, _hecha!);
            return r;
          },
          titulo: 'Guardar imagen',
          boton: 'Guardar',
          pista: '/home/usuario/$nombre');
      if (ruta != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Imagen guardada.')));
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo guardar: $e');
    }
  }

  static String _gb(int b) => '${(b / 1e9).toStringAsFixed(1).replaceAll('.', ',')} GB';
  static String _tiempo(Duration d) =>
      d.inMinutes == 0 ? '${d.inSeconds} s' : '${d.inMinutes} min ${d.inSeconds % 60} s';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: const Entrada(child: Text('Imágenes')),
          actions: [
            if (_fase == _Fase.lista)
              IconButton(
                  tooltip: 'Borrar el modelo de imágenes',
                  onPressed: _borrar,
                  icon: const Icon(Icons.delete_outline)),
          ],
        ),
        // El hueco de verdad: al lado puede estar el menú.
        body: LayoutBuilder(builder: (context, hueco) => ListView(
          padding: EdgeInsets.symmetric(
              vertical: 16, horizontal: math.max(16, (hueco.maxWidth - 680) / 2)),
          children: [
            ...switch (_fase) {
              _Fase.mirando => const [Center(child: CircularProgressIndicator())],
              _Fase.sinModelo => [
                  const Text('Describe una imagen e Intelligence la dibuja. También retoca tus fotos. '
                      'Todo pasa en este equipo: ni el texto ni las fotos salen de él.'),
                  const SizedBox(height: 12),
                  Text('Usa ${ModeloImagen.nombre}. Se descarga una vez (${_gb(ModeloImagen.bytes)}) y '
                      'necesita unos 4 GB de memoria libre. Sin tarjeta gráfica, cada imagen tarda minutos.'),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                      onPressed: _instalar,
                      icon: const Icon(Icons.download),
                      label: Text('Descargar (${_gb(ModeloImagen.bytes)})')),
                ],
              _Fase.bajando => [
                  Text('Descargando… ${((_parte ?? 0) * 100).round()} %'),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: _parte),
                  Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                          onPressed: () => setState(() => _cancelar = true),
                          child: Text(_cancelar ? 'Parando…' : 'Parar y seguir otro día'))),
                ],
              _ => _taller(),
            },
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: AppColors.danger)),
            ],
            if (_hecha != null) ...[
              const SizedBox(height: 20),
              ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.memory(_hecha!,
                      gaplessPlayback: true,
                      semanticLabel: 'Imagen creada con inteligencia artificial')),
              const SizedBox(height: 8),
              Text('Creada con IA en ${_tiempo(_tardo!)}. Puede tener errores.',
                  style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                    onPressed: _guardar,
                    icon: const Icon(Icons.save_alt),
                    label: const Text('Guardar')),
                OutlinedButton(
                    onPressed: _fase == _Fase.creando
                        ? null
                        : () => setState(() {
                              _foto = _hecha;
                              _encargo.clear();
                            }),
                    child: const Text('Seguir retocando esta')),
              ]),
            ],
          ],
        )),
      );

  List<Widget> _taller() {
    final creando = _fase == _Fase.creando;
    return [
      TextField(
        controller: _encargo,
        enabled: !creando,
        minLines: 2,
        maxLines: 6,
        maxLength: 2000,
        decoration: InputDecoration(
            counterText: '',
            border: const OutlineInputBorder(),
            labelText: _foto == null ? 'Qué quieres ver' : 'Qué quieres cambiar en la foto',
            hintText: _foto == null
                ? 'Un faro al amanecer, acuarela, colores suaves'
                : 'Pon el fondo de color azul'),
      ),
      const SizedBox(height: 12),
      if (_foto != null)
        Row(children: [
          ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(_foto!,
                  width: 72, height: 72, cacheWidth: 200, fit: BoxFit.cover, semanticLabel: 'Foto elegida')),
          const SizedBox(width: 12),
          TextButton(
              onPressed: creando ? null : () => setState(() => _foto = null),
              child: const Text('Quitar foto')),
        ])
      else
        Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
                onPressed: creando ? null : _elegirFoto,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const Text('Retocar una foto'))),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final t in TamanoImagen.values)
          ChoiceChip(
              label: Text(t.nombre),
              selected: t == _tamano,
              onSelected: creando ? null : (_) => setState(() => _tamano = t)),
      ]),
      const SizedBox(height: 16),
      if (creando) ...[
        Text(_parte == null
            ? 'Preparando el modelo…'
            : _parte! >= 1
                ? 'Terminando la imagen…'
                : _parte == 0
                ? 'Dibujando…'
                : 'Dibujando… ${(_parte! * 100).round()} %'),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: _parte == null || _parte! <= 0 || _parte! >= 1 ? null : _parte),
        Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: widget.creador.parar, child: const Text('Parar'))),
      ] else
        ListenableBuilder(
          listenable: _encargo,
          builder: (_, __) => FilledButton(
              onPressed: _encargo.text.trim().isEmpty ? null : _crear,
              child: Text(_foto == null ? 'Crear imagen' : 'Retocar')),
        ),
    ];
  }
}
