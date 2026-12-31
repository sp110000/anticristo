// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/crear_screen.dart
//
// Documentos, hojas de cálculo, presentaciones y objetos 3D. El modelo cargado
// escribe un guion; la persona lo ve hecho, pide cambios, lo corrige y lo guarda.

import 'dart:async';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_colors.dart';
import '../services/crear/documento.dart';
import '../services/crear/escena3d.dart';
import '../services/crear/hoja.dart';
import '../services/crear/letras.dart';
import '../services/crear/libro.dart';
import '../services/crear/obra.dart';
import '../services/crear/presentacion.dart';
import '../services/generation_coordinator.dart';
import '../services/llm_engine.dart';
import '../services/model_manager.dart';
import '../services/ruta_local.dart';
import '../services/uso_modelo.dart';
import '../widgets/crear/editor_documento.dart';
import '../widgets/crear/editor_hoja.dart';
import '../widgets/crear/lienzo_pantalla.dart';
import '../widgets/icono_lili.dart';
import '../widgets/pedir_texto.dart';
import '../widgets/vista_3d.dart';
import 'mis_modelos_screen.dart';

typedef Lectura = Obra? Function(String guion);
typedef Apertura = Obra Function(Uint8List bytes, String nombre);

enum Creacion {
  documento(
      'Documentos',
      Icons.notes,
      'Una carta para pedir vacaciones en agosto',
      'Di qué necesitas y LILI lo escribe. También puedes empezar en blanco o abrir un archivo .docx, .md o .txt. Se guarda en .docx.',
      Documento.instrucciones,
      Documento.leer),
  hoja(
      'Hojas de cálculo',
      Icons.table_chart_outlined,
      'Gastos de una casa al mes, con el total',
      'Di qué quieres llevar y LILI hace la tabla con sus fórmulas. También puedes empezar en blanco o abrir un archivo .xlsx o .csv. Se guarda en .xlsx.',
      Hoja.instrucciones,
      Libro.leer),
  presentacion(
      'Diapositivas',
      Icons.slideshow,
      'Los volcanes, para una clase de 10 años',
      'Di de qué va y LILI escribe las láminas y lo que dirás en cada una. Se guarda en un archivo .pptx.',
      Presentacion.instrucciones,
      Presentacion.leer),
  objeto(
      '3D Make',
      Icons.view_in_ar,
      'Un robot amistoso con antena',
      'Describe un objeto y LILI lo construye con piezas sencillas. Puedes girarlo y guardarlo para Blender o para imprimir. Con un modelo pequeño salen figuras sencillas.',
      Escena3D.instrucciones,
      Escena3D.leer);

  const Creacion(this.nombre, this.icono, this.pista, this.ayuda,
      this.instrucciones, this.leer);
  final String nombre, pista, ayuda, instrucciones;
  final IconData icono;
  final Lectura leer;

  String get gramatica => switch (this) {
        documento => Documento.gramatica,
        hoja => Hoja.gramatica,
        presentacion => Presentacion.gramatica,
        objeto => Escena3D.gramatica,
      };

  /// Los que se editan sobre la propia página se pueden empezar en blanco y abrir.
  Obra Function()? get vacia => switch (this) {
        documento => Documento.vacio,
        hoja => Libro.vacio,
        _ => null
      };
  Map<String, Apertura>? get abre => switch (this) {
        documento => {
            'docx': Documento.abrir,
            'md': Documento.deTexto,
            'txt': Documento.deTexto
          },
        hoja => {'xlsx': Libro.abrir, 'csv': Libro.deCsv, 'tsv': Libro.deCsv},
        _ => null
      };
}

/// Pide el guion al modelo. En las pruebas se cambia por uno fijo.
typedef Escritor = Stream<String> Function(
    Creacion que, String peticion, GenerationUsage uso);

int get _maxTokens => math.min(2048, ModelManager.instance.contextSize ~/ 2);

Stream<String> _conElModelo(
    Creacion que, String peticion, GenerationUsage uso) async* {
  yield* await LLMEngine.pedir(peticion,
      sistema: que.instrucciones,
      gramatica: que.gramatica,
      temperatura: .3,
      maxTokens: _maxTokens,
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
  Obra? _obra;

  /// Lo que había antes de pedir el cambio en marcha.
  Obra? _base;
  final _previas = <Obra?>[], _siguientes = <Obra?>[];
  final _focoEncargo = FocusNode();
  DateTime _ultimaCopia = DateTime(0);
  bool _sinGuardar = false, _conIA = false;
  String? _aviso;

  // El que está en el disco se carga solo al pedirle algo.
  static bool get _hayModelo => const [
        ModelState.ready,
        ModelState.downloaded,
        ModelState.unloading
      ].contains(ModelManager.instance.getState(ModelId.general));

  @override
  void initState() {
    super.initState();
    // Lo medido con otra letra no vale: se vuelve a medir al llegar las nuestras.
    unawaited(Letras.asegura().then((_) {
      LienzoPantalla.olvida();
      if (mounted) setState(() {});
    }, onError: (Object _) {}));
  }

  @override
  void dispose() {
    _focoEncargo.dispose();
    unawaited(_oye?.cancel());
    _soltar();
    _encargo.dispose();
    super.dispose();
  }

  void _soltar() {
    if (_reservado) ModelManager.instance.uso.liberar(UsuarioModelo.chat);
    _reservado = false;
  }

  void _pon(Obra? nueva, Obra? antes) {
    _previas.add(antes);
    _siguientes.clear();
    if (_previas.length > 100) _previas.removeAt(0);
    _ultimaCopia = DateTime(0);
    _obra = nueva;
    _sinGuardar = nueva != null;
    _aviso =
        nueva == null || nueva.avisos.isEmpty ? null : nueva.avisos.join('\n');
  }

  /// Lo que se teclea seguido se deshace de una vez.
  void _editada(Obra nueva, {bool tecleo = false}) => setState(() {
        final ahora = DateTime.now();
        final antes = _obra;
        if (!tecleo || ahora.difference(_ultimaCopia).inMilliseconds > 1200) {
          _previas.add(antes);
        }
        _siguientes.clear();
        if (_previas.length > 100) _previas.removeAt(0);
        _ultimaCopia = ahora;
        _obra = nueva;
        _sinGuardar = true;
      });

  void _deshacer() => _vuelve(_previas, _siguientes);
  void _rehacer() => _vuelve(_siguientes, _previas);
  void _vuelve(List<Obra?> de, List<Obra?> a) => setState(() {
        a.add(_obra);
        _obra = de.removeLast();
        _ultimaCopia = DateTime(0);
        _sinGuardar = _obra != null;
        _aviso = null;
      });

  void _crear() {
    final que = _encargo.text.trim();
    if (que.isEmpty || _creando) return;
    FocusScope.of(context).unfocus();
    final antes = _obra;
    final guion = antes?.guion ?? '';
    if (widget.escritor == null) {
      final mm = ModelManager.instance;
      final aviso = !_hayModelo
          ? 'Carga un modelo para crear.'
          : mm.uso.titular != null
              ? '${mm.uso.titular!.nombre} está usando el modelo. Espera a que termine o detenlo.'
              // Lo tiene que escribir entero otra vez: si no cabe, se perdería el final.
              : guion.length > _maxTokens * 2.8
                  ? 'Es demasiado largo para que este modelo lo escriba otra vez. Cámbialo a mano o usa un modelo con más contexto.'
                  : null;
      if (aviso != null) return setState(() => _aviso = aviso);
      _reservado = mm.uso.ocupar(UsuarioModelo.chat);
    }
    final uso = GenerationUsage();
    final out = StringBuffer();
    var lineas = 0;
    _base = antes;
    setState(() => _aviso = null);
    void fin([Object? error]) {
      if (_oye == null) return;
      _oye = null;
      _soltar();
      if (!mounted) return;
      setState(() {
        final leida = error == null ? widget.que.leer('$out') : null;
        final nueva = leida == null ? null : antes?.tras(leida) ?? leida;
        if (nueva == null || uso.truncated && antes != null) {
          _obra = antes;
          _aviso = error != null
              ? 'No se pudo crear: $error'
              : nueva == null
                  ? 'El modelo no ha escrito nada que se pueda usar. Prueba con otras palabras o con un modelo mayor.'
                  : 'El cambio no cabía entero y no se ha tocado nada. Cámbialo a mano o usa un modelo con más contexto.';
          return;
        }
        _pon(nueva, antes);
        _conIA = true;
        if (uso.truncated) {
          _aviso =
              'La respuesta no cabía y puede faltar el final. Pide algo más corto o usa un modelo con más contexto.';
        }
        _encargo.clear();
      });
    }

    _oye = (widget.escritor ?? _conElModelo)(
            widget.que,
            guion.isEmpty
                ? que
                : 'Esto es lo que hay:\n$guion\n\nCámbialo así y escríbelo entero otra vez: $que',
            uso)
        .listen((t) {
      out.write(t);
      if (!t.contains('\n')) return;
      final todo = '$out';
      final n = '\n'.allMatches(todo).length;
      if (n == lineas) return;
      lineas = n;
      if (widget.que == Creacion.objeto && Escena3D.seRepite(todo)) {
        // Cortar también al motor, que si no seguiría hasta el límite.
        _oye?.cancel().whenComplete(fin);
        return;
      }
      if (mounted) {
        setState(() => _obra =
            widget.que.leer(todo.substring(0, todo.lastIndexOf('\n'))) ??
                _obra);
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
      final parcial = _obra;
      if (!identical(parcial, _base)) {
        _pon(parcial, _base);
        _conIA = true;
      }
    });
    await oye?.cancel();
    _soltar();
  }

  Future<void> _abrir() async {
    final abre = widget.que.abre!;
    if (!await _seguro()) return;
    if (!mounted) return;
    try {
      final r = await elegirOEscribir<(String, Uint8List)>(context,
          selector: () async {
            final f = (await FilePicker.pickFiles(
                    type: FileType.custom,
                    allowedExtensions: [...abre.keys],
                    withData: true))
                ?.files
                .single;
            return f?.bytes == null ? null : (f!.name, f.bytes!);
          },
          porRuta: (r) async =>
              (r.split(RegExp(r'[/\\]')).last, await leerRuta(r)),
          titulo: 'Abrir',
          pista: '/home/usuario/archivo.${abre.keys.first}');
      if (r == null || !mounted) return;
      final lee = abre[r.$1.split('.').last.toLowerCase()];
      if (lee == null) {
        throw FormatException(
            'aquí se abren archivos .${abre.keys.join(', .')}');
      }
      final obra = lee(r.$2, r.$1.replaceFirst(RegExp(r'\.[^.]+$'), ''));
      setState(() {
        _pon(obra, _obra);
        _sinGuardar = _conIA = false;
      });
    } catch (e) {
      if (mounted) setState(() => _aviso = 'No se pudo abrir: $e');
    }
  }

  Future<void> _corregir() async {
    final c = TextEditingController(text: _obra!.guion);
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
    final nueva = widget.que.leer(t);
    setState(() {
      if (nueva == null) {
        _aviso = 'No se entiende el texto. No se ha cambiado nada.';
      } else {
        _pon(nueva, _obra);
      }
    });
  }

  Future<void> _guardar(Formato f) async {
    // Lo que se esté escribiendo en una celda cuenta.
    FocusScope.of(context).unfocus();
    final obra = _obra!;
    final limpio =
        obra.titulo.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '').trim();
    final nombre =
        '${limpio.isEmpty ? 'LILI' : limpio.substring(0, math.min(60, limpio.length)).trim()}.${f.extension}';
    try {
      final datos = await f.bytes();
      if (!mounted) return;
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
        if (identical(obra, _obra)) _sinGuardar = false;
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Guardado.')));
      }
    } catch (e) {
      if (mounted) setState(() => _aviso = 'No se pudo guardar: $e');
    }
  }

  /// Pregunta antes de perder lo que no está en un archivo.
  Future<bool> _seguro() async {
    if (!_sinGuardar && !_creando) return true;
    return await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('No está guardado'),
                    content: const Text(
                        'Si sigues, se perderá lo que has hecho aquí.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Descartar')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Quedarme')),
                    ])) ??
        false;
  }

  void _presentar(Presentacion p, int i) => Navigator.push(
      context,
      MaterialPageRoute<void>(
          fullscreenDialog: true, builder: (_) => _Pase(p, i)));

  Widget _acciones() {
    final libre = !_creando;
    final obra = _obra;
    final abrir =
        widget.que.abre == null ? null : (texto: 'Abrir', alTocar: _abrir);
    if (obra == null) {
      return Wrap(spacing: 8, runSpacing: 8, children: [
        if (widget.que.vacia case final vacia?)
          OutlinedButton(
              onPressed:
                  libre ? () => setState(() => _pon(vacia(), null)) : null,
              child: const Text('Empezar en blanco')),
        if (abrir != null)
          OutlinedButton(
              onPressed: libre ? abrir.alTocar : null,
              child: Text(abrir.texto)),
        if (_previas.isNotEmpty)
          TextButton(
              onPressed: libre ? _deshacer : null,
              child: const Text('Deshacer')),
      ]);
    }
    // Lo principal a la vista; lo demás, en el menú, para no quitar sitio a la página.
    final formatos = obra.formatos;
    final otras = <({String texto, VoidCallback alTocar})>[
      for (final f in formatos.skip(1))
        (texto: f.boton, alTocar: () => _guardar(f)),
      if (widget.que.vacia == null)
        (texto: 'Corregir a mano', alTocar: _corregir),
      if (abrir != null) abrir,
      (
        texto: 'Empezar otra vez',
        alTocar: () => setState(() => _pon(null, _obra))
      ),
    ];
    return Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (obra is Presentacion)
            FilledButton(
                onPressed: () => _presentar(obra, 0),
                child: const Text('Presentar')),
          obra is Presentacion
              ? OutlinedButton(
                  onPressed: libre ? () => _guardar(formatos.first) : null,
                  child: Text(formatos.first.boton))
              : FilledButton(
                  onPressed: libre ? () => _guardar(formatos.first) : null,
                  child: Text(formatos.first.boton)),
          IconButton(
              tooltip: 'Deshacer',
              onPressed: libre && _previas.isNotEmpty ? _deshacer : null,
              icon: const IconoLili(Icons.undo, size: 20)),
          IconButton(
              tooltip: 'Rehacer',
              onPressed: libre && _siguientes.isNotEmpty ? _rehacer : null,
              icon: const IconoLili(Icons.redo, size: 20)),
          PopupMenuButton<VoidCallback>(
              tooltip: 'Más acciones',
              enabled: libre,
              icon: const IconoLili(Icons.more_horiz),
              onSelected: (f) => f(),
              itemBuilder: (_) => [
                    for (final o in otras)
                      PopupMenuItem(value: o.alTocar, child: Text(o.texto))
                  ]),
        ]);
  }

  Widget _vista(double alto) => switch (_obra) {
        final Documento d => EditorDocumento(
            documento: d,
            alCambiar: _creando ? null : _editada,
            deshacer: _previas.isEmpty ? null : _deshacer,
            rehacer: _siguientes.isEmpty ? null : _rehacer),
        final Libro l => EditorHoja(
            libro: l,
            alCambiar: _creando ? null : _editada,
            deshacer: _previas.isEmpty ? null : _deshacer,
            rehacer: _siguientes.isEmpty ? null : _rehacer),
        final Escena3D e => Container(
            height: math.min(460, alto * .6),
            decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.line)),
            child: Vista3D(escena: e)),
        final Presentacion p => GridView.extent(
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
                        onTap: () => _presentar(p, i),
                        child: LaminaVista(p, i)),
                  ),
              ]),
        _ => const SizedBox(),
      };

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_sinGuardar && !_creando,
        onPopInvokedWithResult: (salio, _) async {
          if (salio || !await _seguro() || !context.mounted) return;
          setState(() => _sinGuardar = false);
          await _parar();
          _sinGuardar = false;
          if (context.mounted) Navigator.pop(context);
        },
        child: Scaffold(
          appBar: AppBar(title: Text(widget.que.nombre)),
          body: SafeArea(
            child: LayoutBuilder(builder: (context, hueco) {
              // El documento y la hoja llenan la pantalla y se mueven por dentro.
              final pagina = _obra is Documento || _obra is Libro;
              final ancho = _obra is Libro ? 1400 : 860;
              final lado = EdgeInsets.symmetric(
                  horizontal: math.max(16, (hueco.maxWidth - ancho) / 2));
              final nota = _conIA && _obra != null
                  ? Text(
                      'Creado con IA: revísalo antes de usarlo. No se guarda solo.',
                      style: TextStyle(fontSize: 12, color: AppColors.muted))
                  : null;
              return Column(children: [
                Expanded(
                    child: pagina
                        ? Padding(
                            padding: lado.copyWith(top: 8),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _acciones(),
                                  const SizedBox(height: 8),
                                  Expanded(child: _vista(hueco.maxHeight)),
                                  if (nota != null)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: nota),
                                ]))
                        : ListView(
                            padding: lado.copyWith(top: 12, bottom: 12),
                            children: [
                                if (_obra == null)
                                  Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 14),
                                      child: Text(widget.que.ayuda,
                                          style: TextStyle(
                                              color: AppColors.muted))),
                                _acciones(),
                                const SizedBox(height: 12),
                                _vista(hueco.maxHeight),
                                if (nota != null)
                                  Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: nota),
                              ])),
                // Siempre a la vista, para poder parar o pedir cambios sin buscarlo.
                ConstrainedBox(
                    constraints:
                        BoxConstraints(maxHeight: hueco.maxHeight * .5),
                    child: SingleChildScrollView(
                        padding: lado.copyWith(top: 8, bottom: 12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                  key: const ValueKey('encargo'),
                                  controller: _encargo,
                                  enabled: !_creando,
                                  minLines: 1,
                                  maxLines: 5,
                                  maxLength: 2000,
                                  decoration: InputDecoration(
                                      counterText: '',
                                      labelText: _obra == null
                                          ? 'Qué quieres crear'
                                          : 'Qué quieres cambiar',
                                      hintText: _obra == null
                                          ? widget.que.pista
                                          : null)),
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
                                          onPressed:
                                              _encargo.text.trim().isEmpty
                                                  ? null
                                                  : _crear,
                                          child: Text(_obra == null
                                              ? 'Crear'
                                              : 'Cambiar'))),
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
                                                child: const Text(
                                                    'Elegir modelo'))),
                                ]),
                            ]))),
              ]);
            }),
          ),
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
