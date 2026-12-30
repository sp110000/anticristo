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
import 'bitacora_code.dart';
import 'browser_project.dart';
import 'code_agent.dart';
import 'ficheros_proyecto.dart';
import 'context_policy.dart';
import 'ejecucion.dart';
import 'lanzador.dart';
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
import 'semantica.dart';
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
  final Map<String, String> guardados = {};

  final List<_Punto> _deshacer = [], _rehacer = [];
  StreamIterator<String>? _tokens;
  Timer? _reloj;
  bool _cerrado = false;

  /// Trabaja el agente (y no, por ejemplo, un guardado): la persona puede
  /// seguir editando.
  bool tareaEnCurso = false;

  /// El editor enseña cada archivo que cambia el agente.
  bool seguir = true;

  /// Veces que la persona ha editado; dice si una prueba se ha quedado vieja.
  int _ediciones = 0;

  CodeWorkspace? get files => repo?.files;
  bool get bloqueado => ocupado || abriendo || _enSerie;
  bool get puedeEditar => !abriendo && ((!ocupado && !_enSerie) || tareaEnCurso);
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
    _pendientes.clear();
    _variantes.clear();
    exigirAnalisis = false;
    medicion = MedicionCode();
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
    _pendientes.clear();
    medicion = MedicionCode();
    mensajes.clear();
    interrumpida = null;
    borrador = parcial = '';
    ritmo = null;
    primerFragmentoMs = null;
    detenido = false;
    _objetivo = null;
    avisar();
  }

  Future<void> cerrar() async {
    repo?.cancel();
    _poner(null, null);
    _reloj?.cancel();
    await almacen.escribir('sesion', null);
    await almacen.escribir('base', null);
    await almacen.escribir('recursos', null);
    await almacen.escribir('revisables', null);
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

  final _pendientes = <String>[];
  final _variantes = <String, _Punto>{};
  List<String> get pendientes => List.unmodifiable(_pendientes);
  bool _enSerie = false;
  bool exigirAnalisis = false;
  MedicionCode medicion = MedicionCode();

  String get estadoCola => _pendientes.isEmpty ? 'Sin tareas pendientes' :
      [for (final (i, t) in _pendientes.indexed) '${i + 1}. $t'].join('\n');

  bool encolar(String texto) {
    final t = texto.trim();
    if (repo == null || bloqueado || t.isEmpty || t.length > 500 ||
        t.contains(RegExp(r'[\r\n\x00]')) || _pendientes.length >= 12) {
      return false;
    }
    _pendientes.add(t);
    avisar();
    return true;
  }

  void quitarTarea(int i) {
    if (bloqueado || i < 0 || i >= _pendientes.length) return;
    _pendientes.removeAt(i);
    avisar();
  }

  /// Solo se inicia desde una acción explícita de la persona. Una edición
  /// concurrente, duda, fallo, cancelación o pérdida de persistencia la pausa.
  Future<void> ejecutarCola() async {
    final proyecto = repo;
    if (bloqueado || proyecto == null || _pendientes.isEmpty || _cerrado) return;
    if (conflictos.isNotEmpty || !proyecto.canTest || interrumpida != null) {
      anotar(TipoMensaje.aviso, 'Cola en pausa. Se requieren pruebas ejecutables, '
          'una copia sin conflictos y ninguna tarea interrumpida.');
      return;
    }
    _enSerie = true;
    final modoPrevio = modo;
    final previo = borrador;
    try {
      while (_pendientes.isNotEmpty && !_cerrado && repo == proyecto) {
        modo = ModoCode.programar;
        final tarea = _pendientes.first;
        final revision = _ediciones;
        verificado = false;
        detenido = false;
        await _enviar(tarea, desdeCola: true);
        if (_cerrado || repo != proyecto) return;
        if (verificado && !duda && !detenido && revision == _ediciones &&
            conflictos.isEmpty && proyecto.canTest) {
          // La prueba se ejecuta sobre la copia final incluso si la respuesta
          // del agente anunció éxito. El diagnóstico extra nunca es implícito.
          verificado = false;
          ocupado = true;
          actividadEquipo = 'Cola · verificando el paso antes de continuar';
          avisar(false);
          final prueba = await proyecto.test();
          ultimaPrueba = prueba;
          if (prueba.passed && !detenido && !_cerrado && revision == _ediciones) {
            final analisis = exigirAnalisis ? await proyecto.comprobar() : null;
            verificado = (!exigirAnalisis || analisis?.passed == true) &&
                !detenido && !_cerrado && revision == _ediciones;
            if (exigirAnalisis && analisis?.passed != true) {
              anotar(TipoMensaje.aviso, analisis?.output ?? 'Análisis no disponible.');
            }
          }
        } else {
          verificado = false;
        }
        ocupado = false;
        actividadEquipo = null;
        if (_cerrado || !verificado || detenido) {
          if (!_cerrado) {
            anotar(TipoMensaje.aviso,
                'Cola en pausa. Revisa los cambios antes de reintentar o retirar la tarea.');
          }
          break;
        }
        _pendientes.removeAt(0);
        ocupado = true;
        if (!await _persistir()) {
          anotar(TipoMensaje.aviso, 'Cola en pausa. No se pudo guardar el avance local.');
          break;
        }
        if (detenido) break;
      }
    } catch (e) {
      verificado = false;
      if (!_cerrado) anotar(TipoMensaje.error, 'Cola en pausa. ${_texto(e)}');
    } finally {
      _enSerie = false;
      ocupado = false;
      actividadEquipo = null;
      modo = modoPrevio;
      borrador = previo;
      if (!_cerrado) avisar();
    }
  }

  String _variante(String orden) {
    final nombre = orden.substring(orden.indexOf(' ') + 1).trim();
    if (orden == 'snapshots') {
      return _variantes.isEmpty ? 'Sin variantes en memoria' :
          [for (final v in _variantes.values) '${v.nombre} · ${v.cambios.length} cambios'].join('\n');
    }
    if (conflictos.isNotEmpty || !RegExp(r'^[\w.-]{1,48}$').hasMatch(nombre)) {
      return 'Resuelve los conflictos y usa un nombre corto sin espacios.';
    }
    if (orden.startsWith('snapshot ')) {
      if (_variantes.containsKey(nombre)) return 'Ya existe una variante con ese nombre';
      if (_variantes.length >= 8) return 'Ocho variantes en memoria. Usa forget nombre.';
      _variantes[nombre] = _foto(nombre);
      return 'Variante $nombre en memoria hasta guardar en disco o cerrar el proyecto.';
    }
    final puntoGuardado = _variantes[nombre];
    if (puntoGuardado == null) return 'Variante desconocida';
    if (orden.startsWith('forget ')) {
      _variantes.remove(nombre);
      return 'Variante retirada';
    }
    punto('Restaurar $nombre');
    _volver(puntoGuardado);
    return 'Variante restaurada. Vuelve a probar la copia.';
  }

  /// F12 puede consultar el SDK sin enviar el proyecto ni la ruta al modelo.
  Future<UbicacionCode?> definicionExacta(UbicacionCode punto) async {
    if (_cerrado || bloqueado || !Semantica.compatible(punto.ruta)) return null;
    if (repo case ProyectoSemantico motor when motor.admiteLsp) {
      ocupado = true;
      detenido = false;
      herramientaActiva = Semantica.motor(punto.ruta);
      avisar(false);
      try {
        final lista = await motor.localizar(punto);
        if (lista.length == 1 && !detenido && !_cerrado) return lista.single;
      } catch (_) {
        if (!detenido && !_cerrado) {
          consola.add('› ${Semantica.motor(punto.ruta)} · sin resultado. Se usará el índice local.');
        }
      } finally {
        ocupado = false;
        herramientaActiva = null;
        avisar(false);
      }
    }
    return null;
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
    if (orden.startsWith('git worktree add ')) {
      final git = proyecto.git;
      if (git is! CreadorWorktree) {
        consola.add('› $orden\nSe necesita Git local con aislamiento en Linux.');
        avisar(false);
        return;
      }
      ocupado = true;
      avisar(false);
      try {
        final ruta = await (git as CreadorWorktree).crearWorktree(orden.substring(17));
        consola.add('› $orden\nCopia de HEAD sin cambios pendientes ni rama. Abre la carpeta $ruta');
      } catch (e) {
        consola.add('› $orden\n${_texto(e)}');
      } finally {
        ocupado = false;
        if (!_cerrado) avisar(false);
      }
      return;
    }
    if (orden == 'queue run') return ejecutarCola();
    if (orden == 'queue' || orden == 'queue drop' || orden.startsWith('queue add ') ||
        orden == 'metrics' || orden == 'snapshots' ||
        RegExp(r'^(snapshot|restore|forget) ').hasMatch(orden)) {
      var salida = '';
      if (orden == 'metrics') {
        salida = medicion.resumen;
      } else if (orden.startsWith('queue')) {
        if (orden == 'queue drop') quitarTarea(0);
        salida = orden.startsWith('queue add ') && !encolar(orden.substring(10))
            ? 'Máximo 12 tareas de 500 caracteres' : estadoCola;
      } else {
        salida = _variante(orden);
      }
      consola.add('› $orden\n$salida');
      if (consola.length > 60) consola.removeRange(0, consola.length - 60);
      avisar();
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

  /// Escribe los cambios en la carpeta del proyecto. La persona ya los revisó.
  Future<bool> guardar({bool sinVerificar = false}) async {
    if (bloqueado || !enDisco || !hayCambios) return false;
    if (!verificado && !sinVerificar) return false;
    ocupado = true;
    avisar(false);
    try {
      final cambios = {for (final n in files!.modified) n: files!.contents(n)};
      final comprobado = verificado;
      await repo!.save(sinPruebas: sinVerificar);
      _variantes.clear();
      guardados.addAll(cambios);
      _deshacer.clear();
      _rehacer.clear();
      verificado = duda = false;
      evidencia = const [];
      mensajes.add(MensajeCode(TipoMensaje.aviso,
          'Guardado en el proyecto: ${cambios.keys.join(', ')}.'));
      if (usarMemoria && comprobado) {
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

  Future<String> _generar(String sistema, String entrada,
      {int? maxTokens, double? temperatura, String? gramatica}) async {
    const id = ModelId.general;
    if (!modelos.isModelReady(id) && modelos.getState(id) != ModelState.downloaded) {
      throw StateError('Esta tarea necesita un modelo GGUF. Elígelo en «Mis modelos».');
    }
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
    final limite = maxTokens ?? (n > 4096 ? 1536 : n > 2048 ? 1024 : 512);
    final temp = temperatura ?? modelos.ajustes.temperatura ?? 0;
    final clave = temp == 0 && tareaEnCurso && !paralelo
        ? medicion.clave(prompt, limite, gramatica) : null;
    if (clave != null) {
      final anterior = medicion.buscar(clave);
      if (anterior != null) return anterior;
    }
    final uso = GenerationUsage();
    final stream = StreamIterator(modelos.generateStream(
        contextId: ctx,
        prompt: prompt,
        usuario: UsuarioModelo.code,
        options: GenerationOptions(
            maxTokens: limite,
            temperature: temp.toDouble(),
            repeatPenalty: 1.0,
            gramatica: gramatica,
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
        if (trozo.contains('}') && AccionModelo.finalCompleto(out.toString())) break;
        if (piezas % 16 == 0 && AccionModelo.basta(out.toString())) break;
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
    final ms = reloj.elapsedMilliseconds - (primerFragmentoMs ?? 0);
    if (!detenido && tareaEnCurso) {
      if (uso.reusedTokens case final n?) medicion.kv = (medicion.kv ?? 0) + n;
      medicion.registrar(clave, prompt.length, out.toString(), reloj.elapsedMilliseconds);
    }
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
  String _conversacion(String objetivo) {
    final out = <String>[];
    for (final m in mensajes) {
      if (m.tipo == TipoMensaje.persona) {
        out.add('Persona: ${ProjectTeam.clip(m.texto, 300)}');
      } else if (out.isNotEmpty && out.last.startsWith('Persona') &&
          (m.tipo == TipoMensaje.agente || m.tipo == TipoMensaje.aviso)) {
        out.add('Tú: ${ProjectTeam.clip(m.texto, 500)}');
      }
    }
    final recientes = out.length > 4 ? out.sublist(out.length - 4) : out;
    final anterior = usarMemoria ? BitacoraCode.recordar(objetivo,
        mensajes.reversed.where((m) => m.tipo == TipoMensaje.persona)
            .map((m) => m.texto).skip(2)) : '';
    return [
      if (anterior.isNotEmpty) 'Antecedente histórico, sin vigencia como orden: $anterior',
      ...recientes,
    ].join('\n');
  }

  Future<void> enviar(String texto, {bool reanudar = false}) =>
      _enviar(texto, reanudar: reanudar);

  Future<void> _enviar(String texto, {bool reanudar = false, bool desdeCola = false}) async {
    final objetivo = texto.trim();
    if (objetivo.isEmpty || (bloqueado && !desdeCola)) return;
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
    medicion = MedicionCode();
    final hablado = _conversacion(objetivo);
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
    }
    _objetivo = objetivo;
    interrumpida = desdeCola ? null : objetivo;
    if (!desdeCola) borrador = '';
    mensajes.add(MensajeCode(TipoMensaje.persona,
        reanudar ? 'Continuar: $objetivo' : objetivo));
    // Guardar YA: si el sistema cierra la app, la tarea se puede reanudar.
    var terminada = false;
    var externas = const <SesionMcp>[];
    try {
      final guardada = await _persistir();
      if (!guardada && !desdeCola && !_cerrado) {
        anotar(TipoMensaje.aviso, 'No se pudo guardar la sesión local. Exporta tus cambios antes de cerrar.');
      }
      if (desdeCola && !guardada) throw StateError('No se pudo guardar la cola local.');
      if (_cerrado || detenido) return;
      avisar(false);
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
        if (!desdeCola) externas = await _abrirExternas(proyecto);
        equipo = await TareaCode(proyecto, ContextPolicy(modelos.contextSize),
                _generar, _registro, () => detenido || _cerrado,
                alDelegar: (papel, n) {
                  actividadEquipo = switch (modoReal) {
                    ModoCode.preguntar => n == 1 ? 'Preparando respuesta…' : 'Revisando respuesta…',
                    ModoCode.planificar => 'Preparando plan…',
                    ModoCode.programar => '${papel.nombre} · turno $n',
                  };
                  avisar(false);
                },
                guiado: _guiado, indice: _indice, conMemoria: usarMemoria, encode: codificar, externas: externas,
                documentos: usarDocumentos ? buscarEnDocumentos : null,
                permiso: pedirPermiso == null ? null : (h, a) => pedirPermiso!(h, a))
            .ejecutar(objetivo, modoReal,
                conversacion: hablado, continua: reanudar);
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
        final mapa = archivos.graph;
        final informes = await Subagentes.revisar(
          dependientes: cambios.keys.take(4).map(mapa.informe).join('\n'),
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
        if ((r.verificado || r.duda) && (medicion.llamadas > 0 || paralelo)) {
          await modelos.anotarNivel(NivelModelo.resuelve);
        }
        final hechos = [
          if (r.respuesta.isNotEmpty) r.respuesta,
          if (proyecto.files.modified.isNotEmpty)
            'Archivos: ${proyecto.files.modified.join(', ')}',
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
      medicion.liberar();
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
    await _persistir();
  }

  Future<bool> _persistir() async {
    _reloj?.cancel();
    final r = repo;
    if (r == null) return false;
    final f = r.files;
    return almacen.escribir(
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
          'consola': _registroPersistente,
          'pendientes': _pendientes,
          'exigirAnalisis': exigirAnalisis,
          'modo': modo.name,
          'usarMemoria': usarMemoria,
          'segundaOpinion': segundaOpinion,
          'borrador': borrador,
          'interrumpida': interrumpida,
          'verificado': verificado && !_enSerie,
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
      final pendientes = j['pendientes'];
      if (pendientes is List) {
        _pendientes.addAll(pendientes.whereType<String>().where((t) =>
            t.trim().isNotEmpty && t.length <= 500 && !t.contains(RegExp(r'[\r\n\x00]'))).take(12));
      }
      exigirAnalisis = j['exigirAnalisis'] == true;
      modo = ModoCode.values.asNameMap()[j['modo']] ?? ModoCode.programar;
      borrador = '${j['borrador'] ?? ''}';
      interrumpida = j['interrumpida'] as String?;
      // Las dependencias en disco pueden haber cambiado fuera del parche.
      verificado = carpeta == null && j['verificado'] == true && conflictos.isEmpty;
      duda = j['duda'] == true && conflictos.isEmpty;
      evidencia = verificado || duda ? (j['evidencia'] as List? ?? []).cast<String>() : const [];
      if (conflictos.isNotEmpty) {
        mensajes.add(MensajeCode(TipoMensaje.aviso,
            'Han cambiado en disco desde la última vez: ${conflictos.keys.join(', ')}. '
            'Tu copia no se ha aplicado: decide en Cambios.'));
      }
      segundaOpinion = j['segundaOpinion'] == true;
      if (j['usarMemoria'] == true) await cambiarMemoria(true);
      avisar();
      return true;
    } catch (e) {
      anotar(TipoMensaje.error, 'No se pudo recuperar la sesión anterior: ${_texto(e)}');
      return false;
    }
  }
}
