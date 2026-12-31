// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/crear_screen.dart
//
// Presentaciones y objetos 3D. El modelo cargado escribe un guion; la persona lo
// ve hecho, pide cambios o lo corrige a mano, y lo guarda en un archivo.

import 'dart:async';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_colors.dart';
import '../services/crear/escena3d.dart';
import '../services/crear/presentacion.dart';
import '../services/generation_coordinator.dart';
import '../services/llm_engine.dart';
import '../services/model_manager.dart';
import '../services/ruta_local.dart';
import '../services/uso_modelo.dart';
import '../widgets/icono_lili.dart';
import '../widgets/pedir_texto.dart';
import '../widgets/vista_3d.dart';
import 'mis_modelos_screen.dart';

enum Creacion {
  presentacion('Diapositivas', 'Los volcanes, para una clase de 10 años'),
  objeto('3D Make', 'Un robot amistoso con antena');

  const Creacion(this.nombre, this.pista);
  final String nombre, pista;
}

/// Pide el guion al modelo. En las pruebas se cambia por uno fijo.
typedef Escritor = Stream<String> Function(
    Creacion que, String peticion, GenerationUsage uso);

Stream<String> _conElModelo(
    Creacion que, String peticion, GenerationUsage uso) async* {
  yield* await LLMEngine.pedir(peticion,
      sistema: que == Creacion.objeto ? Escena3D.instrucciones : Presentacion.instrucciones,
      gramatica: que == Creacion.objeto ? Escena3D.gramatica : Presentacion.gramatica,
      temperatura: .3,
      maxTokens: math.min(2048, ModelManager.instance.contextSize ~/ 2),
      uso: uso);
}

void abrirCreacion(BuildContext context, Creacion que) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => CrearScreen(que: que)));

class CrearScreen extends StatefulWidget {
  final Creacion que;
  final Escritor? escritor;
  const CrearScreen({super.key, required this.que, this.escritor});

  @override
  State<CrearScreen> createState() => _CrearScreenState();
}

class _CrearScreenState extends State<CrearScreen> {
  final _encargo = TextEditingController();
  StreamSubscription<String>? _oye;
  bool _reservado = false;
  bool get _creando => _oye != null;
  String _guion = '';
  Presentacion? _presentacion;
  Escena3D? _escena;
  String? _aviso;

  bool get _hay => _presentacion != null || _escena != null;
  // El que está en el disco se carga solo al pedirle algo.
  static bool get _hayModelo => const [
        ModelState.ready,
        ModelState.downloaded,
        ModelState.unloading
      ].contains(ModelManager.instance.getState(ModelId.general));
  bool get _es3d => widget.que == Creacion.objeto;

  @override
  void dispose() {
    unawaited(_oye?.cancel());
    _soltar();
    _encargo.dispose();
    super.dispose();
  }

  void _soltar() {
    if (_reservado) ModelManager.instance.uso.liberar(UsuarioModelo.chat);
    _reservado = false;
  }

  /// Se enseña lo que ya se entiende; lo anterior no se pierde si no se entiende nada.
  bool _poner(String guion) {
    final p = _es3d ? null : Presentacion.leer(guion);
    final e = _es3d ? Escena3D.leer(guion) : null;
    if (p == null && e == null) return false;
    _presentacion = p;
    _escena = e;
    return true;
  }

  void _crear() {
    final que = _encargo.text.trim();
    if (que.isEmpty || _creando) return;
    FocusScope.of(context).unfocus();
    if (widget.escritor == null) {
      final mm = ModelManager.instance;
      final aviso = !_hayModelo
          ? 'Carga un modelo para crear.'
          : mm.uso.titular != null
              ? '${mm.uso.titular!.nombre} está usando el modelo. Espera a que termine o detenlo.'
              : null;
      if (aviso != null) return setState(() => _aviso = aviso);
      _reservado = mm.uso.ocupar(UsuarioModelo.chat);
    }
    final uso = GenerationUsage();
    final antes = _guion;
    final out = StringBuffer();
    var lineas = 0;
    setState(() => _aviso = null);
    void fin([Object? error]) {
      if (_oye == null) return;
      _oye = null;
      _soltar();
      if (!mounted) return;
      setState(() {
        if (_poner(out.toString())) {
          _guion = _presentacion?.guion ?? _escena!.guion;
          if (uso.truncated) {
            _aviso =
                'La respuesta no cabía y puede faltar el final. Pide algo más corto o usa un modelo con más contexto.';
          }
          _encargo.clear();
        } else {
          _poner(antes);
          _aviso = error == null
              ? 'El modelo no ha escrito nada que se pueda usar. Prueba con otras palabras o con un modelo mayor.'
              : 'No se pudo crear: $error';
        }
      });
    }

    _oye = (widget.escritor ?? _conElModelo)(
            widget.que,
            antes.isEmpty
                ? que
                : 'Esto es lo que hay:\n$antes\n\nCámbialo así y escríbelo entero otra vez: $que',
            uso)
        .listen((t) {
      out.write(t);
      final n = '\n'.allMatches(out.toString()).length;
      if (n == lineas) return;
      lineas = n;
      if (_es3d && Escena3D.seRepite(out.toString())) {
        // Cortar también al motor, que si no seguiría hasta el límite.
        _oye?.cancel().whenComplete(fin);
        return;
      }
      if (mounted) {
        setState(() => _poner(
            out.toString().substring(0, out.toString().lastIndexOf('\n'))));
      }
    }, onError: (Object e) {
      unawaited(_oye?.cancel());
      fin(e);
    }, onDone: fin, cancelOnError: true);
    setState(() {});
  }

  Future<void> _parar() async {
    final oye = _oye;
    setState(() {
      _oye = null;
      _guion = _presentacion?.guion ?? _escena?.guion ?? _guion;
    });
    await oye?.cancel();
    _soltar();
  }

  Future<void> _corregir() async {
    final c = TextEditingController(text: _guion);
    final t = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Corregir a mano'),
        content: SizedBox(
            width: 640,
            child: TextField(
                controller: c,
                autofocus: true,
                minLines: 8,
                maxLines: 18,
                style: const TextStyle(
                    fontFamily: 'JetBrainsMono', fontSize: 13))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: const Text('Aplicar')),
        ],
      ),
    );
    if (t == null || !mounted) return;
    setState(() {
      if (_poner(t)) {
        _guion = _presentacion?.guion ?? _escena!.guion;
        _aviso = null;
      } else {
        _aviso = 'No se entiende el texto. No se ha cambiado nada.';
      }
    });
  }

  Future<void> _guardar(String extension) async {
    final titulo = _presentacion?.titulo ?? _escena!.titulo;
    final limpio =
        titulo.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '').trim();
    final nombre =
        '${limpio.isEmpty ? 'LILI' : limpio.substring(0, math.min(60, limpio.length)).trim()}.$extension';
    try {
      final datos = switch (extension) {
        'pptx' => _presentacion!.pptx(),
        'stl' => _escena!.stl(),
        _ => _escena!.glb(),
      };
      final ruta = await elegirOEscribir<String>(context,
          selector: () => FilePicker.saveFile(
              dialogTitle: 'Guardar', fileName: nombre, bytes: datos),
          porRuta: (r) async {
            await escribirRuta(r, datos);
            return r;
          },
          titulo: 'Guardar',
          boton: 'Guardar',
          pista: '/home/usuario/$nombre');
      if (ruta != null && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Guardado.')));
      }
    } catch (e) {
      if (mounted) setState(() => _aviso = 'No se pudo guardar: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.que.nombre)),
        body: SafeArea(
          child: LayoutBuilder(builder: (context, hueco) {
            final lado = EdgeInsets.symmetric(
                horizontal: math.max(16, (hueco.maxWidth - 860) / 2));
            return Column(children: [
              Expanded(
                  child: ListView(
                      padding: lado.copyWith(top: 12, bottom: 12),
                      children: [
                    if (!_hay)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Text(
                              _es3d
                                  ? 'Describe un objeto y LILI lo construye con piezas sencillas. Puedes girarlo y guardarlo para Blender o para imprimir. Con un modelo pequeño salen figuras sencillas.'
                                  : 'Di de qué va y LILI escribe las láminas y lo que dirás en cada una. Se guarda en PowerPoint.',
                              style: TextStyle(color: AppColors.muted))),
                    if (_hay) ...[
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        if (_presentacion case final p?) ...[
                          FilledButton(
                              onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                      fullscreenDialog: true,
                                      builder: (_) => _Pase(p, 0))),
                              child: const Text('Presentar')),
                          OutlinedButton(
                              onPressed:
                                  _creando ? null : () => _guardar('pptx'),
                              child: const Text('Guardar PowerPoint')),
                        ] else ...[
                          FilledButton(
                              onPressed:
                                  _creando ? null : () => _guardar('glb'),
                              child: const Text('Guardar en 3D (GLB)')),
                          OutlinedButton(
                              onPressed:
                                  _creando ? null : () => _guardar('stl'),
                              child: const Text('Para imprimir (STL)')),
                        ],
                        OutlinedButton(
                            onPressed: _creando ? null : _corregir,
                            child: const Text('Corregir a mano')),
                        TextButton(
                            onPressed: _creando
                                ? null
                                : () => setState(() {
                                      _guion = '';
                                      _presentacion = null;
                                      _escena = null;
                                      _aviso = null;
                                    }),
                            child: const Text('Empezar otra vez')),
                      ]),
                      const SizedBox(height: 12),
                    ],
                    if (_escena case final e?)
                      Container(
                          height: math.min(460, hueco.maxHeight * .6),
                          decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.line)),
                          child: Vista3D(escena: e)),
                    if (_presentacion case final p?)
                      GridView.extent(
                          maxCrossAxisExtent: 430,
                          childAspectRatio: 16 / 9,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          children: [
                            for (var i = 0; i <= p.laminas.length; i++)
                              Semantics(
                                button: true,
                                label: 'Lámina ${i + 1}',
                                child: InkWell(
                                    onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                            fullscreenDialog: true,
                                            builder: (_) => _Pase(p, i))),
                                    child: LaminaVista(p, i)),
                              ),
                          ]),
                    if (_hay)
                      Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                              'Creado con IA: revísalo antes de usarlo. No se guarda solo.',
                              style: TextStyle(
                                  fontSize: 12, color: AppColors.muted))),
                  ])),
              // Siempre a la vista, para poder parar o pedir cambios sin buscarlo.
              ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: hueco.maxHeight * .6),
                  child: SingleChildScrollView(
                      padding: lado.copyWith(top: 8, bottom: 12),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                                controller: _encargo,
                                enabled: !_creando,
                                minLines: 1,
                                maxLines: 5,
                                maxLength: 2000,
                                decoration: InputDecoration(
                                    counterText: '',
                                    labelText: _hay
                                        ? 'Qué quieres cambiar'
                                        : 'Qué quieres crear',
                                    hintText: _hay ? null : widget.que.pista)),
                            const SizedBox(height: 12),
                            if (_aviso case final a?)
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Text(a,
                                      style: TextStyle(
                                          color: AppColors.danger,
                                          fontWeight: FontWeight.w600))),
                            if (_creando) ...[
                              const LinearProgressIndicator(),
                              Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                      onPressed: _parar,
                                      child: const Text('Parar'))),
                            ] else
                              Wrap(spacing: 8, children: [
                                ListenableBuilder(
                                    listenable: _encargo,
                                    builder: (_, __) => FilledButton(
                                        onPressed: _encargo.text.trim().isEmpty
                                            ? null
                                            : _crear,
                                        child:
                                            Text(_hay ? 'Cambiar' : 'Crear'))),
                                if (widget.escritor == null)
                                  ListenableBuilder(
                                      listenable: ModelManager.instance,
                                      builder: (_, __) => _hayModelo
                                          ? const SizedBox()
                                          : OutlinedButton(
                                              onPressed: () => Navigator.push(
                                                  context,
                                                  MaterialPageRoute<void>(
                                                      builder: (_) =>
                                                          const MisModelosScreen())),
                                              child:
                                                  const Text('Elegir modelo'))),
                              ]),
                          ]))),
            ]);
          }),
        ),
      );
}

/// Una lámina a cualquier tamaño: se dibuja a 960 × 540 y se escala. La 0 es la portada.
class LaminaVista extends StatelessWidget {
  final Presentacion presentacion;
  final int cual;
  const LaminaVista(this.presentacion, this.cual, {super.key});

  @override
  Widget build(BuildContext context) {
    final l = cual == 0 ? null : presentacion.laminas[cual - 1];
    const tinta = Color(0xFF111111);
    return FittedBox(
      child: Container(
        width: 960,
        height: 540,
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(66, 40, 66, 36),
        child: MediaQuery.withNoTextScaling(
          child: l == null
              ? Center(
                  child: Text(presentacion.titulo,
                      textAlign: TextAlign.center,
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: tinta,
                          fontSize: 56,
                          height: 1.15,
                          fontWeight: FontWeight.w700)))
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.titulo,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: tinta,
                          fontSize: 38,
                          height: 1.15,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 24),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, c) => FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.topLeft,
                        child: SizedBox(
                          width: c.maxWidth,
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final p in l.puntos)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 14),
                                    child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text('•  ',
                                              style: TextStyle(
                                                  color: tinta,
                                                  fontSize: 26,
                                                  height: 1.3)),
                                          Expanded(
                                              child: Text(p,
                                                  style: const TextStyle(
                                                      color: tinta,
                                                      fontSize: 26,
                                                      height: 1.3))),
                                        ]),
                                  ),
                              ]),
                        ),
                      ),
                    ),
                  ),
                ]),
        ),
      ),
    );
  }
}

/// A pantalla completa: toque, flechas o espacio para avanzar.
class _Pase extends StatefulWidget {
  final Presentacion presentacion;
  final int desde;
  const _Pase(this.presentacion, this.desde);

  @override
  State<_Pase> createState() => _PaseState();
}

class _PaseState extends State<_Pase> {
  late int _i = widget.desde;
  bool _notas = false;

  void _ir(int n) => setState(
      () => _i = (_i + n).clamp(0, widget.presentacion.laminas.length));

  @override
  Widget build(BuildContext context) {
    final l = _i == 0 ? null : widget.presentacion.laminas[_i - 1];
    return Scaffold(
      backgroundColor: Colors.black,
      body: CallbackShortcuts(
        bindings: {
          for (final k in [
            LogicalKeyboardKey.arrowRight,
            LogicalKeyboardKey.space,
            LogicalKeyboardKey.pageDown
          ])
            SingleActivator(k): () => _ir(1),
          for (final k in [
            LogicalKeyboardKey.arrowLeft,
            LogicalKeyboardKey.pageUp
          ])
            SingleActivator(k): () => _ir(-1),
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.maybePop(context),
        },
        child: Focus(
          autofocus: true,
          child: SafeArea(
            child: Column(children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _ir(1),
                  onHorizontalDragEnd: (d) =>
                      _ir((d.primaryVelocity ?? 0) > 0 ? -1 : 1),
                  child: SizedBox.expand(
                      child: LaminaVista(widget.presentacion, _i)),
                ),
              ),
              if (_notas)
                Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                        (l?.notas ?? '').isEmpty
                            ? 'Sin notas en esta lámina.'
                            : l!.notas,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15))),
              Row(children: [
                IconButton(
                    tooltip: 'Cerrar',
                    color: Colors.white,
                    onPressed: () => Navigator.pop(context),
                    icon: const IconoLili(Icons.close)),
                Expanded(
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                            onPressed: () => setState(() => _notas = !_notas),
                            child: Text(_notas ? 'Ocultar notas' : 'Notas',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white))))),
                IconButton(
                    tooltip: 'Anterior',
                    color: Colors.white,
                    onPressed: _i == 0 ? null : () => _ir(-1),
                    icon: const IconoLili(Icons.chevron_left)),
                Text('${_i + 1} / ${widget.presentacion.laminas.length + 1}',
                    style: const TextStyle(color: Colors.white)),
                IconButton(
                    tooltip: 'Siguiente',
                    color: Colors.white,
                    onPressed: _i == widget.presentacion.laminas.length
                        ? null
                        : () => _ir(1),
                    icon: const IconoLili(Icons.chevron_right)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
