// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/estudio.dart
//
// Estado del estudio de programación: proyecto abierto, copia aislada,
// conversación con el agente, pruebas y sesión persistente. La interfaz solo
// pinta esto; el trabajo lo hace [TareaCode], el mismo motor que usa la CLI.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../biblioteca/ficha_modelo.dart';
import '../chat_template.dart';
import '../generation_coordinator.dart';
import '../model_manager.dart';
import '../prompt_builder.dart';
import '../rag_service.dart';
import '../uso_modelo.dart';
import 'accion_modelo.dart';
import 'almacen_sesion.dart';
import 'browser_project.dart';
import 'code_agent.dart';
import 'context_policy.dart';
import 'memory_repo.dart';
import 'parallel_repair.dart';
import 'parche.dart';
import 'project_team.dart';
import 'repository.dart';
import 'second_context_stub.dart' if (dart.library.io) 'second_context.dart';
import 'tarea_code.dart';

enum TipoMensaje { persona, agente, plan, paso, prueba, aviso, error }

class MensajeCode {
  final TipoMensaje tipo;
  final String texto;
  const MensajeCode(this.tipo, this.texto);

  /// Primera línea, para las filas plegadas.
  String get titulo => texto.split('\n').first;
  Map<String, dynamic> toJson() => {'t': tipo.name, 'x': texto};
  static MensajeCode? leer(dynamic j) {
    final tipo = j is Map ? TipoMensaje.values.asNameMap()[j['t']] : null;
    return tipo == null ? null : MensajeCode(tipo, '${(j as Map)['x']}');
  }
}

/// Estado de los archivos cambiados en un momento dado.
typedef _Punto = ({String nombre, Map<String, String> cambios, Set<String> creados});

class Estudio extends ChangeNotifier {
  Estudio({this.almacen = const AlmacenSesion()});

  /// El de la app: la pestaña Code y el botón del chat enseñan el mismo.
  static final Estudio app = Estudio();

  final AlmacenSesion almacen;
  final modelos = ModelManager.instance;
  final _segundo = SecondContext();
  ProjectIndex _indice = ProjectIndex();

  LocalRepo? repo;

  /// Carpeta de disco del proyecto, o `null` si vive solo en la copia.
  String? raiz;

  final List<String> abiertos = [];
  String? activo;
  final List<MensajeCode> mensajes = [];
  final List<String> consola = [];
  ModoCode modo = ModoCode.programar;
  bool ocupado = false;
  bool abriendo = false;
  bool detenido = false;
  bool verificado = false;

  /// Las pruebas pasan, pero un caso del encargo no se cumple.
  bool duda = false;
  TestResult? ultimaPrueba;
  List<String> evidencia = const [];

  /// Lo que el modelo está escribiendo ahora mismo.
  String parcial = '';
  double? ritmo;

  /// Tarea que se quedó a medias (cierre de la app o parada).
  String? interrumpida;
  String borrador = '';
  bool paralelo = false;
  bool usarMemoria = false;
  String memoria = '';
  ChatTemplate? plantillaForzada;

  /// Archivos que cambiaron en disco después de guardar la sesión: contenido
  /// que tenía la copia. No se aplica nada sin que la persona lo decida.
  final Map<String, String> conflictos = {};
  final Map<String, String> guardados = {};

  final List<_Punto> _deshacer = [], _rehacer = [];
  StreamIterator<String>? _tokens;
  Timer? _reloj;
  bool _cerrado = false;

  CodeWorkspace? get files => repo?.files;
  bool get bloqueado => ocupado || abriendo;
  bool get enDisco => raiz != null;
  bool get hayCambios => files?.modified.isNotEmpty ?? false;
  bool get puedeDeshacer => _deshacer.isNotEmpty && !bloqueado;
  bool get puedeRehacer => _rehacer.isNotEmpty && !bloqueado;
  String? get nombreDeshacer => _deshacer.lastOrNull?.nombre;

  @override
  void dispose() {
    _cerrado = true;
    detenido = true;
    _reloj?.cancel();
    _segundo.stop();
    repo?.cancel();
    _tokens?.cancel();
    super.dispose();
  }

  void avisar([bool persistir = true]) {
    if (_cerrado) return;
    if (persistir) _programarGuardado();
    notifyListeners();
  }

  void anotar(TipoMensaje t, String texto) {
    mensajes.add(MensajeCode(t, texto));
    avisar();
  }

  /// Convierte el registro del motor en mensajes y consola.
  void _registro(String s) {
    final titulo = s.split('\n').first;
    if (titulo.startsWith('PRUEBAS')) {
      consola.add(s);
      mensajes.add(MensajeCode(TipoMensaje.prueba, s));
    } else if (titulo.startsWith('Plan · ')) {
      mensajes.add(MensajeCode(TipoMensaje.plan, s.substring(7).trim()));
    } else {
      mensajes.add(MensajeCode(TipoMensaje.paso, s));
    }
    parcial = '';
    avisar();
  }

  // ─────────────────────────────── Proyecto ────────────────────────────────

  Future<void> _abrir(Future<LocalRepo?> Function() leer, {String? carpeta}) async {
    abriendo = true;
    avisar(false);
    try {
      final r = await leer();
      if (r == null || _cerrado) return;
      _poner(r, carpeta);
      for (final a in r.avisos) {
        mensajes.add(MensajeCode(TipoMensaje.aviso, a));
      }
      if (r is MemoryRepo) await _guardarBase(r);
    } catch (e) {
      anotar(TipoMensaje.error, 'No se pudo abrir el proyecto: ${_texto(e)}');
    } finally {
      abriendo = false;
      avisar();
    }
  }

  static String _texto(Object e) =>
      '$e'.replaceFirst(RegExp(r'^(Bad state|FormatException|Invalid argument\(s\)|Unsupported operation|Exception): '), '');

  void _poner(LocalRepo? r, String? carpeta) {
    repo = r;
    raiz = carpeta;
    _indice = ProjectIndex();
    for (final c in [abiertos, mensajes, consola, _deshacer, _rehacer]) {
      c.clear();
    }
    conflictos.clear();
    // Nada del proyecto anterior puede llegar al siguiente: `guardados`
    // acabaría en un commit y `verificado` permitiría guardar sin probar.
    guardados.clear();
    activo = null;
    verificado = duda = false;
    ultimaPrueba = null;
    evidencia = const [];
    interrumpida = null;
    borrador = '';
    paralelo = false;
    usarMemoria = false;
    memoria = '';
    detenido = false;
  }

  Future<void> abrirCarpeta(String ruta) =>
      _abrir(() => LocalRepo.open(ruta), carpeta: ruta);
  Future<void> abrirZip(Uint8List bytes, String nombre) => _abrir(() async =>
      MemoryRepo.zip(bytes, nombre: nombre.replaceFirst(RegExp(r'\.zip$', caseSensitive: false), '')));
  Future<void> abrirArchivos(Map<String, String> archivos) =>
      _abrir(() async => MemoryRepo(archivos, nombre: 'Archivos'));
  Future<void> abrirWeb({required bool carpeta}) =>
      _abrir(() => BrowserProject.pick(carpeta));
  Future<void> nuevo(String nombre) =>
      _abrir(() async => MemoryRepo.nuevo(nombre));
  Future<void> ejemplo() async {
    await _abrir(() async => kIsWeb
        ? BrowserProject.example()
        : MemoryRepo({...BrowserProject.example().base}, nombre: 'Ejemplo'));
    borrador = 'Corrige la suma en src/suma.js y verifica las pruebas.';
    avisar();
  }

  Future<void> cerrar() async {
    repo?.cancel();
    _poner(null, null);
    _reloj?.cancel();
    await almacen.escribir('sesion', null);
    await almacen.escribir('base', null);
    await almacen.escribir('recursos', null);
    avisar(false);
  }

  void abrirArchivo(String n) {
    if (!(files?.names.contains(n) ?? false)) return;
    if (!abiertos.contains(n)) abiertos.add(n);
    activo = n;
    avisar();
  }

  void cerrarArchivo(String n) {
    final i = abiertos.indexOf(n);
    if (i < 0) return;
    abiertos.removeAt(i);
    if (activo == n) {
      activo = abiertos.isEmpty ? null : abiertos[i.clamp(0, abiertos.length - 1)];
    }
    avisar();
  }

  void crear(String ruta) {
    punto('Crear $ruta');
    try {
      files!.create(ruta, '\n');
      abrirArchivo(ruta);
    } catch (e) {
      _deshacer.removeLast();
      anotar(TipoMensaje.error, _texto(e));
    }
  }

  // ─────────────────────────── Edición y deshacer ──────────────────────────

  _Punto _foto(String nombre) => (
        nombre: nombre,
        cambios: {for (final n in files!.modified) n: files!.contents(n)},
        creados: {...files!.created},
      );

  void punto(String nombre) {
    _deshacer.add(_foto(nombre));
    if (_deshacer.length > 40) _deshacer.removeAt(0);
    _rehacer.clear();
  }

  void _volver(_Punto p) {
    final f = files!;
    for (final n in f.modified.toList()) {
      if (p.cambios.containsKey(n)) continue;
      if (f.created.contains(n)) {
        f.discard(n);
        abiertos.remove(n);
        if (activo == n) activo = abiertos.lastOrNull;
      } else {
        f.updateCopy(n, repo!.original(n), repo!.original(n));
      }
    }
    p.cambios.forEach((n, t) => f.names.contains(n)
        ? f.updateCopy(n, t, repo!.original(n))
        : f.create(n, t));
    _tocado();
  }

  void deshacer() {
    if (!puedeDeshacer) return;
    final p = _deshacer.removeLast();
    _rehacer.add(_foto(p.nombre));
    _volver(p);
  }

  void rehacer() {
    if (!puedeRehacer) return;
    final p = _rehacer.removeLast();
    _deshacer.add(_foto(p.nombre));
    _volver(p);
  }

  /// Cualquier cambio en la copia invalida la verificación anterior.
  void _tocado() {
    verificado = duda = false;
    ultimaPrueba = null;
    evidencia = const [];
    avisar();
  }

  String? _editando;
  DateTime _ultimaEdicion = DateTime(0);

  /// Edición a mano. Las pulsaciones seguidas forman un solo paso de deshacer.
  bool editar(String n, String texto) {
    if (bloqueado || !repo!.editableAMano(n)) return false;
    if (files!.contents(n) == texto) return true;
    if (texto.length > 200000 || texto.contains('\x00')) return false;
    final ahora = DateTime.now();
    if (_editando != n || ahora.difference(_ultimaEdicion).inSeconds > 3) {
      punto('Editar $n');
    }
    _editando = n;
    _ultimaEdicion = ahora;
    files!.updateCopy(n, texto, repo!.original(n));
    _tocado();
    return true;
  }

  void restaurar(String n) {
    punto('Descartar cambios de $n');
    final f = files!;
    if (f.created.contains(n)) {
      f.discard(n);
      cerrarArchivo(n);
    } else {
      f.updateCopy(n, repo!.original(n), repo!.original(n));
    }
    _tocado();
  }

  void rechazarFragmento(String n, int i) {
    punto('Rechazar un fragmento de $n');
    files!.updateCopy(n,
        Parche.rechazar(repo!.original(n), files!.contents(n), i), repo!.original(n));
    _tocado();
  }

  void usarConflicto(String n, bool copia) {
    final t = conflictos.remove(n);
    if (t != null && copia) {
      punto('Recuperar la copia de $n');
      files!.names.contains(n)
          ? files!.updateCopy(n, t, repo!.original(n))
          : files!.create(n, t);
      _tocado();
    }
    avisar();
  }

  // ───────────────────────────── Pruebas y Git ─────────────────────────────

  Future<void> probar() async {
    if (bloqueado || repo == null) return;
    ocupado = true;
    detenido = false;
    verificado = false;
    avisar(false);
    try {
      final r = await repo!.test();
      if (_cerrado) return;
      ultimaPrueba = r;
      // Esas pruebas ya pasaban: repetirlas no resuelve la duda.
      duda = duda && r.passed;
      verificado = r.passed && !duda && !detenido;
      _registro('PRUEBAS ${r.passed && !detenido ? 'OK' : 'FALLIDAS'}\n${r.output}');
    } catch (e) {
      anotar(TipoMensaje.error, 'Pruebas: ${_texto(e)}');
    } finally {
      ocupado = false;
      avisar();
    }
  }

  Future<void> git(String comando) async {
    try {
      final t = await repo!.git!.inspect(comando);
      consola.add('git $comando · disco\n$t');
    } catch (e) {
      consola.add('Git · ${_texto(e)}');
    }
    avisar();
  }

  Future<void> crearRama(String nombre) async {
    try {
      await repo!.git!.crearRama(nombre);
      anotar(TipoMensaje.aviso, 'Rama nueva: $nombre. Los próximos commits van en ella.');
    } catch (e) {
      anotar(TipoMensaje.error, 'Git: ${_texto(e)}');
    }
  }

  Future<String> diffGit() => repo!.git!.diff(guardados.keys.toList());

  /// Mensaje propuesto para el commit: la tarea que lo produjo.
  String get mensajeCommit {
    final t = (_objetivo ?? 'Edita ${guardados.keys.join(', ')}')
        .replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length <= 72 ? t : '${t.substring(0, 69)}…';
  }

  Future<void> commit(String mensaje) async {
    try {
      final h = await repo!.git!.commit(guardados, mensaje: mensaje);
      guardados.clear();
      anotar(TipoMensaje.aviso, 'Commit local ${h.substring(0, 8)}: ${mensaje.split('\n').first}');
    } catch (e) {
      anotar(TipoMensaje.error, 'Git: ${_texto(e)}');
    }
  }

  /// Escribe los cambios en la carpeta del proyecto. La persona ya los revisó.
  Future<bool> guardar({bool sinVerificar = false}) async {
    if (bloqueado || !enDisco || !hayCambios) return false;
    if (!verificado && !sinVerificar) return false;
    ocupado = true;
    avisar(false);
    try {
      final cambios = {for (final n in files!.modified) n: files!.contents(n)};
      await repo!.save(sinPruebas: sinVerificar);
      guardados.addAll(cambios);
      _deshacer.clear();
      _rehacer.clear();
      verificado = duda = false;
      evidencia = const [];
      mensajes.add(MensajeCode(TipoMensaje.aviso,
          'Guardado en el proyecto: ${cambios.keys.join(', ')}.'));
      if (usarMemoria) {
        await repo!.remember('${_objetivo ?? 'Edición manual'} · ${cambios.keys.join(', ')}');
        memoria = await repo!.recall();
      }
      return true;
    } catch (e) {
      mensajes.add(MensajeCode(TipoMensaje.error, 'No se guardó todo. ${_texto(e)}'));
      return false;
    } finally {
      ocupado = false;
      avisar();
    }
  }

  Future<void> cambiarMemoria(bool v, {bool borrar = false}) async {
    usarMemoria = v;
    try {
      if (borrar) await repo!.forget();
      if (v) memoria = await repo!.recall();
    } catch (e) {
      anotar(TipoMensaje.error, 'Memoria local no disponible: ${_texto(e)}');
    }
    avisar();
  }

  // ─────────────────────────────── El agente ───────────────────────────────

  String? _objetivo;

  Future<String> _generar(String sistema, String entrada,
      {int? maxTokens, double? temperatura}) async {
    const id = ModelId.general;
    final ctx = await modelos.getContext(id);
    if (detenido) return '';
    if (ctx == null) throw StateError('Carga un modelo GGUF.');
    modelos.markUsed(id);
    final n = modelos.contextSize;
    final prompt = const PromptBuilder().build(
        systemPrompt: sistema,
        history: const [],
        userMessage: entrada,
        template: plantillaForzada ?? modelos.activeTemplate);
    final uso = GenerationUsage();
    final stream = StreamIterator(modelos.generateStream(
        contextId: ctx,
        prompt: prompt,
        usuario: UsuarioModelo.code,
        options: GenerationOptions(
            maxTokens: maxTokens ?? (n > 4096 ? 1536 : n > 2048 ? 1024 : 512),
            temperature: temperatura ?? modelos.ajustes.temperatura ?? 0,
            repeatPenalty: 1.0,
            usage: uso)));
    _tokens = stream;
    final out = StringBuffer();
    final sw = Stopwatch();
    var piezas = 0;
    var pintado = DateTime.now();
    parcial = '';
    avisar(false);
    try {
      while (!detenido && await stream.moveNext()) {
        if (piezas++ == 0) sw.start();
        out.write(stream.current);
        if (piezas % 16 == 0 && AccionModelo.basta(out.toString())) break;
        if (out.length > 24000) throw StateError('Salida demasiado larga');
        final ahora = DateTime.now();
        if (ahora.difference(pintado).inMilliseconds > 400) {
          pintado = ahora;
          parcial = out.toString();
          if (piezas > 4) ritmo = (piezas - 1) * 1000 / sw.elapsedMilliseconds;
          avisar(false);
        }
      }
    } finally {
      _tokens = null;
      await stream.cancel();
    }
    if (piezas > 8) {
      await modelos.anotarNivel(NivelModelo.genera, tokensPorSegundo: ritmo);
    }
    return out.toString();
  }

  void detener() {
    detenido = true;
    _segundo.stop();
    repo?.cancel();
    _tokens?.cancel();
    avisar(false);
  }

  Future<void> continuar() async {
    final t = interrumpida;
    if (t != null) await enviar(t, reanudar: true);
  }

  Future<void> enviar(String texto, {bool reanudar = false}) async {
    final objetivo = texto.trim();
    if (objetivo.isEmpty || bloqueado) return;
    // Reservado hasta el final de la tarea, también mientras corren las pruebas.
    if (!modelos.uso.ocupar(UsuarioModelo.code)) {
      anotar(TipoMensaje.error, modelos.uso.impedimento(null)!);
      return;
    }
    // Sin proyecto se puede preguntar; para programar hay que abrir uno.
    final proyecto = repo ?? MemoryRepo({}, nombre: 'Sin proyecto');
    final modoReal = repo == null ? ModoCode.preguntar : modo;
    if (repo != null && modoReal == ModoCode.programar && !reanudar) {
      punto('Tarea: ${ProjectTeam.clip(objetivo, 40)}');
    }
    ocupado = true;
    detenido = false;
    if (modoReal == ModoCode.programar) {
      verificado = duda = false;
      evidencia = const [];
    }
    _objetivo = objetivo;
    interrumpida = objetivo;
    borrador = '';
    mensajes.add(MensajeCode(TipoMensaje.persona,
        reanudar ? 'Continuar: $objetivo' : objetivo));
    // Guardar YA: si el sistema cierra la app, la tarea se puede reanudar.
    await guardarSesion();
    avisar(false);
    var terminada = false;
    try {
      if (!modelos.isModelReady(ModelId.general) &&
          modelos.getState(ModelId.general) != ModelState.downloaded) {
        throw StateError('Elige antes un modelo GGUF en «Mis modelos».');
      }
      final rag = RagService.instance;
      final codificar = rag.isOnnxActive ? rag.encodeCode : null;
      if (paralelo && parallelAvailable && proyecto.canTest && modoReal == ModoCode.programar) {
        await _enParalelo(objetivo, proyecto);
        terminada = !detenido;
        return;
      }
      final r = await TareaCode(proyecto, ContextPolicy(modelos.contextSize),
              _generar, _registro, () => detenido || _cerrado,
              indice: _indice, encode: codificar)
          .ejecutar(objetivo, modoReal, memoria: usarMemoria ? memoria : '');
      if (_cerrado) return;
      if (detenido) {
        mensajes.add(const MensajeCode(TipoMensaje.aviso,
            'Detenido. Los cambios hechos hasta ahora siguen en la copia; puedes continuar o deshacer.'));
        return;
      }
      terminada = true;
      if (modoReal == ModoCode.programar) {
        verificado = r.verificado;
        duda = r.duda;
        evidencia = r.evidencia;
        if (r.verificado || r.duda) await modelos.anotarNivel(NivelModelo.resuelve);
        final hechos = [
          if (r.respuesta.isNotEmpty) r.respuesta,
          if (proyecto.files.modified.isNotEmpty)
            'Archivos: ${proyecto.files.modified.join(', ')}',
          ...r.evidencia,
        ].join('\n');
        mensajes.add(MensajeCode(
            r.verificado ? TipoMensaje.agente : TipoMensaje.aviso, hechos));
      } else {
        mensajes.add(MensajeCode(TipoMensaje.agente, r.respuesta));
      }
    } catch (e) {
      if (!_cerrado) {
        mensajes.add(MensajeCode(TipoMensaje.error,
            detenido ? 'Detenido.' : 'No se completó la tarea: ${_texto(e)}'));
      }
    } finally {
      modelos.uso.liberar(UsuarioModelo.code);
      if (terminada) interrumpida = null;
      if (repo == null) interrumpida = null;
      parcial = '';
      ocupado = false;
      avisar();
    }
  }

  Future<void> _enParalelo(String objetivo, LocalRepo proyecto) async {
    final ruta = modelos.activeLocator;
    final ram = modelos.deviceProfile?.totalRamMb;
    final necesaria = (modelos.fichaActiva?.memoriaMb(4096) ?? 0) * 2;
    if (ram != null && necesaria > ram * 0.7) {
      _registro('Memoria insuficiente para dos contextos: se trabaja en secuencia.');
      final r = await TareaCode(proyecto, ContextPolicy(modelos.contextSize),
              _generar, _registro, () => detenido || _cerrado, indice: _indice)
          .ejecutar(objetivo, ModoCode.programar);
      verificado = r.verificado;
      duda = r.duda;
      evidencia = r.evidencia;
      return;
    }
    if (ruta == null) throw StateError('Carga un GGUF local antes de iniciar el equipo');
    final rutas = await _indice.rank(proyecto.files, objetivo, stopped: () => detenido);
    try {
      await _segundo.open(ruta, plantillaForzada ?? modelos.activeTemplate);
      if (detenido) return;
      verificado = await ParallelRepair(proyecto.files,
              [(s, i) => _generar(s, i), _segundo.generate], proyecto.test,
              proyecto.editable, () => detenido, _registro)
          .run(objetivo, rutas);
      if (!verificado) _registro('Sin verificación.');
    } finally {
      await _segundo.close();
    }
  }

  /// Texto legible de lo que el modelo está escribiendo.
  String get parcialVisible => AccionModelo.sinPensar(parcial);

  // ───────────────────────────────── Sesión ────────────────────────────────

  void _programarGuardado() {
    if (repo == null) return;
    _reloj?.cancel();
    _reloj = Timer(const Duration(milliseconds: 700), guardarSesion);
  }

  Future<void> _guardarBase(MemoryRepo r) async {
    await almacen.escribir('base', jsonEncode(r.base));
    await almacen.escribir('recursos', r.recursos.isEmpty ? null : jsonEncode(
        {for (final e in r.recursos.entries) e.key: base64Encode(e.value)}));
  }

  Future<void> guardarSesion() async {
    _reloj?.cancel();
    final r = repo;
    if (r == null) return;
    final f = r.files;
    await almacen.escribir(
        'sesion',
        jsonEncode({
          'v': 1,
          'nombre': r.nombre,
          'raiz': raiz,
          'cambios': {for (final n in f.modified) n: f.contents(n)},
          'creados': f.created.toList(),
          'antes': {
            for (final n in f.modified)
              if (!f.created.contains(n)) n: r.original(n)
          },
          'conflictos': conflictos,
          'abiertos': abiertos,
          'activo': activo,
          'mensajes': [
            for (final m in mensajes.length > 200 ? mensajes.sublist(mensajes.length - 200) : mensajes)
              m.toJson()
          ],
          'consola': consola.length > 20 ? consola.sublist(consola.length - 20) : consola,
          'modo': modo.name,
          'borrador': borrador,
          'interrumpida': interrumpida,
          'verificado': verificado,
          'duda': duda,
          'evidencia': evidencia,
        }));
  }

  /// Recupera el trabajo de la última vez. Devuelve `true` si había algo.
  Future<bool> recuperar() async {
    final texto = await almacen.leer('sesion');
    if (texto == null || repo != null || _cerrado) return false;
    try {
      final j = jsonDecode(texto) as Map<String, dynamic>;
      final carpeta = j['raiz'] as String?;
      LocalRepo r;
      if (carpeta != null) {
        r = await LocalRepo.open(carpeta);
      } else {
        final base = jsonDecode(await almacen.leer('base') ?? '{}') as Map;
        final recursos = {
          for (final e in (jsonDecode(await almacen.leer('recursos') ?? '{}') as Map).entries)
            '${e.key}': base64Decode('${e.value}')
        };
        r = kIsWeb
            ? BrowserProject(base.cast<String, String>(), nombre: '${j['nombre']}', recursos: recursos)
            : MemoryRepo(base.cast<String, String>(), nombre: '${j['nombre']}', recursos: recursos);
      }
      if (repo != null || _cerrado) return false;
      _poner(r, carpeta);
      final cambios = (j['cambios'] as Map).cast<String, String>();
      final creados = {...(j['creados'] as List).cast<String>()};
      final antes = (j['antes'] as Map).cast<String, String>();
      conflictos.addAll((j['conflictos'] as Map? ?? {}).cast<String, String>());
      cambios.forEach((n, t) {
        final existe = r.files.names.contains(n);
        if (creados.contains(n)) {
          existe ? conflictos[n] = t : r.files.create(n, t);
        } else if (existe && r.original(n) == antes[n]) {
          r.files.updateCopy(n, t, r.original(n));
        } else {
          conflictos[n] = t;
        }
      });
      abiertos.addAll((j['abiertos'] as List).cast<String>().where(r.files.names.contains));
      activo = abiertos.contains(j['activo']) ? j['activo'] as String : abiertos.firstOrNull;
      mensajes.addAll([
        for (final m in j['mensajes'] as List)
          if (MensajeCode.leer(m) case final x?) x
      ]);
      consola.addAll((j['consola'] as List).cast<String>());
      modo = ModoCode.values.asNameMap()[j['modo']] ?? ModoCode.programar;
      borrador = '${j['borrador'] ?? ''}';
      interrumpida = j['interrumpida'] as String?;
      verificado = j['verificado'] == true && conflictos.isEmpty;
      duda = j['duda'] == true && conflictos.isEmpty;
      evidencia = verificado || duda ? (j['evidencia'] as List? ?? []).cast<String>() : const [];
      if (conflictos.isNotEmpty) {
        mensajes.add(MensajeCode(TipoMensaje.aviso,
            'Han cambiado en disco desde la última vez: ${conflictos.keys.join(', ')}. '
            'Tu copia no se ha aplicado: decide en Cambios.'));
      }
      avisar();
      return true;
    } catch (e) {
      anotar(TipoMensaje.error, 'No se pudo recuperar la sesión anterior: ${_texto(e)}');
      return false;
    }
  }
}
