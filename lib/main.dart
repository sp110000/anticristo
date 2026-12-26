// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/main.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:logging/logging.dart';
import 'package:provider/provider.dart';

import 'app_colors.dart';
import 'widgets/marca_autor.dart';
import 'app_state.dart';
import 'app_version.dart';
import 'widgets/vierordt_logo.dart';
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

    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
      ),
    );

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
    // Diseño de Vierordt: fondo blanco, texto negro, acento rojo del logo #D10113
    // con texto blanco en los botones; formas muy redondeadas.
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.orange,
      brightness: Brightness.light,
    ).copyWith(
      primary: AppColors.orange,
      onPrimary: AppColors.onOrange,
      secondary: AppColors.black,
      onSecondary: AppColors.white,
      surface: AppColors.white,
      onSurface: AppColors.black,
      surfaceContainerHighest: AppColors.surfaceGrey,
      outline: AppColors.lineStrong,
      outlineVariant: AppColors.line,
      error: AppColors.danger,
    );
    final pill =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(22));
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.white,
      fontFamily: 'InstrumentSans',
      fontFamilyFallback: const ['Roboto'],
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.black,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: AppColors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.line),
        ),
      ),
      dividerColor: AppColors.line,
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
          shape: pill,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.black,
          side: const BorderSide(color: AppColors.lineStrong),
          shape: pill,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppColors.black),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.orange,
        foregroundColor: AppColors.onOrange,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.white,
        hintStyle: const TextStyle(color: AppColors.placeholder),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: const BorderSide(color: AppColors.lineStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: const BorderSide(color: AppColors.lineStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: const BorderSide(color: AppColors.black, width: 1.5),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? AppColors.white : null),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? AppColors.orange : null),
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: AppColors.orange),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.black,
        contentTextStyle: TextStyle(color: AppColors.white),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.black,
        selectedItemColor: AppColors.orange,
        unselectedItemColor: AppColors.onBlackText,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 1. FutureProvider se encarga de la inicialización asíncrona de DatabaseService.
    return FutureProvider<DatabaseService>(
      initialData: databaseService,
      create: (_) async {
        await databaseService.initialize();
        return databaseService;
      },
      // 2. ChangeNotifierProvider ahora envuelve a MaterialApp.
      child: ChangeNotifierProvider(
        create: (context) => AppState()..init(),
        child: MaterialApp(
          title: 'Anticristo',
          debugShowCheckedModeBanner: false,
          theme: _buildTheme(),
          // 3. MainScreenWrapper ya no necesita crear el provider.
          home: const MainScreenWrapper(),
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
  int _selectedIndex = 0;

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
            dentro = Navigator.of(context).canPop();
            dentro
                ? aviso('Añadiendo a tus fuentes…')
                : _onItemTapped(2);
          },
          alTerminar: () {
            if (dentro) aviso('Tus fuentes están al día.');
          },
          onError: aviso);
    });
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Navega a la pantalla de chat. Esta función se pasa a ConversationsScreen.
    void openChat(String conversationId, {bool buscar = false}) {
      Navigator.of(context).push(MaterialPageRoute(
        // ChatScreen obtendrá AppState desde Provider, por lo que no es necesario pasarlo.
        builder: (_) => 
            ChatScreen(conversationId: conversationId, buscar: buscar),
      ));
    }

    // Las pantallas se definen aquí para poder pasarles callbacks.
    // Usamos IndexedStack para preservar el estado de cada pantalla al cambiar de pestaña.
    final List<Widget> widgetOptions = <Widget>[
      ConversationsScreen(
          onOpenChat: openChat,
          alProgramar: () => _onItemTapped(1),
          alInvestigar: () => _onItemTapped(2)),
      CodeScreen(estudio: Estudio.app),
      const KnowledgeScreen(),
      const SettingsScreen(),
    ];

    final body = IndexedStack(
      index: _selectedIndex,
      children: widgetOptions,
    );

    // Escritorio y tableta (≥ 900 px): menú lateral negro del diseño. Móvil:
    // barra inferior negra. Mismas cuatro secciones en ambos casos.
    final wide = MediaQuery.sizeOf(context).width >= 900;
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            _SideMenu(selected: _selectedIndex, onSelect: _onItemTapped),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      body: body,
      bottomNavigationBar: BottomNavigationBar(
        items: [
          for (final d in _destinos)
            BottomNavigationBarItem(
              icon: Icon(d.icon),
              activeIcon: Icon(d.activeIcon),
              label: d.label,
            ),
        ],
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        backgroundColor: AppColors.black,
        selectedItemColor: AppColors.orange,
        unselectedItemColor: AppColors.onBlackText,
        type: BottomNavigationBarType.fixed,
        showUnselectedLabels: true,
        showSelectedLabels: true,
        selectedFontSize: 12,
        unselectedFontSize: 11,
      ),
    );
  }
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

/// Menú lateral negro (280 px) del diseño de Vierordt.
class _SideMenu extends StatelessWidget {
  const _SideMenu({required this.selected, required this.onSelect});
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 280,
      color: AppColors.black,
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Row(children: [
              VierordtLogo(size: 30),
              SizedBox(width: 10),
              Text('Anticristo',
                  style: TextStyle(
                      color: AppColors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w600)),
              Spacer(),
              Text('v$kAppVersion',
                  style:
                      TextStyle(color: AppColors.onBlackMuted, fontSize: 12)),
            ]),
          ),
          const SizedBox(height: 24),
          for (var i = 0; i < _destinos.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Material(
                color: i == selected
                    ? AppColors.sidebarActive
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => onSelect(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    child: Row(children: [
                      Icon(
                          i == selected
                              ? _destinos[i].activeIcon
                              : _destinos[i].icon,
                          size: 20,
                          color: i == selected
                              ? AppColors.white
                              : AppColors.onBlackText),
                      const SizedBox(width: 12),
                      Text(_destinos[i].label,
                          style: TextStyle(
                              fontSize: 14,
                              color: i == selected
                                  ? AppColors.white
                                  : AppColors.onBlackText)),
                    ]),
                  ),
                ),
              ),
            ),
          const MarcaAutor(color: AppColors.onBlackText, fontSize: 12),
          const Spacer(),
          const Divider(color: AppColors.sidebarActive, height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(children: [
              const Icon(Icons.circle, size: 8, color: AppColors.orange),
              const SizedBox(width: 8),
              Expanded(
                child: ListenableBuilder(
                    listenable: BusquedaInternet.instance,
                    builder: (_, __) => Text(
                        BusquedaInternet.instance.activo
                            ? 'Solo salen las búsquedas que apruebas'
                            : 'Sin conexión · nada sale de este equipo',
                        style: const TextStyle(
                            color: AppColors.onBlackMuted, fontSize: 12))),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}
