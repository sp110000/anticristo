// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/aislamiento_windows.dart
//
// Pruebas del proyecto en Windows dentro de un AppContainer sin capacidades:
// sin red y sin acceso a los archivos de la persona, solo a la copia desechable.
// Un Job Object limita memoria y procesos y los cierra todos al terminar.

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

typedef _P = Pointer<Void>;

class AislamientoWindows {
  static final bool disponible = Platform.isWindows && sizeOf<IntPtr>() == 8;

  /// Solo programas instalados para todo el equipo: Windows deja que un
  /// AppContainer lea «Archivos de programa», pero no la carpeta de la persona,
  /// y cambiar esos permisos no nos toca.
  static String? _buscar(List<String> rutas) {
    if (!disponible) return null;
    final raiz = Platform.environment['ProgramFiles'];
    if (raiz == null) return null;
    for (final r in rutas) {
      final f = File(p.join(raiz, r));
      if (f.existsSync()) return f.path;
    }
    return null;
  }

  static final String? node = _buscar([r'nodejs\node.exe']);

  /// Al resolver enlaces, Node consulta la raíz `C:\`, que el aislamiento veda.
  static List<String> ordenNode(List<String> args) =>
      [node!, '--preserve-symlinks', '--preserve-symlinks-main', ...args];

  /// `node --test` abre tuberías, y en un AppContainer no puede: los archivos de pruebas
  /// se cargan uno a uno en el mismo proceso.
  static List<String> pruebasNode(Iterable<String> archivos) => [
        '--test-reporter=tap', '-e',
        "(async()=>{for(const f of process.argv.slice(1))await import(require('url').pathToFileURL(f).href)})()"
            ".catch(e=>{console.error(e);process.exitCode=1})",
        ...archivos,
      ];

  /// Node resuelve rutas consultando cada carpeta desde `C:\`: donde el aislamiento lo
  /// impide, vale la ruta tal cual. Un archivo que no existe sigue fallando.
  /// Y al abrir otro programa pide una tubería: el aislamiento la niega y Node reintenta sin fin.
  static const _rutas = '''
const fs = require('fs'), path = require('path');
const nativa = fs.realpathSync.native;
const real = (p, o) => {
  try { return nativa(p, o); } catch (e) { fs.statSync(p); return path.resolve(String(p)); }
};
const aviso = (p, o, cb) => {
  let v, e = null;
  try { v = real(p); } catch (x) { e = x; }
  process.nextTick(cb ?? o, e, v);
};
fs.realpathSync = Object.assign(real, { native: real });
fs.realpath = Object.assign(aviso, { native: aviso });
fs.promises.realpath = async (p) => real(p);
// Jest 30 busca los módulos con un programa propio que hace la misma consulta. Si aun así
// no encuentra uno, lo busca Node.
const carga = require('module')._load;
require('module')._load = function (n, ...r) {
  const m = carga.call(this, n, ...r);
  if (n === 'unrs-resolver' && !m.sinEnlaces) {
    m.sinEnlaces = true;
    const R = m.ResolverFactory, copia = R.prototype.cloneWithOptions, busca = R.prototype.sync;
    R.prototype.sync = function (desde, que) {
      const r = busca.call(this, desde, que);
      if (r.path) return r;
      const node = require('module').createRequire(desde + '/x.js');
      for (const e of ['', '.ts', '.tsx', '.jsx', '.mjs', '.cjs']) {
        try {
          const path = node.resolve(que + e);
          if (require('path').isAbsolute(path)) return { path };
        } catch {}
      }
      return r;
    };
    R.prototype.cloneWithOptions = function (o) { return copia.call(this, { ...o, symlinks: false }); };
    m.ResolverFactory = new Proxy(R, { construct: (c, [o]) => new c({ ...o, symlinks: false }) });
  }
  return m;
};
const cp = require('child_process');
const niega = () => {
  throw Object.assign(new Error('En Windows, las pruebas aisladas no pueden abrir otros programas.'), { code: 'EACCES' });
};
cp.ChildProcess.prototype.spawn = niega;
for (const n of ['spawnSync', 'execSync', 'execFileSync']) cp[n] = niega;
require('module').syncBuiltinESMExports();
''';

  /// Orden para un programa de [modulos], la copia que hizo [copiarModulos].
  static List<String> ordenModulo(String modulos, String programa, List<String> args) =>
      ordenNode(['-r', p.join(modulos, '.anticristo.cjs'), p.joinAll([modulos, ...programa.split('/')]), ...args]);

  /// Deja en [destino] una copia de `node_modules` que las pruebas pueden leer y no cambiar.
  /// La de la persona conserva sus permisos. Solo se repite tras otro `npm install`.
  static Future<void> copiarModulos(String origen, String destino) async {
    final marca = File('$destino.copiada');
    var clave = '';
    for (final n in ['.package-lock.json', '.yarn-integrity']) {
      final f = File(p.join(origen, n));
      if (f.existsSync()) clave += '$n ${f.lengthSync()} ${f.lastModifiedSync().microsecondsSinceEpoch}\n';
    }
    final rutas = File(p.join(destino, '.anticristo.cjs'));
    if (clave.isNotEmpty && marca.existsSync() && marca.readAsStringSync() == clave) {
      return rutas.writeAsStringSync(_rutas);
    }
    if (marca.existsSync()) marca.deleteSync();
    await Directory(destino).create(recursive: true);
    using(_identidad);
    final permisos = await Process.run('icacls', [destino, '/grant', '*$_sidLegible:(OI)(CI)RX', '/Q']);
    // /XJ: sin seguir enlaces a otras carpetas de la persona.
    final copia = await Process.run('robocopy', [origen, destino, '/MIR', '/XJ', '/MT:8', '/R:1', '/W:1',
        '/NFL', '/NDL', '/NJH', '/NJS', '/NP']);
    if (permisos.exitCode != 0 || copia.exitCode >= 8) {
      throw StateError('No se pudo preparar node_modules: ${permisos.stderr}${copia.stdout}');
    }
    rutas.writeAsStringSync(_rutas);
    marca.writeAsStringSync(clave);
  }

  static final String? go = _buscar([r'Go\bin\go.exe']);

  static final String? python = _buscar([
    for (var v = 20; v >= 9; v--) 'Python3$v\\python.exe',
  ]);

  static final _k = DynamicLibrary.open('kernel32.dll');
  static final _u = DynamicLibrary.open('userenv.dll');
  static final _a = DynamicLibrary.open('advapi32.dll');

  static final _crearPerfil = _u.lookupFunction<
      Int32 Function(Pointer<Utf16>, Pointer<Utf16>, Pointer<Utf16>, _P, Uint32, Pointer<_P>),
      int Function(Pointer<Utf16>, Pointer<Utf16>, Pointer<Utf16>, _P, int, Pointer<_P>)>('CreateAppContainerProfile');
  static final _derivar = _u.lookupFunction<Int32 Function(Pointer<Utf16>, Pointer<_P>),
      int Function(Pointer<Utf16>, Pointer<_P>)>('DeriveAppContainerSidFromAppContainerName');
  static final _sidTexto = _a.lookupFunction<Int32 Function(_P, Pointer<Pointer<Utf16>>),
      int Function(_P, Pointer<Pointer<Utf16>>)>('ConvertSidToStringSidW');
  static final _abrir = _k.lookupFunction<
      IntPtr Function(Pointer<Utf16>, Uint32, Uint32, _P, Uint32, Uint32, IntPtr),
      int Function(Pointer<Utf16>, int, int, _P, int, int, int)>('CreateFileW');
  static final _cerrar = _k.lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
  static final _crearTrabajo = _k.lookupFunction<IntPtr Function(_P, Pointer<Utf16>),
      int Function(_P, Pointer<Utf16>)>('CreateJobObjectW');
  static final _limitar = _k.lookupFunction<Int32 Function(IntPtr, Int32, _P, Uint32),
      int Function(int, int, _P, int)>('SetInformationJobObject');
  static final _asignar = _k.lookupFunction<Int32 Function(IntPtr, IntPtr),
      int Function(int, int)>('AssignProcessToJobObject');
  static final _iniLista = _k.lookupFunction<Int32 Function(_P, Uint32, Uint32, Pointer<IntPtr>),
      int Function(_P, int, int, Pointer<IntPtr>)>('InitializeProcThreadAttributeList');
  static final _atributo = _k.lookupFunction<
      Int32 Function(_P, Uint32, IntPtr, _P, IntPtr, _P, _P),
      int Function(_P, int, int, _P, int, _P, _P)>('UpdateProcThreadAttribute');
  static final _crearProceso = _k.lookupFunction<
      Int32 Function(Pointer<Utf16>, Pointer<Utf16>, _P, _P, Int32, Uint32, _P, Pointer<Utf16>, _P, _P),
      int Function(Pointer<Utf16>, Pointer<Utf16>, _P, _P, int, int, _P, Pointer<Utf16>, _P, _P)>('CreateProcessW');
  static final _reanudar = _k.lookupFunction<Uint32 Function(IntPtr), int Function(int)>('ResumeThread');
  static final _terminar = _k.lookupFunction<Int32 Function(IntPtr, Uint32), int Function(int, int)>('TerminateProcess');
  static final _esperar = _k.lookupFunction<Uint32 Function(IntPtr, Uint32), int Function(int, int)>('WaitForSingleObject');
  static final _codigo = _k.lookupFunction<Int32 Function(IntPtr, Pointer<Uint32>),
      int Function(int, Pointer<Uint32>)>('GetExitCodeProcess');
  static final _error = _k.lookupFunction<Uint32 Function(), int Function()>('GetLastError');

  static _P? _sid;
  static late String _sidLegible;

  static _P _identidad(Arena m) {
    if (_sid case final s?) return s;
    final nombre = 'Anticristo.Code.Pruebas'.toNativeUtf16(allocator: m);
    final out = m<_P>();
    final r = _crearPerfil(nombre, nombre, nombre, nullptr, 0, out);
    // 0x800700B7: el perfil ya existe de otra vez.
    if (r != 0 && _derivar(nombre, out) != 0) {
      throw StateError('Windows no permite crear el aislamiento (0x${(r & 0xffffffff).toRadixString(16)})');
    }
    final t = m<Pointer<Utf16>>();
    if (_sidTexto(out.value, t) == 0) throw StateError('Identidad de aislamiento no válida');
    _sidLegible = t.value.toDartString();
    return _sid = out.value;
  }

  /// Comillas de la línea de órdenes de Windows (reglas de CommandLineToArgvW).
  static String linea(List<String> args) => args.map((a) {
        if (a.isNotEmpty && !a.contains(RegExp(r'[\s"]'))) return a;
        final b = a
            .replaceAllMapped(RegExp(r'(\\*)"'), (m) => '${m[1]}${m[1]}\\"')
            .replaceAllMapped(RegExp(r'(\\+)$'), (m) => '${m[1]}${m[1]}');
        return '"$b"';
      }).join(' ');

  /// `go test ./...`. Dentro de un AppContainer Go no puede abrir `NUL` y no arranca, así
  /// que compila fuera: sin cgo ni red, compilar Go no ejecuta nada del proyecto. Las
  /// pruebas ya compiladas sí van aisladas.
  static Future<({int codigo, String salida})> probarGo(String dir, Map<String, String> variables,
      {required bool Function() cancelado}) async {
    final compiladas = await Directory(p.join(dir, '.tmp-anticristo', 'pruebas')).create(recursive: true);
    final fin = DateTime.now().add(const Duration(minutes: 7));
    Future<({int codigo, String salida})> compila(List<String> args) async {
      final proc = await Process.start(go!, args,
          workingDirectory: dir,
          includeParentEnvironment: false,
          environment: {
            for (final v in ['SystemRoot', 'USERPROFILE', 'LOCALAPPDATA', 'APPDATA'])
              if (Platform.environment[v] case final x?) v: x,
            'PATH': p.dirname(go!),
            'TEMP': compiladas.path,
            'TMP': compiladas.path,
            ...variables,
          });
      final vigia = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (cancelado() || DateTime.now().isAfter(fin)) proc.kill();
      });
      try {
        unawaited(proc.stdin.close());
        final partes = await Future.wait([proc.stdout, proc.stderr].map((s) =>
            s.transform(const Utf8Decoder(allowMalformed: true)).join()));
        final codigo = await proc.exitCode;
        if (cancelado() || DateTime.now().isAfter(fin)) throw StateError('Cancelado o tiempo agotado');
        return (codigo: codigo, salida: partes.join().replaceAll('\r\n', '\n'));
      } finally {
        vigia.cancel();
      }
    }

    final paquetes = await compila(['list', '-f',
        '{{if or .TestGoFiles .XTestGoFiles}}{{.ImportPath}}|{{.Dir}}{{end}}', './...']);
    if (paquetes.codigo != 0) return paquetes;
    var codigo = 0;
    final salida = StringBuffer();
    for (final (i, l) in LineSplitter.split(paquetes.salida).where((l) => l.contains('|')).indexed) {
      final [nombre, carpeta] = l.split('|');
      final exe = p.join(compiladas.path, '$i.exe');
      var r = await compila(['test', '-c', '-o', exe, nombre]);
      if (r.codigo == 0) {
        r = await ejecutar(dir, [exe], cancelado: cancelado, desde: carpeta,
            maximo: fin.difference(DateTime.now()));
      }
      salida.write('${r.salida}\n${r.codigo == 0 ? 'ok' : 'FAIL'}\t$nombre\n');
      if (r.codigo != 0) codigo = 1;
    }
    return (codigo: codigo, salida: '$salida');
  }

  /// Ejecuta [comando] en la copia [dir], desde su carpeta [desde]. [cancelado] se consulta a
  /// menudo.
  static Future<({int codigo, String salida})> ejecutar(String dir, List<String> comando,
      {required bool Function() cancelado,
      Duration maximo = const Duration(seconds: 40),
      int memoria = 2 << 30,
      Map<String, String> variables = const {},
      String? desde}) async {
    final registro = await Directory.systemTemp.createTemp('anticristo-salida-');
    final salida = File(p.join(registro.path, 'salida.txt'));
    final m = Arena();
    var trabajo = 0;
    final abiertos = <int>[];
    try {
      final sid = _identidad(m);
      final tmp = await Directory(p.join(dir, '.tmp-anticristo')).create();
      final permisos = await Process.run('icacls', [dir, '/grant', '*$_sidLegible:(OI)(CI)M', '/T', '/Q']);
      if (permisos.exitCode != 0) throw StateError('No se pudo preparar la copia: ${permisos.stderr}');

      // SECURITY_ATTRIBUTES con herencia: solo estos dos ficheros pasan al hijo.
      final sa = m<Uint8>(24);
      for (var i = 0; i < 24; i++) {
        sa[i] = 0;
      }
      sa.cast<Uint32>().value = 24;
      (sa + 16).cast<Int32>().value = 1;
      int abre(String ruta, int acceso, int modo) {
        final h = _abrir(ruta.toNativeUtf16(allocator: m), acceso, 7, sa.cast(), modo, 0x80, 0);
        if (h == -1) throw StateError('No se pudo abrir $ruta (${_error()})');
        abiertos.add(h);
        return h;
      }

      final nulo = abre('NUL', 0x80000000, 3);
      final log = abre(salida.path, 0x40000000, 2);

      trabajo = _crearTrabajo(nullptr, nullptr);
      final lim = m<Uint8>(144);
      for (var i = 0; i < 144; i++) {
        lim[i] = 0;
      }
      // KILL_ON_JOB_CLOSE | JOB_MEMORY | ACTIVE_PROCESS
      (lim + 16).cast<Uint32>().value = 0x2000 | 0x200 | 0x8;
      (lim + 40).cast<Uint32>().value = 64;
      (lim + 120).cast<Uint64>().value = memoria;
      if (trabajo == 0 || _limitar(trabajo, 9, lim.cast(), 144) == 0) {
        throw StateError('No se pudieron fijar los límites (${_error()})');
      }
      // Sin portapapeles, sin escritorio y sin cerrar la sesión.
      final ui = m<Uint32>()..value = 0xff;
      _limitar(trabajo, 4, ui.cast(), 4);

      final cab = m<Uint8>(24);
      for (var i = 0; i < 24; i++) {
        cab[i] = 0;
      }
      cab.cast<IntPtr>().value = sid.address;
      final tam = m<IntPtr>();
      _iniLista(nullptr, 2, 0, tam);
      final lista = m<Uint8>(tam.value).cast<Void>();
      final heredan = m<IntPtr>(2);
      heredan[0] = nulo;
      heredan[1] = log;
      if (_iniLista(lista, 2, 0, tam) == 0 ||
          _atributo(lista, 0, 0x20009, cab.cast(), 24, nullptr, nullptr) == 0 ||
          _atributo(lista, 0, 0x20002, heredan.cast(), 16, nullptr, nullptr) == 0) {
        throw StateError('No se pudo preparar el aislamiento (${_error()})');
      }

      final si = m<Uint8>(112);
      for (var i = 0; i < 112; i++) {
        si[i] = 0;
      }
      si.cast<Uint32>().value = 112;
      (si + 60).cast<Uint32>().value = 0x100; // STARTF_USESTDHANDLES
      (si + 80).cast<IntPtr>().value = nulo;
      (si + 88).cast<IntPtr>().value = log;
      (si + 96).cast<IntPtr>().value = log;
      (si + 104).cast<IntPtr>().value = lista.address;

      final raiz = Platform.environment['SystemRoot'] ?? r'C:\Windows';
      final entorno = {
        // Windows la exige para crear un AppContainer (si no, error 203) y la
        // cambia por la carpeta propia del aislamiento.
        'LOCALAPPDATA': Platform.environment['LOCALAPPDATA'] ?? tmp.path,
        'PATH': '${p.dirname(comando.first)};$raiz\\System32',
        'PYTHONIOENCODING': 'utf-8',
        'SystemRoot': raiz,
        'TEMP': tmp.path,
        'TMP': tmp.path,
        'USERPROFILE': tmp.path,
        ...variables,
      };
      final unidades = [
        for (final e in entorno.entries) ...['${e.key}=${e.value}'.codeUnits, [0]],
        [0],
      ].expand((x) => x).toList();
      final env = m<Uint16>(unidades.length);
      for (var i = 0; i < unidades.length; i++) {
        env[i] = unidades[i];
      }

      final pi = m<Uint8>(24);
      // SUSPENDED | UNICODE_ENVIRONMENT | EXTENDED_STARTUPINFO | NO_WINDOW
      if (_crearProceso(comando.first.toNativeUtf16(allocator: m), linea(comando).toNativeUtf16(allocator: m),
              nullptr, nullptr, 1, 0x4 | 0x400 | 0x80000 | 0x08000000, env.cast(),
              (desde ?? dir).toNativeUtf16(allocator: m), si.cast(), pi.cast()) == 0) {
        throw StateError('No se pudo ejecutar ${p.basename(comando.first)} aislado (${_error()})');
      }
      final proceso = pi.cast<IntPtr>().value, hilo = (pi + 8).cast<IntPtr>().value;
      abiertos.addAll([proceso, hilo]);
      // Suspendido hasta tener los límites puestos: si no se pueden, no corre.
      if (_asignar(trabajo, proceso) == 0) {
        _terminar(proceso, 1);
        throw StateError('No se pudieron aplicar los límites (${_error()})');
      }
      _reanudar(hilo);

      final reloj = Stopwatch()..start();
      while (_esperar(proceso, 0) != 0) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        if (cancelado() || reloj.elapsed > maximo || await salida.length() > 8000000) {
          throw StateError('Cancelado o tiempo agotado');
        }
      }
      final c = m<Uint32>();
      _codigo(proceso, c);
      return (codigo: c.value, salida: utf8.decode(await salida.readAsBytes(), allowMalformed: true).replaceAll('\r\n', '\n'));
    } finally {
      if (trabajo != 0) _cerrar(trabajo); // cierra también a los hijos
      abiertos.forEach(_cerrar);
      m.releaseAll();
      for (var i = 0; i < 20; i++) {
        try {
          await registro.delete(recursive: true);
          break;
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }
    }
  }
}
