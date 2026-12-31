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

import 'package:crypto/crypto.dart';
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
import 'cambios.dart';
import 'code_agent.dart';
import 'copia_guardada.dart';
import 'ejemplo_persona.dart';
import 'ficheros_proyecto.dart';
import 'guardado.dart';
import 'context_policy.dart';
import 'ejecucion.dart';
import 'lanzador.dart';
import 'medidor.dart';
import 'memoria_proyecto.dart';
import 'mcp.dart';
import 'memory_repo.dart';
import 'parallel_repair.dart';
import 'parche.dart';
import 'project_team.dart';
import 'repository.dart';
import 'second_context_stub.dart' if (dart.library.io) 'second_context.dart';
import 'subagentes.dart';
import 'tarea_code.dart';
import 'terminal_proyecto.dart';
import 'vista_web.dart';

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
typedef _Punto = ({String nombre, Foto cambios});

/// Una sesión guardada: el proyecto, lo hablado y lo que no se guardó.
class SesionGuardada {
  final String id, nombre, titulo;
  final DateTime fecha;
  final int pendientes;
  const SesionGuardada(this.id, this.nombre, this.titulo, this.fecha, this.pendientes);
  Map<String, dynamic> toJson() => {
        'id': id, 'nombre': nombre, 'titulo': titulo, //
        'fecha': fecha.toIso8601String(), 'pendientes': pendientes,
      };
  static SesionGuardada? leer(dynamic j) => j is Map && j['id'] is String
      ? SesionGuardada(j['id'], '${j['nombre']}', '${j['titulo']}',
          DateTime.tryParse('${j['fecha']}') ?? DateTime(2026), j['pendientes'] is int ? j['pendientes'] : 0)
      : null;
}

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
  final List<String> historialTerminal = [];
  String? herramientaActiva;

  // Las consultas pueden contener fragmentos del proyecto. Solo quedan en RAM.
  List<String> get _registroPersistente =>
      consola.reversed.where((s) => !s.startsWith('› ')).take(20).toList().reversed.toList();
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
  int? primerFragmentoMs;
  // Las actualizaciones parciales no deben reconstruir el editor y el árbol.
  final progresoModelo = ValueNotifier<int>(0);

  /// Tarea que se quedó a medias (cierre de la app o parada).
  String? interrumpida;
  String borrador = '';
  bool paralelo = false;
  bool segundaOpinion = false;
  String? actividadEquipo;
  bool usarMemoria = false;

  /// El agente puede buscar en los documentos importados en la app.
  bool usarDocumentos = false;
  String memoria = '';
  ChatTemplate? plantillaForzada;

  /// Archivos que cambiaron en disco después de guardar la sesión: contenido
  /// que tenía la copia. No se aplica nada sin que la persona lo decida.
  final Map<String, String> conflictos = {};
  final Foto guardados = {};

  final List<_Punto> _deshacer = [], _rehacer = [];
  StreamIterator<String>? _tokens;
  Timer? _reloj;
  bool _cerrado = false;

  /// Trabaja el agente (y no, por ejemplo, un guardado): la persona puede
  /// seguir editando.
  bool tareaEnCurso = false;

  /// Archivos protegidos que quiso cambiar el agente en el último encargo.
  List<String> pedidos = const [];

  /// Comprobar que el cambio hace lo que pide el encargo, además de las pruebas.
  bool aFondo = true;

  /// Las pruebas ya pasan y se puede revisar; el agente sigue comprobando.
  bool comprobando = false;
  TareaCode? _tarea;
  ResultadoTarea? _resultado;

  /// Lo que falta por comprobar del último encargo y resuelve un ejemplo.
  List<String> get faltan => _resultado?.faltan ?? const [];

  /// No quiere esperar más: se queda con el cambio que ya pasa las pruebas.
  void bastaDeComprobar() {
    _tarea?.bastaDeComprobar();
    comprobando = false;
    actividadEquipo = 'Terminando…';
    avisar(false);
  }

  /// Un ejemplo de la persona para [falta] se convierte en prueba.
  Future<void> darEjemplo(String falta, String ejemplo) async {
    final r = _resultado, p = repo;
    if (bloqueado || r == null || p == null) return;
    ocupado = true;
    avisar(false);
    try {
      punto('Ejemplo: ${ProjectTeam.clip(ejemplo, 40)}');
      final e = await EjemploPersona.probar(p, ejemplo);
      if (_cerrado) return;
      final n = _resultado = r.conEjemplo(falta, ejemplo, e);
      verificado = n.verificado;
      duda = n.duda;
      evidencia = n.evidencia;
      mensajes.add(MensajeCode(verificado ? TipoMensaje.agente : TipoMensaje.aviso, [
        n.evidencia.last,
        if (e.ejecutado) 'Se queda como prueba en ${e.ruta}.',
      ].join('\n')));
      if (e.ejecutado && !e.pasa) borrador = 'Corrige el código para que $ejemplo';
    } catch (x) {
      anotar(TipoMensaje.error, 'No se pudo probar el ejemplo: ${_texto(x)}');
    } finally {
      ocupado = false;
      avisar();
    }
  }

  /// La persona lo permite para repetir ese encargo, y solo para él.
  Future<void> permitirYRepetir() async {
    final o = _objetivo;
    if (bloqueado || o == null || pedidos.isEmpty) return;
    files!.autorizados.addAll(pedidos);
    pedidos = const [];
    await enviar(o);
  }

  /// El editor enseña cada archivo que cambia el agente.
  bool seguir = true;

  /// Veces que la persona ha editado; dice si una prueba se ha quedado vieja.
  int _ediciones = 0;

  CodeWorkspace? get files => repo?.files;
  bool get bloqueado => ocupado || abriendo;
  bool get puedeEditar => !abriendo && (!ocupado || tareaEnCurso);
  bool get enDisco => raiz != null;
  bool get hayCambios => files?.conCambios ?? false;
  bool get puedeDeshacer => _deshacer.isNotEmpty && !bloqueado;
  bool get puedeRehacer => _rehacer.isNotEmpty && !bloqueado;
  String? get nombreDeshacer => _deshacer.lastOrNull?.nombre;

  @override
  void dispose() {
    _cerrado = true;
    detenido = true;
    _reloj?.cancel();
    _relojVista?.cancel();
    progresoModelo.dispose();
    ejecucion?.detener();
    _segundo.stop();
    repo?.cancel();
    _cancelarPrueba();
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
      final m = RegExp(r'^Archivo · (?:creado|modificado) (.+)$').firstMatch(s);
      if (m != null) {
        _alCambiarVista();
        // Sin quitarle el archivo a quien está escribiendo.
        if (seguir && DateTime.now().difference(_ultimaEdicion).inSeconds > 10) {
          abrirArchivo(m[1]!);
        }
      }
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
      if (!await _archivar()) throw StateError(_noCabe);
      _poner(r, carpeta);
      for (final a in r.avisos) {
        mensajes.add(MensajeCode(TipoMensaje.aviso, a));
      }
      if (r is MemoryRepo) await _guardarBase(r);
      await cambiarMemoria(true);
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
    ejecucion?.detener();
    ejecucion = null;
    arranque = null;
    herramientaActiva = null;
    repo = r;
    raiz = carpeta;
    if (r is MemoryRepo) {
      // Dos ZIP o selecciones llamados «Archivos» pueden ser proyectos distintos.
      // La copia original permanece estable al editar y recuperar una sesión.
      final base = r.base;
      final identidad = jsonEncode([
        r.nombre,
        for (final ruta in base.keys.toList()..sort())
          [ruta, sha256.convert(utf8.encode(base[ruta]!)).toString()],
        'revisables',
        for (final ruta in r.revisables.keys.toList()..sort())
          [ruta, sha256.convert(utf8.encode(r.revisables[ruta]!)).toString()],
        'recursos',
        for (final ruta in r.recursos.keys.toList()..sort())
          [ruta, sha256.convert(r.recursos[ruta]!).toString()],
      ]);
      final clave = 'memoria2-${sha256.convert(utf8.encode(identidad))}'.substring(0, 32);
      r.memoriaLee = () => almacen.leer(clave);
      r.memoriaEscribe = (t) => almacen.escribir(clave, t);
    }
    _objetivo = null;
    parcial = '';
    ritmo = null;
    primerFragmentoMs = null;
    _indice = ProjectIndex();
    for (final c in [abiertos, mensajes, consola, historialTerminal, _deshacer, _rehacer]) {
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
    paralelo = segundaOpinion = false;
    actividadEquipo = null;
    usarMemoria = usarDocumentos = false;
    memoria = '';
    detenido = false;
    comprobando = false;
    _tarea = null;
    _resultado = null;
    pedidos = const [];
  }

  Future<void> abrirCarpeta(String ruta) =>
      _abrir(() => LocalRepo.open(ruta), carpeta: ruta);
  Future<void> abrirZip(Uint8List bytes, String nombre) => _abrir(() async =>
      MemoryRepo.zip(bytes, nombre: nombre.replaceFirst(RegExp(r'\.zip$', caseSensitive: false), '')));
  Future<void> abrirArchivos(Map<String, String> archivos) =>
      _abrir(() async => MemoryRepo(archivos, nombre: 'Archivos'));
  Future<void> importarWeb(String modo, Future<List<String>?> Function(Map<String,int>) seleccionar) =>
      _abrir(() => BrowserProject.abrir(modo, seleccionar));

  Future<void> abrirWeb({required bool carpeta}) =>
      _abrir(() => BrowserProject.pick(carpeta));

  /// En el escritorio, un proyecto nuevo es una carpeta de verdad: ahí se
  /// compila y se prueba cualquier lenguaje instalado, no solo JavaScript.
  Future<void> nuevo(String nombre) async {
    final carpeta = LocalRepo.supported ? await carpetaNueva(nombre) : null;
    if (carpeta != null) return abrirCarpeta(carpeta);
    await _abrir(() async => MemoryRepo.nuevo(nombre));
  }
  Future<void> ejemplo() async {
    await _abrir(() async => kIsWeb
        ? BrowserProject.example()
        : MemoryRepo({...BrowserProject.example().base}, nombre: 'Ejemplo'));
    borrador = 'Corrige la suma en src/suma.js y verifica las pruebas.';
    avisar();
  }

  void nuevaSesion() {
    if (bloqueado) return;
    unawaited(_archivar(copia: true));
    _vaciaChat();
  }

  /// Elimina lo hablado, sin dejar copia en [sesiones]. El proyecto, sus archivos
  /// y los cambios sin guardar siguen como están.
  void eliminarChat() {
    if (bloqueado) return;
    _vaciaChat();
  }

  void _vaciaChat() {
    mensajes.clear();
    interrumpida = null;
    borrador = parcial = '';
    ritmo = null;
    primerFragmentoMs = null;
    detenido = false;
    _objetivo = null;
    avisar();
  }

  /// Cierra el proyecto. La sesión queda en [sesiones] salvo que se descarte.
  /// Devuelve `false`, sin cerrar nada, si no se ha podido guardar.
  Future<bool> cerrar({bool descartar = false}) async {
    if (!descartar && !await _archivar()) return false;
    repo?.cancel();
    _poner(null, null);
    _reloj?.cancel();
    for (final k in _claves) {
      await almacen.escribir(k, null);
    }
    avisar(false);
    return true;
  }

  // ─────────────────────────────── Sesiones ────────────────────────────────

  static const _claves = ['sesion', 'base', 'recursos', 'revisables'];
  static const _maxSesiones = 12;

  /// Las que se pueden volver a abrir, la más reciente primero.
  Future<List<SesionGuardada>> sesiones() async {
    try {
      return [
        for (final s in jsonDecode(await almacen.leer('sesiones') ?? '[]') as List)
          if (SesionGuardada.leer(s) case final x?) x
      ];
    } catch (_) {
      return const [];
    }
  }

  String get _titulo {
    final t = mensajes.where((m) => m.tipo == TipoMensaje.persona).firstOrNull?.texto;
    return t == null ? 'Edición a mano' : ProjectTeam.clip(t.split('\n').first, 80);
  }

  /// Aparta la sesión abierta para poder volver a ella. Con [copia], la abierta
  /// sigue con sus cambios y aquí solo queda lo hablado. Lee antes de
  /// esperar a nada: quien llama puede vaciar la conversación justo después.
  /// `false` si no ha cabido: entonces la abierta no se puede quitar de en medio.
  Future<bool> _archivar({bool copia = false}) async {
    final r = repo;
    if (r == null || mensajes.every((m) => m.tipo == TipoMensaje.aviso) && !hayCambios) return true;
    final s = SesionGuardada('${DateTime.now().microsecondsSinceEpoch}', r.nombre, _titulo,
        DateTime.now(), copia ? 0 : r.cambios.length);
    final texto = _sesionJson(r, soloHablado: copia);
    var bien = await almacen.escribir('sesion-${s.id}', texto);
    for (final k in _claves.skip(1)) {
      if (!bien) break;
      if (await almacen.leer(k) case final t?) bien = await almacen.escribir('$k-${s.id}', t);
    }
    if (!bien) {
      await _borrarArchivos(s.id);
      return false;
    }
    final l = [s, ...await sesiones()];
    // Las que tienen algo sin guardar no se borran solas.
    final fuera = [for (final x in l.skip(_maxSesiones)) if (x.pendientes == 0) x];
    for (final x in fuera) {
      await _borrarArchivos(x.id);
    }
    return almacen.escribir('sesiones', jsonEncode([for (final x in l) if (!fuera.contains(x)) x]));
  }

  static const _noCabe = 'No hay sitio para guardar la sesión abierta, así que sigue abierta. '
      'Guarda o descarga sus cambios, o borra sesiones antiguas.';

  Future<void> _borrarArchivos(String id) async {
    for (final k in _claves) {
      await almacen.escribir('$k-$id', null);
    }
  }

  Future<void> borrarSesion(String id) async {
    await _borrarArchivos(id);
    await almacen.escribir('sesiones', jsonEncode([for (final x in await sesiones()) if (x.id != id) x]));
    avisar(false);
  }

  /// Cierra la abierta sin perderla y vuelve a [id].
  Future<bool> abrirSesion(String id) async {
    if (bloqueado) return false;
    final texto = await almacen.leer('sesion-$id');
    if (texto == null) return false;
    abriendo = true;
    avisar(false);
    try {
      if (!await _archivar()) {
        anotar(TipoMensaje.error, _noCabe);
        return false;
      }
      _reloj?.cancel();
      repo?.cancel();
      _poner(null, null);
      await almacen.escribir('sesion', texto);
      for (final k in _claves.skip(1)) {
        await almacen.escribir(k, await almacen.leer('$k-$id'));
      }
      final bien = await recuperar();
      // Con conflictos o si no se abre, la original se conserva.
      if (bien && conflictos.isEmpty) await borrarSesion(id);
      return bien;
    } finally {
      abriendo = false;
      avisar();
    }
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

  _Punto _foto(String nombre) => (nombre: nombre, cambios: files!.foto());

  void punto(String nombre) {
    _deshacer.add(_foto(nombre));
    if (_deshacer.length > 40) _deshacer.removeAt(0);
    _rehacer.clear();
  }

  void _volver(_Punto p) {
    files!.volver(p.cambios, repo!.original);
    abiertos.removeWhere((n) => !files!.names.contains(n));
    if (!abiertos.contains(activo)) activo = abiertos.lastOrNull;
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
    _resultado = null;
    ultimaPrueba = null;
    evidencia = const [];
    _alCambiarVista();
    avisar();
  }

  String? _editando;
  DateTime _ultimaEdicion = DateTime(0);

  /// Edición a mano. Las pulsaciones seguidas forman un solo paso de deshacer.
  bool editar(String n, String texto) {
    if (!puedeEditar || !repo!.editableAMano(n)) return false;
    if (files!.contents(n) == texto) return true;
    if (texto.length > 200000 || texto.contains('\x00')) return false;
    final ahora = DateTime.now();
    _ediciones++;
    if (tareaEnCurso) {
      // Desde ahora este archivo es de la persona: el agente no lo pisa, y
      // deshacer la tarea tampoco se lleva lo que ella ha escrito.
      files!.dePersona.add(n);
      _deshacer.lastOrNull?.cambios[n] = texto;
    } else if (_editando != n || ahora.difference(_ultimaEdicion).inSeconds > 3) {
      punto('Editar $n');
    }
    _editando = n;
    _ultimaEdicion = ahora;
    files!.updateCopy(n, texto, repo!.original(n));
    _tocado();
    return true;
  }

  /// Devuelve al agente un archivo que la persona estaba editando.
  void soltar(String n) {
    files?.dePersona.remove(n);
    avisar(false);
  }

  void restaurar(String n) {
    punto('Descartar cambios de $n');
    final f = files!;
    f.volver(f.foto()..remove(n), repo!.original);
    if (!f.names.contains(n)) cerrarArchivo(n);
    _tocado();
  }

  /// Quita un archivo de la copia. En el proyecto no se borra hasta guardar.
  void borrar(String n) {
    if (bloqueado || !repo!.editableAMano(n)) return;
    punto('Borrar $n');
    files!.delete(n, repo!.original(n));
    cerrarArchivo(n);
    _tocado();
  }

  void mover(String de, String a) {
    if (bloqueado || !repo!.editableAMano(de)) return;
    punto('Mover $de');
    unawaited(files!.execute({'tool': 'move', 'file': de, 'to': a}, (_, __, ___) async => true).then((r) {
      if (r.startsWith('Cambio aplicado')) {
        final i = abiertos.indexOf(de);
        if (i >= 0) abiertos[i] = a;
        if (activo == de) activo = a;
      } else {
        _deshacer.removeLast();
        anotar(TipoMensaje.error, r);
      }
      _tocado();
    }));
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

  Completer<void>? _cortePrueba;
  void _cancelarPrueba() {
    final c = _cortePrueba;
    if (c != null && !c.isCompleted) c.complete();
  }

  /// Una prueba fuera del equipo es informativa. No cambia la verificación
  /// local ni el permiso para guardar archivos.
  Future<void> pruebaExterna(Future<TestResult> Function(Future<void>) ejecutar) async {
    final proyecto = repo;
    if (bloqueado || proyecto == null || _cerrado) return;
    final corte = _cortePrueba = Completer<void>();
    ocupado = true;
    detenido = false;
    herramientaActiva = 'QuickJS en PC';
    avisar(false);
    var texto = '';
    try {
      final r = await ejecutar(corte.future);
      texto = '${r.passed ? "OK" : "FALLO"} · QuickJS en PC\n${r.output}';
    } catch (e) {
      texto = 'Prueba no completada · ${_texto(e)}';
    } finally {
      _cortePrueba = null;
      if (!_cerrado && repo == proyecto) {
        consola.add('› Prueba privada\n${detenido ? "Cancelada" : TerminalProyecto.limitar(texto)}');
        if (consola.length > 60) consola.removeRange(0, consola.length - 60);
        herramientaActiva = null;
        ocupado = false;
        avisar(false);
      }
    }
  }

  Future<void> terminal(String entrada) async {
    final proyecto = repo;
    final orden = entrada.trim();
    if (bloqueado || proyecto == null || orden.isEmpty) return;
    if (orden == 'clear') {
      consola.clear();
      historialTerminal.clear();
      avisar();
      return;
    }
    if (orden.length > 512 || orden.contains(RegExp(r'[\r\n\x00]'))) {
      consola.add('› Escribe una sola orden de hasta 512 caracteres.');
      avisar(false);
      return;
    }
    historialTerminal.remove(orden);
    historialTerminal.insert(0, orden);
    if (historialTerminal.length > 30) historialTerminal.removeLast();
    if (orden == 'test' && proyecto.canTest) return probar();
    ocupado = true;
    detenido = false;
    herramientaActiva = orden.split(' ').first;
    avisar(false);
    var salida = '';
    try {
      salida = orden == 'test' ? 'No hay pruebas ejecutables en este entorno.'
          : await TerminalProyecto.consultar(proyecto, orden);
    } catch (e) {
      salida = 'Error: ${_texto(e)}';
    } finally {
      if (!_cerrado && repo == proyecto) {
        consola.add('› $orden\n${detenido ? "Cancelado" : TerminalProyecto.limitar(salida)}');
        if (consola.length > 60) consola.removeRange(0, consola.length - 60);
        herramientaActiva = null;
        ocupado = false;
        avisar(false);
      }
    }
  }

  Future<void> probar() async {
    if (bloqueado || repo == null) return;
    final proyecto = repo!;
    herramientaActiva = 'test';
    ultimaPrueba = null;
    ocupado = true;
    detenido = false;
    verificado = false;
    avisar(false);
    final antes = _ediciones;
    try {
      var r = await proyecto.test();
      if (_cerrado || repo != proyecto) return;
      if (!detenido && r.passed && proyecto.puedeComprobar) {
        final c = await proyecto.comprobar();
        if (c != null && !c.passed) {
          r = (passed: false, output: 'Las pruebas pasan, pero el analizador da errores nuevos:\n${c.output}');
        }
      }
      if (_cerrado || repo != proyecto || antes != _ediciones) return;
      if (detenido) {
        _registro('PRUEBAS CANCELADAS');
        return;
      }
      ultimaPrueba = r;
      // Esas pruebas ya pasaban: repetirlas no resuelve la duda.
      duda = duda && r.passed;
      verificado = r.passed && !duda && !detenido;
      _registro('PRUEBAS ${r.passed && !detenido ? 'OK' : 'FALLIDAS'}\n${r.output}');
    } catch (e) {
      if (!_cerrado && repo == proyecto) {
        consola.add(detenido ? 'PRUEBAS CANCELADAS' : 'PRUEBAS FALLIDAS\n${_texto(e)}');
        anotar(TipoMensaje.error, consola.last);
      }
    } finally {
      if (repo == proyecto) {
        herramientaActiva = null;
        ocupado = false;
        avisar();
      }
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

  static String _lista(Foto f) =>
      [for (final e in f.entries) e.value == null ? '${e.key} (borrado)' : e.key].join(', ');

  /// Escribe los cambios en la carpeta del proyecto. La persona ya los revisó.
  Future<bool> guardar({bool sinVerificar = false}) async {
    if (bloqueado || !enDisco || !hayCambios) return false;
    if (!verificado && !sinVerificar) return false;
    ocupado = true;
    avisar(false);
    try {
      final comprobado = verificado;
      final (:ajenos, escrito: cambios) = await guardarCopia(repo!,
          comprobado: !sinVerificar && comprobado, alTraer: () {
        _deshacer.clear();
        _rehacer.clear();
      });
      if (ajenos.isNotEmpty) {
        mensajes.add(MensajeCode(TipoMensaje.aviso,
            'Habían cambiado en el proyecto y ya están al día: ${ajenos.join(', ')}.'));
      }
      guardados.addAll(cambios);
      _deshacer.clear();
      _rehacer.clear();
      verificado = duda = false;
      evidencia = const [];
      mensajes.add(MensajeCode(TipoMensaje.aviso,
          'Guardado en el proyecto: ${_lista(cambios)}.'));
      if (usarMemoria && comprobado) {
        await repo!.remember('${_objetivo ?? 'Edición manual'} · ${cambios.keys.join(', ')}');
        memoria = await repo!.recall();
      }
      return true;
    } catch (e) {
      verificado = duda = false;
      mensajes.add(MensajeCode(TipoMensaje.error, 'No se guardó. ${_texto(e)}'));
      return false;
    } finally {
      ocupado = false;
      avisar();
    }
  }

  /// Fragmentos de los documentos de la persona sobre [consulta], cada uno con
  /// su origen entre corchetes.
  static Future<String> buscarEnDocumentos(String consulta) async => [
        for (final c in await RagService.instance.retrieve(consulta, topK: 4))
          '[${c.documentName}]\n${c.content}'
      ].join('\n\n');

  /// Todo lo que se recuerda del proyecto, para que la persona lo vea.
  Future<String> verMemoria() async {
    final t = await repo!.leerMemoria();
    return t == null ? '' : MemoriaProyecto.leer(t).resumen;
  }

  Future<void> cambiarMemoria(bool v, {bool borrar = false}) async {
    usarMemoria = v;
    try {
      if (borrar) await repo!.forget();
      memoria = v ? await repo!.recall() : '';
    } catch (e) {
      anotar(TipoMensaje.error, 'Memoria local no disponible: ${_texto(e)}');
    }
    avisar();
  }

  // ─────────────────────────────── El agente ───────────────────────────────

  String? _objetivo;

  Medidor _medidor = Medidor();

  Future<String> _generar(String sistema, String entrada,
      {int? maxTokens, double? temperatura, String? gramatica, VariasRespuestas? varias}) async {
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
            maxTokens: maxTokens ?? ContextPolicy(n).salida,
            temperature: temperatura ?? modelos.ajustes.temperatura ?? 0,
            repeatPenalty: 1.0,
            gramatica: gramatica,
            varias: varias,
            usage: uso)));
    _tokens = stream;
    final out = StringBuffer();
    final reloj = Stopwatch()..start();
    var piezas = 0;
    var pintado = 0;
    parcial = '';
    ritmo = null;
    primerFragmentoMs = null;
    avisar(false);
    try {
      while (!detenido && await stream.moveNext()) {
        final ahora = reloj.elapsedMilliseconds;
        primerFragmentoMs ??= ahora;
        piezas++;
        final trozo = stream.current;
        out.write(trozo);
        if (out.length > 24000) throw StateError('Salida demasiado larga');
        // Cortar pararía también a las demás.
        if (varias == null && trozo.contains('}') && AccionModelo.finalCompleto(out.toString())) break;
        if (varias == null && piezas % 16 == 0 && AccionModelo.basta(out.toString())) break;
        if (piezas == 1 || ahora - pintado >= 350) {
          pintado = ahora;
          parcial = out.toString();
          final ms = ahora - primerFragmentoMs!;
          if (piezas > 4 && ms > 0) ritmo = (piezas - 1) * 1000 / ms;
          if (!_cerrado) progresoModelo.value++;
        }
      }
    } finally {
      reloj.stop();
      _tokens = null;
      await stream.cancel();
    }
    _medidor.anota(letras: prompt.length, tokens: uso.promptTokens, cortada: uso.truncated);
    final ms = reloj.elapsedMilliseconds - (primerFragmentoMs ?? 0);
    final cantidad = uso.completionTokens ?? piezas;
    if (!detenido && piezas > 8 && cantidad > 1 && ms > 0) {
      ritmo = (cantidad - 1) * 1000 / ms;
      await modelos.anotarNivel(NivelModelo.genera, tokensPorSegundo: ritmo);
    }
    return out.toString();
  }

  Future<String> _guiado(String s, String x, String g,
          {int? maxTokens, double? temperatura}) =>
      _generar(s, x, maxTokens: maxTokens, temperatura: temperatura, gramatica: g);

  Future<List<Respuesta>> _varios(String s, String x, List<double> temperaturas,
      {String? gramatica, int? maxTokens}) async {
    final v = VariasRespuestas(temperaturas);
    final una = await _generar(s, x,
        maxTokens: maxTokens, temperatura: temperaturas.first, gramatica: gramatica, varias: v);
    if (detenido) return const [];
    return v.respuestas.isNotEmpty ? v.respuestas : [(texto: una, cortada: _medidor.cortada)];
  }

  void detener() {
    detenido = true;
    _segundo.stop();
    repo?.cancel();
    _cancelarPrueba();
    _tokens?.cancel();
    avisar(false);
  }

  Future<void> continuar() async {
    final t = interrumpida;
    if (t != null) await enviar(t, reanudar: true);
  }

  /// Las últimas peticiones y lo que se respondió, de más antigua a más nueva.
  String get _conversacion {
    final out = <String>[];
    for (final m in mensajes) {
      if (m.tipo == TipoMensaje.persona) {
        out.add('Persona: ${ProjectTeam.clip(m.texto, 300)}');
      } else if (out.isNotEmpty && out.last.startsWith('Persona') &&
          (m.tipo == TipoMensaje.agente || m.tipo == TipoMensaje.aviso)) {
        out.add('Tú: ${ProjectTeam.clip(m.texto, 500)}');
      }
    }
    return (out.length > 4 ? out.sublist(out.length - 4) : out).join('\n');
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
    final hablado = _conversacion;
    final edicionesAntes = _ediciones;
    final revisar = segundaOpinion && modoReal == ModoCode.programar;
    final inicio = <String, String>{
      if (revisar) for (final n in proyecto.files.names) n: proyecto.files.contents(n),
    };
    ocupado = true;
    tareaEnCurso = true;
    proyecto.files.dePersona.clear();
    detenido = false;
    if (modoReal == ModoCode.programar) {
      ultimaPrueba = null;
      verificado = duda = false;
      evidencia = const [];
      _resultado = null;
      pedidos = const [];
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
    var externas = const <SesionMcp>[];
    try {
      if (!modelos.isModelReady(ModelId.general) &&
          modelos.getState(ModelId.general) != ModelState.downloaded &&
          !(modoReal == ModoCode.programar && TareaCode.sinModelo(proyecto, objetivo))) {
        throw StateError('Elige antes un modelo GGUF en «Mis modelos».');
      }
      final rag = RagService.instance;
      final codificar = rag.isOnnxActive ? rag.encodeCode : null;
      ResultadoTarea? equipo;
      if (paralelo && parallelAvailable && proyecto.canTest && modoReal == ModoCode.programar) {
        tareaEnCurso = false;
        actividadEquipo = 'Preparando dos contextos';
        avisar(false);
        equipo = await _enParalelo(objetivo, proyecto);
      }
      if (equipo == null && !detenido && !_cerrado) {
        tareaEnCurso = true;
        actividadEquipo = null;
        externas = await _abrirExternas(proyecto);
        _medidor = Medidor();
        final tarea = _tarea = TareaCode(proyecto, ContextPolicy(modelos.contextSize),
                _generar, _registro, () => detenido || _cerrado,
                alDelegar: (papel, n) {
                  actividadEquipo = switch (modoReal) {
                    ModoCode.preguntar => n == 1 ? 'Preparando respuesta…' : 'Revisando respuesta…',
                    ModoCode.planificar => 'Preparando plan…',
                    ModoCode.programar => '${papel.nombre} · turno $n',
                  };
                  avisar(false);
                },
                medidor: _medidor, guiado: _guiado, varios: _varios, indice: _indice, conMemoria: usarMemoria, encode: codificar, externas: externas,
                documentos: usarDocumentos ? buscarEnDocumentos : null,
                permiso: pedirPermiso == null ? null : (h, a) => pedirPermiso!(h, a))
          ..aFondo = aFondo
          ..alPasar = () {
            comprobando = true;
            avisar(false);
          };
        equipo = await tarea.ejecutar(objetivo, modoReal, conversacion: hablado, continua: reanudar);
      }
      final r = equipo ?? const ResultadoTarea(false, 'Cancelado');
      if (_cerrado) return;
      if (detenido) {
        mensajes.add(const MensajeCode(TipoMensaje.aviso,
            'Detenido. Los cambios hechos hasta ahora siguen en la copia; puedes continuar o deshacer.'));
        return;
      }
      terminada = true;
      if (revisar && modelos.isModelReady(ModelId.general)) {
        final archivos = proyecto.files;
        final cambios = <String, (String?, String)>{
          for (final n in archivos.modified)
            if (!archivos.dePersona.contains(n) && archivos.contents(n) != inicio[n])
              n: (inicio[n], archivos.contents(n)),
        };
        final revision = _ediciones;
        final informes = await Subagentes.revisar(
          evidencia: r.evidencia.join('\n'),
          objetivo: objetivo, cambios: cambios, contexto: ContextPolicy(modelos.contextSize),
          generar: _generar, cancelar: () => detenido || _cerrado || revision != _ediciones,
          alEmpezar: (rol) {
            actividadEquipo = '${rol.nombre} · solo lectura';
            parcial = '';
            avisar(false);
          },
        );
        if (_cerrado) return;
        if (revision != _ediciones || detenido) {
          _registro('Revisión descartada por edición o cancelación.');
        } else {
          for (final informe in informes) {
            _registro('Especialista · ${informe.autor.nombre}\n${informe.texto}');
          }
        }
      }
      if (modoReal == ModoCode.programar) {
        verificado = r.verificado;
        duda = r.duda;
        pedidos = r.pedidos;
        _resultado = r;
        evidencia = r.evidencia;
        if ((verificado || duda) && _ediciones != edicionesAntes) {
          // La persona ha escrito mientras tanto: lo probado era otra cosa.
          final n = _ediciones;
          final bien = proyecto.canTest && (await proyecto.test()).passed && n == _ediciones;
          verificado = verificado && bien;
          duda = duda && bien;
          evidencia = [
            ...r.evidencia,
            bien
                ? 'Has editado durante la tarea: las pruebas se han repetido con tus cambios y pasan.'
                : 'Has editado durante la tarea y las pruebas no pasan con tus cambios.',
          ];
        }
        if (r.verificado || r.duda) await modelos.anotarNivel(NivelModelo.resuelve);
        final hechos = [
          if (r.respuesta.isNotEmpty) r.respuesta,
          if (proyecto.files.conCambios) 'Archivos: ${_lista(proyecto.files.foto())}',
          ...evidencia,
        ].join('\n');
        mensajes.add(MensajeCode(
            verificado ? TipoMensaje.agente : TipoMensaje.aviso, hechos));
      } else {
        mensajes.add(MensajeCode(TipoMensaje.agente, r.respuesta));
      }
    } catch (e) {
      if (!_cerrado) {
        mensajes.add(MensajeCode(TipoMensaje.error,
            detenido ? 'Detenido.' : 'No se completó la tarea: ${_texto(e)}'));
      }
    } finally {
      actividadEquipo = null;
      comprobando = false;
      _tarea = null;
      modelos.uso.liberar(UsuarioModelo.code);
      if (terminada) interrumpida = null;
      if (repo == null) interrumpida = null;
      parcial = '';
      ocupado = false;
      tareaEnCurso = false;
      for (final x in externas) {
        unawaited(x.cerrar());
      }
      proyecto.files.dePersona.clear();
      _alCambiarVista();
      avisar();
    }
  }

  static const _sistemaHueco = 'Completas código en el punto marcado con <AQUI>. Responde solo con '
      'el texto que va en ese punto, en un bloque ```. No repitas lo que ya hay antes ni después, '
      'y no expliques nada.';

  /// Escribe en el cursor, junto a la persona. Devuelve el tramo insertado para
  /// que quede seleccionado y se pueda borrar de un toque.
  Future<(int, int)?> escribirAqui(String ruta, int cursor, {String instruccion = ''}) async {
    if (bloqueado || !(files?.names.contains(ruta) ?? false)) return null;
    if (!modelos.uso.ocupar(UsuarioModelo.code)) {
      anotar(TipoMensaje.error, modelos.uso.impedimento(null)!);
      return null;
    }
    ocupado = true;
    detenido = false;
    avisar(false);
    final texto = files!.contents(ruta);
    final n = cursor.clamp(0, texto.length);
    final cabe = ContextPolicy(modelos.contextSize).inputChars;
    final antes = texto.substring((n - cabe ~/ 2).clamp(0, n), n);
    final despues = texto.substring(n, (n + cabe ~/ 6).clamp(n, texto.length));
    var sale = '';
    try {
      sale = await _generar(_sistemaHueco,
          'Archivo $ruta:\n$antes<AQUI>$despues\n\n'
          '${instruccion.isEmpty ? 'Escribe lo que falta en <AQUI>.' : 'En <AQUI> debe ir: $instruccion'}',
          maxTokens: 320);
    } catch (e) {
      anotar(TipoMensaje.error, 'No se pudo escribir: ${_texto(e)}');
    } finally {
      modelos.uso.liberar(UsuarioModelo.code);
      parcial = '';
      ocupado = false;
      avisar(false);
    }
    if (detenido || repo == null || files!.contents(ruta) != texto) return null;
    final nuevo = limpiarHueco(AccionModelo.sinPensar(sale), antes, despues);
    if (nuevo.isEmpty) return null;
    _editando = null;
    return editar(ruta, texto.replaceRange(n, n, nuevo)) ? (n, n + nuevo.length) : null;
  }

  /// Quita el bloque y lo que el modelo repite de alrededor del hueco.
  static String limpiarHueco(String sale, String antes, String despues) {
    var t = AccionModelo.bloque(sale) ?? sale.replaceAll(RegExp(r'```\w*\n?'), '');
    t = t.replaceAll('<AQUI>', '');
    // Un modelo pequeño suele empezar por las últimas líneas que ha leído.
    final previas = antes.split('\n');
    for (var k = previas.length.clamp(0, 12); k > 0; k--) {
      final cola = previas.sublist(previas.length - k).join('\n');
      if (cola.trim().length > 2 && t.trimLeft().startsWith(cola.trimLeft())) {
        t = t.trimLeft().substring(cola.trimLeft().length);
        break;
      }
    }
    final siguientes = despues.trimLeft().split('\n');
    for (var k = siguientes.length.clamp(0, 12); k > 0; k--) {
      final cabeza = siguientes.take(k).join('\n').trimRight();
      if (cabeza.length > 2 && t.trimRight().endsWith(cabeza)) {
        t = t.trimRight();
        t = t.substring(0, t.length - cabeza.length);
        break;
      }
    }
    return t.trim().isEmpty ? '' : t.trimRight() + (despues.isEmpty ? '\n' : '');
  }

  // ─────────────────────── Herramientas externas (MCP) ────────────────────────

  List<ServidorMcp> servidores = const [];

  /// Pregunta a la persona. Sin pantalla que pregunte, no hay permiso.
  PermisoMcp? pedirPermiso;

  Future<void> cargarServidores() async {
    try {
      servidores = [
        for (final j in jsonDecode(await almacen.leer('mcp') ?? '[]') as List)
          if (ServidorMcp.fromJson(j) case final s?) s
      ];
    } catch (_) {}
  }

  Future<void> guardarServidores(List<ServidorMcp> s) async {
    servidores = s;
    await almacen.escribir('mcp', s.isEmpty ? null : jsonEncode(s));
    avisar(false);
  }

  Future<List<SesionMcp>> _abrirExternas(LocalRepo r) async {
    final out = <SesionMcp>[];
    if (!ClienteMcp.disponible || pedirPermiso == null) return out;
    for (final s in servidores.where((s) => s.activo)) {
      if (detenido) break;
      try {
        out.add(await ClienteMcp.abrir(r, s));
        anotar(TipoMensaje.paso, 'Herramientas · ${s.nombre}: ${out.last.herramientas.length}');
      } catch (e) {
        anotar(TipoMensaje.aviso, _texto(e));
      }
    }
    return out;
  }

  // ───────────────────────────── Vista previa ──────────────────────────────

  /// La app puede pintar páginas dentro (navegador y Android). Lo dice la
  /// pantalla, que es quien tiene el marco.
  bool conMarco = false;
  Ejecucion? ejecucion;
  Arranque? arranque;
  Map<String, String> _visto = const {};
  Timer? _relojVista;

  /// Qué se puede ver de este proyecto aquí, lo más probable primero.
  List<Arranque> get arranques {
    final r = repo;
    if (r == null) return const [];
    final paginas = VistaWeb.paginas(r, abierto: activo, conJs: !Lanzador.disponible);
    final programas = Lanzador.programas(r, abierto: activo);
    // Un servidor o un compilador del propio proyecto sabe mejor que nadie
    // cómo se ve; la página suelta va antes que un guion cualquiera.
    final propios = programas.where((a) => a.archivo == null).toList();
    return [...propios, ...paginas, ...programas.where((a) => a.archivo != null)];
  }

  List<String> get faltaParaVer =>
      repo == null ? const [] : Lanzador.faltan(repo!, abierto: activo);

  Future<void> ver(Arranque a) async {
    final r = repo;
    if (r == null || abriendo) return;
    await ejecucion?.detener();
    if (repo != r || _cerrado) return;
    arranque = a;
    ejecucion = null;
    _visto = {for (final n in r.files.names) n: r.files.contents(n)};
    avisar(false);
    try {
      final e = !a.pagina
          ? await Lanzador.lanzar(r, a)
          : conMarco
              ? PaginaEnMarco(a.archivo!, (x) => r.files.names.contains(x)
                  ? VistaWeb.empaquetar(r, x, nativo: !kIsWeb)
                  : '<!doctype html><meta charset="utf-8"><p>No existe $x')
              : await Lanzador.servir(r, a.archivo!);
      if (_cerrado || repo != r) {
        await e.detener();
        return;
      }
      ejecucion = e;
      avisar(false);
    } catch (e) {
      anotar(TipoMensaje.error, 'No se pudo ejecutar: ${_texto(e)}');
    }
  }

  /// Los cambios llegan solos a lo que se está viendo, al dejar de escribir.
  void _alCambiarVista() {
    if (ejecucion?.viva != true) return;
    _relojVista?.cancel();
    _relojVista = Timer(const Duration(milliseconds: 600), () {
      final e = ejecucion, f = files;
      if (e == null || !e.viva || f == null) return;
      final ahora = {for (final n in f.names) n: f.contents(n)};
      final cambios = <String, String?>{
        for (final x in ahora.entries)
          if (_visto[x.key] != x.value) x.key: x.value,
        for (final n in _visto.keys)
          if (!ahora.containsKey(n)) n: null
      };
      _visto = ahora;
      if (cambios.isNotEmpty) e.actualizar(cambios);
    });
  }

  /// Petición al agente con el error que ha dado la aplicación.
  String get tareaDelError {
    final t = ejecucion?.salida.trimRight() ?? '';
    final cola = t.length > 1200 ? t.substring(t.length - 1200) : t;
    return 'Al ejecutar ${arranque?.archivo == null ? 'la aplicación' : '@${arranque!.archivo}'} '
        'sale este error. Corrígelo.\n$cola';
  }

  // null devuelve el encargo al flujo completo, con memoria, documentos y permisos.
  Future<ResultadoTarea?> _enParalelo(String objetivo, LocalRepo proyecto) async {
    final ruta = modelos.activeLocator;
    final ram = modelos.deviceProfile?.totalRamMb;
    final necesaria = (modelos.fichaActiva?.memoriaMb(4096) ?? 0) * 2;
    if (ruta == null || objetivo.length > 1100 || (ram != null && necesaria > ram * .7)) {
      _registro('Se usará un solo contexto por los requisitos del modelo o del encargo.');
      return null;
    }
    final rutas = await _indice.rank(proyecto.files, objetivo, stopped: () => detenido);
    if (detenido || _cerrado) return null;
    if (rutas.toSet().where(proyecto.editable).take(2).length < 2) {
      _registro('Menos de dos archivos editables. El equipo trabajará en secuencia.');
      return null;
    }
    try {
      try {
        await _segundo.open(ruta, plantillaForzada ?? modelos.activeTemplate);
      } catch (_) {
        _registro('No se pudo abrir el segundo contexto. El equipo trabajará en secuencia.');
        return null;
      }
      if (detenido || _cerrado) return null;
      actividadEquipo = 'Dos agentes · reparación paralela';
      final pasa = await ParallelRepair(proyecto.files,
              [(s, i) => _generar(s, i), _segundo.generate], proyecto.test,
              proyecto.editable, () => detenido || _cerrado, _registro)
          .run(objetivo, rutas);
      return ResultadoTarea(false, pasa ? 'Reparación en paralelo.' : 'Sin verificación.',
          duda: pasa, evidencia: [
            if (pasa) 'Las pruebas del proyecto pasan. Falta comprobar el encargo completo.',
          ]);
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
    await almacen.escribir('revisables', r.revisables.isEmpty ? null : jsonEncode(r.revisables));
  }

  Future<void> guardarSesion() async {
    _reloj?.cancel();
    final r = repo;
    if (r == null) return;
    await almacen.escribir('sesion', _sesionJson(r));
  }

  String _sesionJson(LocalRepo r, {bool soloHablado = false}) => jsonEncode({
          'nombre': r.nombre,
          'raiz': raiz,
          if (!soloHablado) ...CopiaGuardada.de(r),
          'conflictos': conflictos,
          'abiertos': abiertos,
          'activo': activo,
          'mensajes': [
            for (final m in mensajes.length > 200 ? mensajes.sublist(mensajes.length - 200) : mensajes)
              m.toJson()
          ],
          'consola': _registroPersistente,
          'modo': modo.name,
          'usarMemoria': usarMemoria,
          'segundaOpinion': segundaOpinion,
          'borrador': borrador,
          'interrumpida': interrumpida,
          'verificado': verificado,
          'duda': duda,
          'evidencia': evidencia,
          'aFondo': aFondo,
        });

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
        final revisables = (jsonDecode(await almacen.leer('revisables') ?? '{}') as Map)
            .cast<String, String>();
        r = kIsWeb
            ? BrowserProject(base.cast<String, String>(), nombre: '${j['nombre']}', recursos: recursos,
                revisables: revisables)
            : MemoryRepo(base.cast<String, String>(), nombre: '${j['nombre']}', recursos: recursos,
                revisables: revisables);
      }
      if (repo != null || _cerrado) return false;
      _poner(r, carpeta);
      final puesta = CopiaGuardada.aplicar(r, j);
      conflictos
        ..addAll((j['conflictos'] as Map? ?? {}).cast<String, String>())
        ..addAll(puesta.conflictos);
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
      // Lo que se comprobó era otra cosa si el proyecto ha cambiado.
      final igual = conflictos.isEmpty && puesta.unidos.isEmpty && puesta.sinBorrar.isEmpty;
      if (puesta.sinBorrar.isNotEmpty) {
        mensajes.add(MensajeCode(TipoMensaje.aviso,
            'Han cambiado en el proyecto y ya no se borran: ${puesta.sinBorrar.join(', ')}.'));
      }
      verificado = j['verificado'] == true && igual;
      duda = j['duda'] == true && igual;
      evidencia = verificado || duda ? (j['evidencia'] as List? ?? []).cast<String>() : const [];
      if (puesta.unidos.isNotEmpty) {
        mensajes.add(MensajeCode(TipoMensaje.aviso,
            'Han cambiado también en el proyecto y se han unido con lo tuyo: ${puesta.unidos.join(', ')}. '
            'Vuelve a probar antes de guardar.'));
      }
      if (conflictos.isNotEmpty) {
        mensajes.add(MensajeCode(TipoMensaje.aviso,
            'Han cambiado en disco desde la última vez: ${conflictos.keys.join(', ')}. '
            'Tu copia no se ha aplicado: decide en Cambios.'));
      }
      segundaOpinion = j['segundaOpinion'] == true;
      aFondo = j['aFondo'] != false;
      if (j['usarMemoria'] == true) await cambiarMemoria(true);
      avisar();
      return true;
    } catch (e) {
      anotar(TipoMensaje.error, 'No se pudo recuperar la sesión anterior: ${_texto(e)}');
      return false;
    }
  }
}
