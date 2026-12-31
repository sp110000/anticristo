// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/consola/consola.dart
//
// `intelligence-code` sin argumentos: una conversación con el proyecto. Es la
// misma [TareaCode] que la app; aquí solo están las órdenes y lo que se guarda.
// No toca `stdin` ni `stdout`: recibe líneas y devuelve texto, y así se prueba.

import 'dart:async';

import '../cambios.dart';
import '../code_agent.dart';
import '../copia_guardada.dart';
import '../ejemplo_persona.dart';
import '../guardado.dart';
import '../mcp.dart';
import '../memory_repo.dart';
import '../project_team.dart';
import '../repository.dart';
import '../tarea_code.dart';
import '../terminal_proyecto.dart';
import 'documentos_locales.dart';
import 'motor_local.dart';
import 'sesiones.dart';

class Consola {
  final LocalRepo repo;
  final SesionesConsola sesiones;
  final void Function(String) decir;

  /// Abre el modelo que se pida; se llama una vez, al primer encargo.
  final Future<MotorConsola> Function(String? modelo) abrir;
  final List<ServidorMcp> servidores;
  final bool conMemoria;

  Consola(this.repo, this.sesiones, this.decir, this.abrir,
      {this.servidores = const [], this.conMemoria = true, SesionConsola? sesion})
      : sesion = sesion ?? sesiones.nueva();

  SesionConsola sesion;
  MotorConsola? motor;
  TareaCode? _tarea;
  bool _parado = false;
  bool aFondo = true;
  ResultadoTarea? resultado;
  String _objetivo = '';
  final _deshacer = <(String, Foto)>[], _rehacer = <(String, Foto)>[];
  final _guardados = <String, String?>{};
  final _documentos = DocumentosLocales();
  final _indice = ProjectIndex();
  Completer<String?>? _pregunta;
  Future<bool>? _enMarcha;

  bool get trabajando => _enMarcha != null;

  static const ayuda = '''
Escribe lo que quieres que haga. Si acaba en «?», solo responde y no toca nada.

/plan <encargo>      prepara un plan sin cambiar archivos
/diff [ruta]         qué ha cambiado
/probar              ejecuta las pruebas          /comprobar   analizador o compilador
/ejemplo <f(1) da 2> resuelve lo que falta por comprobar con un ejemplo tuyo
/deshacer  /rehacer  el último encargo
/guardar [forzar]    escribe los cambios en tu proyecto (forzar: sin verificar)
/commit <mensaje>    confirma en Git lo guardado, sin subirlo
/rama <nombre>       crea una rama y cambia a ella
/permitir            deja cambiar los archivos protegidos que pidió y repite
/rapido  /afondo     solo las pruebas, o comprobar también el encargo
/basta               deja de comprobar y se queda con el cambio
/modelo [archivo]    qué modelo hay, o cambia a otro
/documento <ruta>    lee un documento o una carpeta y los tiene en cuenta
/sesiones [número]   conversaciones de este proyecto; con número, la abre
/nueva               empieza otra conversación con el proyecto como está en disco
/seguir              continúa el encargo interrumpido
/ls /read /search /refs /map /status /git   consultar el proyecto
/salir               la conversación y los cambios quedan guardados
Ctrl+C para el encargo en curso.''';

  /// Lo que hay que saber al abrir.
  void presentar() {
    repo.avisos.forEach(decir);
    decir('${repo.nombre} · ${repo.files.names.length} archivos · ${repo.suite}');
    final otras = sesiones.lista();
    if (sesion.dicho.isEmpty && otras.isNotEmpty) {
      final s = otras.first;
      decir('Última conversación: «${_corto(s.titulo)}»${s.pendientes > 0 ? ', con ${s.pendientes} archivo(s) sin guardar' : ''}'
          '${s.interrumpida != null ? ', interrumpida' : ''}. Para seguirla: /sesiones 1');
    }
    decir('Escribe un encargo, o /ayuda.');
  }

  static String _corto(String s) => ProjectTeam.clip(s.split('\n').first, 60);
  static String _error(Object e) => '$e'.replaceFirst(
      RegExp(r'^(Bad state|FormatException|Invalid argument\(s\)|Unsupported operation|Exception): '), '');

  /// Una línea de la persona. Devuelve `false` para salir.
  Future<bool> linea(String texto) async {
    final t = texto.trim();
    if (_pregunta case final p?) {
      _pregunta = null;
      p.complete(t);
      return true;
    }
    if (trabajando) {
      if (t == '/basta') {
        _tarea?.bastaDeComprobar();
        decir('Termino lo que estoy haciendo y me quedo con el cambio.');
      } else if (t.isNotEmpty) {
        decir('Estoy con un encargo. Ctrl+C lo para; /basta deja de comprobar.');
      }
      return true;
    }
    if (t.isEmpty) return true;
    final f = _enMarcha = _orden(t);
    try {
      return await f;
    } catch (e) {
      decir('Error: ${_error(e)}');
      return true;
    } finally {
      _enMarcha = null;
    }
  }

  /// Se acabó la entrada: quien no contesta no da permiso.
  void sinEntrada() {
    _pregunta?.complete(null);
    _pregunta = null;
  }

  /// `true` si había algo que parar.
  bool parar() {
    if (!trabajando) return false;
    _parado = true;
    sinEntrada();
    repo.cancel();
    motor?.parar();
    return true;
  }

  Future<void> cerrar() async {
    parar();
    try {
      await _enMarcha;
    } catch (_) {
      // Ya se ha dicho en [linea].
    }
    sesiones.guardar(sesion, repo);
    await motor?.cerrar();
    motor = null;
  }

  Future<bool> _si(String pregunta) async {
    decir('$pregunta (s/n)');
    final r = await (_pregunta = Completer<String?>()).future;
    return RegExp(r'^(s|si|sí|y|yes)$', caseSensitive: false).hasMatch(r ?? '');
  }

  Future<bool> _orden(String t) async {
    _parado = false;
    if (!t.startsWith('/')) {
      await _encargo(t, t.endsWith('?') ? ModoCode.preguntar : ModoCode.programar);
      return true;
    }
    final i = t.indexOf(RegExp(r'\s'));
    final verbo = (i < 0 ? t : t.substring(0, i)).substring(1).toLowerCase();
    final arg = i < 0 ? '' : t.substring(i).trim();
    switch (verbo) {
      case 'salir' || 'exit' || 'quit':
        return false;
      case 'ayuda' || 'help' || '?':
        decir(ayuda);
      case 'plan':
        arg.isEmpty ? decir('Uso: /plan <encargo>') : await _encargo(arg, ModoCode.planificar);
      case 'diff':
        decir(await TerminalProyecto.consultar(repo, 'diff $arg'.trim()));
      case 'probar' || 'test':
        await _probar();
      case 'comprobar' || 'check':
        decir(await TerminalProyecto.consultar(repo, 'check'));
      case 'ejemplo':
        await _ejemplo(arg);
      case 'deshacer' || 'undo':
        _volver(_deshacer, _rehacer, 'Deshecho');
      case 'rehacer' || 'redo':
        _volver(_rehacer, _deshacer, 'Rehecho');
      case 'guardar':
        await _guardar(arg == 'forzar');
      case 'commit':
        await _commit(arg);
      case 'rama':
        await _rama(arg);
      case 'permitir':
        final p = resultado?.pedidos ?? const [];
        if (p.isEmpty) {
          decir('El último encargo no pidió cambiar nada protegido.');
        } else {
          repo.files.autorizados.addAll(p);
          await _encargo(_objetivo, ModoCode.programar);
        }
      case 'rapido' || 'rápido':
        aFondo = false;
        decir('Rápido: paso las pruebas y termino. Nunca diré «verificado».');
      case 'afondo':
        aFondo = true;
        decir('A fondo: además compruebo que hace lo que pides.');
      case 'basta':
        decir('No estoy comprobando nada.');
      case 'modelo':
        if (arg.isNotEmpty) {
          await motor?.cerrar();
          motor = null;
          await _motor(arg);
        }
        decir('Modelo: ${motor?.nombre ?? 'se abre con el primer encargo'}');
      case 'documento' || 'documentos':
        if (arg.isNotEmpty) (await _documentos.anadir(arg)).forEach(decir);
        decir(_documentos.nombres.isEmpty ? 'Ningún documento.' : 'Documentos: ${_documentos.nombres.join(', ')}');
      case 'sesiones' || 'sesion':
        _sesiones(arg);
      case 'nueva':
        if (repo.files.conCambios && !await _si('Hay cambios sin guardar. Quedan en esta conversación. ¿Empezar otra?')) return true;
        sesiones.guardar(sesion, repo);
        _abrir(sesiones.nueva());
        decir('Conversación nueva.');
      case 'seguir' || 'resume':
        final x = sesion.interrumpida;
        x == null ? decir('No hay ningún encargo interrumpido.') : await _encargo(x, ModoCode.programar, continua: true);
      case 'ls' || 'read' || 'search' || 'refs' || 'map' || 'status' || 'git' || 'build':
        decir(await TerminalProyecto.consultar(repo, '$verbo $arg'.trim()));
      default:
        decir('No conozco /$verbo. Escribe /ayuda.');
    }
    return true;
  }

  Future<MotorConsola> _motor([String? cual]) async {
    if (motor case final m?) return m;
    decir('Abriendo el modelo…');
    return motor = await abrir(cual);
  }

  Future<void> _encargo(String objetivo, ModoCode modo, {bool continua = false}) async {
    if (modo == ModoCode.programar && !repo.puedeProbar && !MemoryRepo.sinEmpezar(repo.files)) {
      decir('Aquí no se pueden ejecutar las pruebas de este proyecto: el cambio quedará sin comprobar.');
    }
    final m = await _motor();
    if (_parado) return;
    final hablado = sesion.conversacion;
    if (sesion.titulo.isEmpty) sesion.titulo = _corto(objetivo);
    sesion.dicho.add((true, objetivo));
    _objetivo = objetivo;
    if (modo == ModoCode.programar) {
      if (!continua) _punto(objetivo);
      sesion.interrumpida = objetivo;
      resultado = null;
    }
    sesiones.guardar(sesion, repo);
    final externas = <SesionMcp>[];
    if (ClienteMcp.disponible) {
      for (final s in servidores.where((s) => s.activo)) {
        try {
          externas.add(await ClienteMcp.abrir(repo, s));
        } catch (e) {
          decir('${s.nombre}: ${_error(e)}');
        }
      }
    }
    try {
      final tarea = _tarea = TareaCode(repo, m.policy, m.generar, (t) {
        decir(t);
        if (modo == ModoCode.programar) sesiones.guardar(sesion, repo);
      }, () => _parado,
          conMemoria: conMemoria,
          medidor: m.medidor,
          guiado: m.guiado,
          varios: m.varios,
          indice: _indice,
          externas: externas,
          permiso: (h, a) => _si('¿Permitir ${h.id} con $a?'),
          documentos: _documentos.nombres.isEmpty ? null : _documentos.buscar)
        ..aFondo = aFondo
        ..alPasar = () => decir('Míralo con /diff al terminar, o escribe /basta para no esperar.');
      final r = await tarea.ejecutar(objetivo, modo, conversacion: hablado, continua: continua);
      if (_parado) {
        decir(modo == ModoCode.programar
            ? 'Parado. Lo hecho hasta ahora sigue en la copia: /seguir, /diff o /deshacer.'
            : 'Parado.');
        return;
      }
      sesion.dicho.add((false, r.respuesta));
      if (modo == ModoCode.programar) {
        sesion.interrumpida = null;
        resultado = r;
      }
      decir(resumen(r, modo));
    } finally {
      _tarea = null;
      for (final x in externas) {
        unawaited(x.cerrar());
      }
      sesiones.guardar(sesion, repo);
    }
  }

  String resumen(ResultadoTarea r, ModoCode modo) {
    if (modo != ModoCode.programar) return r.respuesta;
    final c = repo.cambios;
    return [
      if (r.respuesta.isNotEmpty) r.respuesta,
      ...r.evidencia,
      if (c.isNotEmpty) 'Cambios: ${c.map((x) => x.etiqueta).join(', ')}',
      r.verificado
          ? 'Verificado. /diff para verlo, /guardar para quedártelo.'
          : r.duda
              ? 'Las pruebas pasan, pero falta comprobar el encargo. /diff para verlo'
                  '${r.faltan.isEmpty ? '' : ', /ejemplo f(1) da 2 para comprobarlo'}, /guardar para quedártelo.'
              : c.isEmpty
                  ? 'Sin cambios.'
                  : 'Sin verificar. /diff para verlo, /deshacer para quitarlo.',
      if (r.pedidos.isNotEmpty) '/permitir deja cambiar ${r.pedidos.join(', ')} y repite.',
    ].join('\n');
  }

  void _punto(String nombre) {
    _deshacer.add((_corto(nombre), repo.files.foto()));
    if (_deshacer.length > 40) _deshacer.removeAt(0);
    _rehacer.clear();
  }

  void _volver(List<(String, Foto)> de, List<(String, Foto)> a, String que) {
    // Un encargo que no cambió nada no es un paso.
    while (de.isNotEmpty && mismaFoto(de.last.$2, repo.files.foto())) {
      de.removeLast();
    }
    if (de.isEmpty) return decir('No hay nada que ${que == 'Deshecho' ? 'deshacer' : 'rehacer'}.');
    final (nombre, foto) = de.removeLast();
    a.add((nombre, repo.files.foto()));
    repo.files.volver(foto, repo.original);
    resultado = null;
    sesiones.guardar(sesion, repo);
    decir('$que: $nombre');
  }

  Future<void> _probar() async {
    if (!repo.canTest) return decir('No hay pruebas que se puedan ejecutar aquí.');
    final r = await repo.test();
    decir('${r.output}\n${r.passed ? 'Las pruebas pasan.' : 'Las pruebas fallan.'}');
  }

  Future<void> _ejemplo(String texto) async {
    if (texto.isEmpty) return decir('Uso: /ejemplo total(3) da 12');
    final r = resultado;
    if (!repo.files.conCambios || r == null) return decir('Sirve para comprobar un encargo que ya esté hecho.');
    var cual = r.faltan.firstOrNull ?? '';
    if (r.faltan.length > 1) {
      decir('¿Qué comprueba?\n${[for (final (i, f) in r.faltan.indexed) '${i + 1}. $f'].join('\n')}');
      final n = int.tryParse(await (_pregunta = Completer<String?>()).future ?? '');
      if (n == null || n < 1 || n > r.faltan.length) return decir('Sin elegir.');
      cual = r.faltan[n - 1];
    }
    _punto('ejemplo $texto');
    final e = await EjemploPersona.probar(repo, texto);
    final nuevo = resultado = r.conEjemplo(cual, texto, e);
    decir([
      nuevo.evidencia.last,
      if (e.ejecutado) 'Se queda como prueba en ${e.ruta}.',
      if (e.ejecutado && !e.pasa) 'Si el ejemplo es correcto, pídeme: corrige el código para que $texto',
      if (nuevo.verificado && !r.verificado) 'Verificado. /guardar para quedártelo.'
      else if (nuevo.faltan.isNotEmpty) 'Falta por comprobar: ${nuevo.faltan.join('; ')}',
    ].join('\n'));
    sesiones.guardar(sesion, repo);
  }

  Future<void> _guardar(bool forzar) async {
    final cambios = repo.cambios;
    if (cambios.isEmpty) return decir('No hay cambios que guardar.');
    final r = resultado;
    final comprobado = repo.canTest && !forzar;
    if (!forzar && (r == null || !r.verificado && !r.duda)) {
      if (!repo.canTest) return decir('No se ha podido comprobar. Si lo has revisado: /guardar forzar');
      final t = await repo.test();
      if (!t.passed) return decir('${t.output}\nLas pruebas fallan. Para guardarlo igual: /guardar forzar');
    }
    final fuera = cambios.where((c) => c.tipo == TipoCambio.borrado).toList();
    if (fuera.isNotEmpty && !await _si('Se van a borrar de tu proyecto: ${fuera.map((c) => c.ruta).join(', ')}. ¿Seguir?')) {
      return decir('No se ha guardado nada.');
    }
    final (:ajenos, :escrito) = await guardarCopia(repo, comprobado: comprobado, alTraer: () {
      _deshacer.clear();
      _rehacer.clear();
    });
    if (ajenos.isNotEmpty) decir('Habían cambiado fuera y ya están al día: ${ajenos.join(', ')}');
    _guardados.addAll(escrito);
    _deshacer.clear();
    _rehacer.clear();
    resultado = null;
    sesiones.guardar(sesion, repo);
    decir('Guardado: ${cambios.map((c) => c.etiqueta).join(', ')}.'
        '${repo.git == null ? '' : ' Para confirmarlo en Git: /commit <mensaje>'}');
  }

  Future<void> _commit(String mensaje) async {
    final g = repo.git;
    if (g == null) return decir('Este proyecto no tiene Git, o aquí no se puede usar.');
    if (_guardados.isEmpty) return decir('Primero guarda: /guardar');
    if (mensaje.isEmpty) return decir('Uso: /commit <mensaje>');
    final h = await g.commit({..._guardados}, mensaje: mensaje);
    _guardados.clear();
    decir('Commit ${h.length > 10 ? h.substring(0, 10) : h}. Sin subir.');
  }

  Future<void> _rama(String nombre) async {
    final g = repo.git;
    if (g == null) return decir('Este proyecto no tiene Git, o aquí no se puede usar.');
    if (nombre.isNotEmpty) await g.crearRama(nombre);
    decir('Rama: ${await g.rama()}');
  }

  void _sesiones(String arg) {
    // Con la actual al día, la lista dice la verdad.
    sesiones.guardar(sesion, repo);
    final l = sesiones.lista();
    if (arg.isEmpty) {
      if (l.isEmpty) return decir('Todavía no hay conversaciones.');
      decir([
        for (final (i, s) in l.indexed)
          '${i + 1}. ${s.id == sesion.id ? '(esta) ' : ''}${_corto(s.titulo)} · ${s.fecha.toString().substring(0, 16)}'
              '${s.pendientes > 0 ? ' · ${s.pendientes} sin guardar' : ''}${s.interrumpida != null ? ' · interrumpida' : ''}'
      ].join('\n'));
      return;
    }
    final n = int.tryParse(arg);
    if (n == null || n < 1 || n > l.length) return decir('Elige un número de /sesiones.');
    if (l[n - 1].id == sesion.id) return decir('Ya estás en ella.');
    _abrir(l[n - 1]);
    for (final (yo, t) in sesion.dicho.length > 6 ? sesion.dicho.sublist(sesion.dicho.length - 6) : sesion.dicho) {
      decir('${yo ? '› ' : ''}$t');
    }
    if (repo.files.conCambios) decir('Sin guardar: ${repo.cambios.map((c) => c.etiqueta).join(', ')}');
    if (sesion.interrumpida != null) decir('Interrumpida: /seguir para continuar.');
  }

  /// Deja el proyecto como en disco y pone encima la copia de [s].
  void _abrir(SesionConsola s) {
    repo.files.volver(const {}, repo.original);
    repo.files.porRevisar.clear();
    for (final c in [_deshacer, _rehacer]) {
      c.clear();
    }
    _guardados.clear();
    resultado = null;
    sesion = s;
    final (:conflictos, :unidos, :sinBorrar) = CopiaGuardada.aplicar(repo, s.copia);
    if (sinBorrar.isNotEmpty) decir('Han cambiado en el proyecto y ya no se borran: ${sinBorrar.join(', ')}.');
    if (unidos.isNotEmpty) decir('Han cambiado también en el proyecto y se han unido: ${unidos.join(', ')}.');
    if (conflictos.isNotEmpty) {
      // Se sigue en otra: guardar encima perdería lo que no se ha recuperado.
      sesion = SesionConsola(sesiones.nueva().id,
          titulo: s.titulo, interrumpida: s.interrumpida, dicho: [...s.dicho]);
      decir('Han cambiado en el proyecto y no se recuperan: ${conflictos.keys.join(', ')}. '
          'La conversación anterior se conserva entera.');
    }
  }

  /// Abre la conversación más reciente que se quedó a medias; para `resume`.
  bool abrirInterrumpida() {
    final s = sesiones.lista().where((s) => s.interrumpida != null).firstOrNull;
    if (s != null) _abrir(s);
    return s != null;
  }
}
