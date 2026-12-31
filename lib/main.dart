// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/main.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'widgets/movimiento.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:logging/logging.dart';
import 'package:provider/provider.dart';

import 'app_colors.dart';
import 'widgets/marca_autor.dart';
import 'app_state.dart';

import 'widgets/logo_intelligence.dart';
import 'services/tema_app.dart';
import 'legal/licencias_terceros.dart';
import 'services/internet/busqueda_internet.dart';
import 'services/database_service.dart';
import 'services/diagnostico/diagnostico_navegador.dart';
import 'services/diagnostics.dart';
import 'services/generation_trace.dart';
import 'services/model_manager.dart';
import 'services/platform/trabajo_en_curso.dart';
import 'screens/conversations_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/code_screen.dart';
import 'services/code/estudio.dart';
import 'screens/knowledge_screen.dart';
import 'screens/settings_screen.dart';

void main() {
  // Toda la app corre dentro de una zona protegida para capturar CUALQUIER
  // error asíncrono no controlado (que antes moría en silencio).
  runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();

    // Enrutar los logs del paquete `logging` a la consola (logcat / `flutter logs`).
    // Sin esto, todos los `Logger(...)` del proyecto se descartaban en silencio.
    _setupLogging();
    _setupCrashHandlers();
    registrarLicenciasTerceros();
    logMemory('startup');
    WidgetsBinding.instance.addObserver(_DiagnosticsObserver());
    TrabajoEnCurso.instance.vigilar(ModelManager.instance);

    // Inicializar el sistema de internacionalización de fechas
    await initializeDateFormatting();

    await TemaApp.instance.init();

    // Bloquear la orientación **solo en móvil**. En escritorio y web es un
    // defecto: Vierordt se usa en ventanas anchas y la app debe adaptarse a
    // cualquier tamaño. `defaultTargetPlatform` no basta por sí solo en web
    // (informa del SO subyacente), así que se descarta la web explícitamente.
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }

    runApp(VierordtApp(databaseService: DatabaseService.instance));
  }, (error, stack) {
    Logger('CRASH')
        .severe('[CRASH] Error no capturado en la zona raíz', error, stack);
  });
}

/// Instala manejadores globales para que ningún error muera en silencio: se
/// registran con `[CRASH]` y stack completo. NO oculta errores (en debug se
/// sigue mostrando la pantalla roja de Flutter).
void _setupCrashHandlers() {
  final crashLog = Logger('CRASH');
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    crashLog.severe(
        '[CRASH] FlutterError: ${details.exceptionAsString()} | '
        'rss=${currentRssMb()}MB',
        details.exception,
        details.stack);
    previous?.call(details); // conserva el comportamiento por defecto
  };
  // Errores asíncronos del motor (antes terminaban el proceso sin traza).
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    crashLog.severe(
        '[CRASH] Error asíncrono no capturado | rss=${currentRssMb()}MB',
        error,
        stack);
    return true; // registrado con stack: se evita la terminación silenciosa
  };
}

/// Observa el ciclo de vida de Android y la presión de memoria del sistema
/// (señal fuerte de OOM inminente).
class _DiagnosticsObserver with WidgetsBindingObserver {
  final Logger _log = Logger('LIFECYCLE');

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _log.info('[LIFECYCLE] ${state.name}');
    logMemory('lifecycle:${state.name}');
    // En segundo plano se liberan los contextos del LLM (~1,1 GB cada uno). Sin
    // esto, Android mata el proceso al primer apretón de memoria y se pierde la
    // sesión ("Lost connection to device"). La recarga es bajo demanda.
    // Con una tarea en curso no: el servicio en primer plano la mantiene viva, y
    // entre dos generaciones (al pasar las pruebas) habría que recargarlo todo.
    if (state == AppLifecycleState.paused &&
        !TrabajoEnCurso.instance.activo) {
      unawaited(ModelManager.instance
          .releaseAllContexts(reason: 'app en segundo plano'));
    }
  }

  @override
  void didHaveMemoryPressure() {
    Logger('MEMORY').warning(
        '[MEMORY] ⚠️ PRESIÓN DE MEMORIA del sistema (posible OOM inminente)');
    logMemory('memory-pressure');
    // Señal fuerte del sistema: liberar YA todo lo que no esté generando.
    unawaited(ModelManager.instance
        .releaseAllContexts(reason: 'presión de memoria del sistema'));
  }
}

/// Configura la salida de logs. En debug muestra todo (incluido el trazado
/// `[PIPE]` del pipeline de IA); en release, solo avisos y errores **más la
/// traza de generación**.
///
/// ⚠️ El nivel raíz en release era `Level.WARNING`, lo que descartaba en
/// silencio **toda** la instrumentación del pipeline (todos los `_log.info`,
/// incluidos `[PIPE]`, `[MODEL]` y `[MEMORY]`). Es decir: los diagnósticos solo
/// existían en debug, justo el modo en el que el modelo se carga desde
/// almacenamiento externo y los tiempos no son representativos. Para poder
/// diagnosticar un fallo de generación sobre una build real, el nivel raíz se
/// baja a `INFO` y se filtra por logger: la traza `[GEN]` siempre pasa; el resto
/// del ruido `info` se descarta en release.
void _setupLogging() {
  // El nivel raíz debe dejar pasar los `info` para que el filtro por logger
  // pueda decidir; el recorte real se hace abajo.
  Logger.root.level = Level.INFO;
  Logger.root.onRecord.listen((record) {
    final isTrace = record.loggerName == kGenerationTraceLoggerName;
    // En release solo se emiten la traza de generación y los avisos/errores.
    if (!kDebugMode && !isTrace && record.level < Level.WARNING) return;
    final err = record.error != null ? ' | ${record.error}' : '';
    debugPrint('[${record.level.name}] ${record.loggerName}: '
        '${record.message}$err');
    // En web, los errores graves también van a «Diagnóstico del navegador»
    // (para investigar fallos de un navegador concreto con una captura).
    if (record.level >= Level.SEVERE) {
      final pila = record.stackTrace
              ?.toString()
              .split('\n')
              .where((l) => l.trim().isNotEmpty)
              .take(4)
              .join(' ← ') ??
          '';
      anotarEnNavegador(record.loggerName,
          '${record.message}$err${pila.isEmpty ? '' : ' | en: $pila'}');
    }
  });

  // Conecta la traza estructurada de generación con el sistema de logs.
  final traceLog = Logger(kGenerationTraceLoggerName);
  GenerationTrace.sink = traceLog.info;
}

class VierordtApp extends StatelessWidget {
  const VierordtApp({super.key, required this.databaseService});
  final DatabaseService databaseService;

  ThemeData _buildTheme() {
    // Neutros con un solo acento, el naranja de la marca, y formas redondeadas.
    final brillo = AppColors.oscuro ? Brightness.dark : Brightness.light;
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.orange,
      brightness: brillo,
    ).copyWith(
      primary: AppColors.orange,
      onPrimary: AppColors.onOrange,
      secondary: AppColors.text,
      onSecondary: AppColors.bg,
      secondaryContainer: AppColors.orange.withValues(alpha: 0.16),
      onSecondaryContainer: AppColors.text,
      surface: AppColors.bg,
      onSurface: AppColors.text,
      onSurfaceVariant: AppColors.muted,
      surfaceContainerLow: AppColors.surface2,
      surfaceContainer: AppColors.surface2,
      surfaceContainerHigh: AppColors.surface2,
      surfaceContainerHighest: AppColors.surfaceGrey,
      outline: AppColors.lineStrong,
      outlineVariant: AppColors.line,
      error: AppColors.danger,
    );
    final pill =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(11));
    OutlineInputBorder borde(Color c, [double ancho = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: ancho));
    return ThemeData(
      useMaterial3: true,
      brightness: brillo,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.bg,
      fontFamily: 'Inter',
      fontFamilyFallback: const ['Roboto'],
      appBarTheme: AppBarTheme(
        centerTitle: false,
        titleTextStyle: TextStyle(fontFamily: 'Inter',
          fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.8,
            color: AppColors.text),
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: (AppColors.oscuro
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark)
            .copyWith(statusBarColor: Colors.transparent),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface2,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: AppColors.line),
        ),
      ),
      dividerColor: AppColors.line,
      dividerTheme: DividerThemeData(color: AppColors.line),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.orange,
          foregroundColor: AppColors.onOrange,
          elevation: 0,
          shape: pill,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.orange,
          foregroundColor: AppColors.onOrange,
          textStyle: const TextStyle(
              fontFamily: 'Inter', fontWeight: FontWeight.w600),
          shape: pill,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.text,
          side: BorderSide(color: AppColors.lineStrong),
          shape: pill,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppColors.text),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.orange,
        foregroundColor: AppColors.onOrange,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface2,
        hintStyle: TextStyle(color: AppColors.placeholder),
        border: borde(AppColors.lineStrong),
        enabledBorder: borde(AppColors.lineStrong),
        focusedBorder: borde(AppColors.orange, 1.5),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? AppColors.white : null),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? AppColors.orange : null),
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: AppColors.orange),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            AppColors.oscuro ? AppColors.surfaceGrey : AppColors.sidebarRaised,
        contentTextStyle: const TextStyle(color: AppColors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.surface2,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 66,
        elevation: 0,
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
          size: s.contains(WidgetState.selected) ? 26 : 23,
            color: s.contains(WidgetState.selected)
                ? AppColors.orange
                : AppColors.muted)),
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
            color: s.contains(WidgetState.selected)
                ? AppColors.teal
                : AppColors.muted)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 1. FutureProvider se encarga de la inicialización asíncrona de DatabaseService.
    return FutureProvider<DatabaseService>(
      initialData: databaseService,
      create: (_) async {
        try {
          await databaseService.initialize();
        } catch (error) {
          debugPrint('Base local no disponible: ${error.runtimeType}');
        }
        return databaseService;
      },
      // 2. ChangeNotifierProvider ahora envuelve a MaterialApp.
      child: ChangeNotifierProvider(
        create: (context) => AppState()..init(),
        child: ListenableBuilder(
          listenable: TemaApp.instance,
          builder: (_, __) => MaterialApp(
            title: 'Lili',
            debugShowCheckedModeBanner: false,
            theme: _buildTheme(),
            // 3. MainScreenWrapper ya no necesita crear el provider.
            home: const MainScreenWrapper(),
          ),
        ),
      ),
    );
  }
}

/// Widget que actúa como puente entre la inicialización de servicios y la UI principal.
class MainScreenWrapper extends StatelessWidget {
  const MainScreenWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    // `watch` asegura que este widget se reconstruya cuando DatabaseService esté listo.
    context.watch<DatabaseService>(); // Sigue esperando a que la DB esté lista.
    // Ahora simplemente muestra la pantalla principal, AppState ya está disponible arriba.
    return const MainScreen();
  }
}

/// Widget principal que gestiona la navegación inferior y las pantallas principales.
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  final _seccion = ValueNotifier(0);
  bool _compacto = false;

  /// Conversación abierta, para marcarla en el menú lateral.
  final _abierta = ValueNotifier<String?>(null);

  // Las pantallas se abren dentro de este navegador: en el ordenador, el menú
  // lateral sigue a la vista con un chat abierto.
  final _nav = GlobalKey<NavigatorState>();
  late final _pila = _Pila(() {
    // Durante una transición no se puede reconstruir.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  });

  @override
  void initState() {
    super.initState();
    // Lo que otra app comparte o se suelta sobre la ventana va a Fuentes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      void aviso(String m) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(m), duration: const Duration(seconds: 8)));
      }

      // Con un chat abierto no se sale de él: se avisa y se importa detrás.
      var dentro = false;
      context.read<AppState>().escucharArchivos(
          alEmpezar: () {
            if (!mounted) return;
            dentro = _nav.currentState?.canPop() ?? false;
            dentro ? aviso('Añadiendo a tus fuentes…') : _seccion.value = 2;
          },
          alTerminar: () {
            if (dentro) aviso('Tus fuentes están al día.');
          },
          onError: aviso);
    });
  }

  @override
  void dispose() {
    _seccion.dispose();
    _abierta.dispose();
    super.dispose();
  }

  void _ir(int i) {
    _nav.currentState?.popUntil((r) => r.isFirst);
    _seccion.value = i;
  }

  void _abrirChat(String id, {bool buscar = false, bool investigar = false, String inicial = ''}) {
    final nav = _nav.currentState;
    if (nav == null || (_abierta.value == id && nav.canPop())) return;
    nav.popUntil((r) => r.isFirst);
    _seccion.value = 0;
    _abierta.value = id;
    nav
        .push(MaterialPageRoute<void>(
            builder: (_) => ChatScreen(
                key: ValueKey(id), conversationId: id, buscar: buscar, investigar: investigar, inicial: inicial)))
        .then((_) {
      if (mounted && _abierta.value == id) _abierta.value = null;
    });
  }

  final _inicio = GlobalKey<ConversationsScreenState>();
  final _codigo = GlobalKey<CodeScreenState>();

  void _inicioChat({bool historial = false}) {
    _ir(0);
    _inicio.currentState?.mostrarHistorial(historial);
  }

  void _programar(String borrador) {
    _ir(1);
    if (borrador.isNotEmpty) _codigo.currentState?.recibir(borrador);
  }

  @override
  Widget build(BuildContext context) {
    // Escritorio y tableta (≥ 900 px): menú lateral. Móvil: barra inferior, que
    // se aparta con un chat abierto. Mismas cuatro secciones en ambos casos.
    final ancho = MediaQuery.sizeOf(context).width >= 900;
    final dentro = _pila.nivel > 1;
    return NavigatorPopHandler(
      enabled: dentro,
      onPopWithResult: (_) => _nav.currentState?.maybePop(),
      child: Scaffold(
        body: Row(children: [
          if (ancho)
            AnimatedSize(
              duration: ritmo(context, 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.centerLeft,
              child: _MenuLateral(
                compacto: _compacto,
                alternar: () => setState(() => _compacto = !_compacto),
                seccion: _seccion,
                abierta: _abierta,
                alElegir: _ir,
                alAbrir: _abrirChat,
                alCrear: _inicioChat, alBuscar: () => _inicioChat(historial: true))),
          Expanded(
            // Sin este límite, el navegador oculta el menú a los lectores de
            // pantalla (su barrera tapa todo lo pintado antes).
            child: Semantics(container: true, explicitChildNodes: true, child: Navigator(
              key: _nav,
              observers: [_pila],
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                // Se conserva el estado de cada pestaña al cambiar de sección.
                builder: (_) => ValueListenableBuilder(
                  valueListenable: _seccion,
                  builder: (_, i, __) => IndexedStack(index: i, children: [
                    ConversationsScreen(
                        key: _inicio,
                        onOpenChat: _abrirChat,
                        alEnviar: (id, texto, {required buscar, required investigar}) => _abrirChat(id, inicial: texto, buscar:buscar, investigar:investigar),
                        alProgramar: _programar,
                        alInvestigar: () => _seccion.value = 2),
                    CodeScreen(key: _codigo, estudio: Estudio.app),
                    const KnowledgeScreen(),
                    const SettingsScreen(),
                  ].asMap().entries.map((entry) => AnimatedSlide(
                    offset: entry.key == i ? Offset.zero : const Offset(0, 0.012),
                    duration: ritmo(context, 210),
                    curve: Curves.easeOutCubic,
                    child: TickerMode(enabled: entry.key == i, child: entry.value),
                  )).toList()),
                ),
              ),
            )),
          ),
        ]),
        bottomNavigationBar: ancho || (dentro && MediaQuery.viewInsetsOf(context).bottom > 0)
            ? null
            : ValueListenableBuilder(
                valueListenable: _seccion,
                builder: (_, i, __) => DecoratedBox(
                  decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: AppColors.line))),
                  child: NavigationBar(
                    animationDuration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    selectedIndex: i,
                    onDestinationSelected: _ir,
                    destinations: [
                      for (final d in _destinos)
                        NavigationDestination(
                            icon: Icon(d.icon),
                            selectedIcon: Icon(d.activeIcon),
                            label: d.label),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

/// Cuántas pantallas hay abiertas en el navegador de dentro.
class _Pila extends NavigatorObserver {
  _Pila(this.alCambiar);
  final VoidCallback alCambiar;
  int nivel = 0;

  void _suma(Route<dynamic> r, int n) {
    if (r is! PageRoute) return; // las hojas inferiores no cuentan
    nivel += n;
    alCambiar();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _suma(route, 1);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _suma(route, -1);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _suma(route, -1);
}

class _Destino {
  const _Destino(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

const _destinos = [
  _Destino(
      'Chat', Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded),
  _Destino('Code', Icons.code_outlined, Icons.code_rounded),
  _Destino('Fuentes', Icons.folder_outlined, Icons.folder_rounded),
  _Destino('Ajustes', Icons.settings_outlined, Icons.settings_rounded),
];

/// Menú lateral (240 px): chat nuevo, secciones y conversaciones recientes.
class _MenuLateral extends StatelessWidget {
  final bool compacto;
  final VoidCallback alternar;
  const _MenuLateral(
      {required this.compacto, required this.alternar, required this.seccion,
      required this.abierta,
      required this.alElegir,
      required this.alAbrir,
      required this.alBuscar, required this.alCrear});
  final ValueNotifier<int> seccion;
  final ValueNotifier<String?> abierta;
  final ValueChanged<int> alElegir;
  final void Function(String) alAbrir;
  final VoidCallback alCrear, alBuscar;

  Widget _fila(String texto, VoidCallback f,
          {IconData? icono, bool activo = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Material(
        color: activo ? AppColors.surfaceGrey : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: f,
            child: Container(
              decoration: BoxDecoration(border: activo ? const Border(left: BorderSide(color: AppColors.orange, width: 3)) : null),
              padding: EdgeInsets.symmetric(
                  horizontal: 12, vertical: icono == null ? 8 : 10),
              child: Row(children: [
                if (icono != null) ...[
                  Icon(icono,
                      size: 20,
                      color:
                  activo ? AppColors.teal : AppColors.muted),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Text(texto,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              activo ? FontWeight.w600 : FontWeight.w400,
                  color: activo ? AppColors.teal : AppColors.text)),
                ),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final control = IconButton(
      tooltip: compacto ? 'Expandir menú' : 'Minimizar menú',
      style: IconButton.styleFrom(foregroundColor: AppColors.muted, minimumSize: const Size.square(40)),
      onPressed: alternar,
      icon: AnimatedRotation(turns: compacto ? .5 : 0,
        duration: ritmo(context), child: const Icon(Icons.menu_open_rounded, size: 23)),
    );
    if (compacto) {
      return Container(
        width: 56,
        height: double.infinity,
        decoration: BoxDecoration(color: AppColors.surface,
          border: Border(right: BorderSide(color: AppColors.line))),
        child: SafeArea(right: false, child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: ValueListenableBuilder<int>(valueListenable: seccion,
            builder: (_, actual, __) => Column(children: [
              control,
              const SizedBox(height: 16),
              IconButton(tooltip: 'Nuevo chat', onPressed: alCrear,
                icon: const Icon(Icons.add_rounded)),
              const Divider(indent: 8, endIndent: 8),
              IconButton(tooltip: 'Buscar chats', onPressed: alBuscar, icon: const Icon(Icons.search)),
              for (final (i, destino) in _destinos.indexed.skip(1))
                IconButton(tooltip: destino.label, isSelected: actual == i,
                  onPressed: () => alElegir(i),
                  icon: Icon(destino.icon),
                  selectedIcon: Icon(destino.activeIcon, color: AppColors.teal)),
            ])),
        )),
      );
    }
    return Container(
      width: 240,
      decoration: BoxDecoration(color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.line))),
      child: SafeArea(
        right: false,
        child: LayoutBuilder(builder: (context, constraints) => SingleChildScrollView(child: SizedBox(height: constraints.maxHeight.clamp(510.0 * MediaQuery.textScalerOf(context).scale(14) / 14, double.infinity),child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
          child: ListenableBuilder(
            listenable: Listenable.merge([
              seccion,
              abierta,
              context.read<AppState>(),
              BusquedaInternet.instance
            ]),
            builder: (context, _) {
              final recientes = context.read<AppState>().conversations;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(children: [
                  const LogoIntelligence(size: 38),
                  const SizedBox(width: 8),
                      Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                        child: Text('Lili',
                          style: TextStyle(
                      color: AppColors.text,
                              fontSize: 19,
                              letterSpacing: -0.4,
                              fontWeight: FontWeight.w700)))),
                  const SizedBox(width: 4),
                      control,
                    ]),
                  ),
                  const SizedBox(height: 20),
                  _fila('Nuevo chat', alCrear, icono: Icons.edit_square),
                  _fila('Buscar chats', alBuscar, icono: Icons.search),
                  for (var i = 1; i <= 2; i++)
                    _fila(_destinos[i].label, () => alElegir(i),
                        icono: i == seccion.value
                            ? _destinos[i].activeIcon
                            : _destinos[i].icon,
                        activo: i == seccion.value && abierta.value == null),
                  const SizedBox(height: 14),
                  if (recientes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                      child: Text('Recientes',
                          style: TextStyle(
                        color: AppColors.muted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600)),
                    ),
                  Expanded(
                    child: ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: recientes.length,
                      itemBuilder: (_, i) => _fila(
                          recientes[i].title, () => alAbrir(recientes[i].id),
                          activo: recientes[i].id == abierta.value),
                    ),
                  ),
              _fila('Ajustes', () => alElegir(3), icono: Icons.settings_outlined, activo: seccion.value == 3),
              Divider(color: AppColors.line, height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(children: [
                      const Icon(Icons.lock_outline_rounded,
                          size: 14, color: AppColors.orange),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                            BusquedaInternet.instance.activo
                                ? 'Solo salen las búsquedas que apruebas'
                                : 'Nada sale de este equipo',
                      style: TextStyle(color: AppColors.muted, fontSize: 12)),
                      ),
                    ]),
                  ),
              MarcaAutor(color: AppColors.muted, fontSize: 12),
                ],
              );
            },
          ),
        )))),
      ),
    );
  }
}
