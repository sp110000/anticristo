// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/seguridad_screen.dart
//
// Revisión de seguridad del proyecto abierto en Code. Busca con reglas, sin
// modelo y sin red. El arreglo lo hace Anticristo Code, con sus pruebas y la
// revisión de la persona: aquí solo se prepara el encargo.

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../services/code/estudio.dart';
import '../services/seguridad/auditoria.dart';
import '../services/seguridad/hallazgo.dart';

/// Lo que la persona ha elegido: ver un sitio del código o pedir su arreglo.
typedef EleccionSeguridad = ({String archivo, int linea, String? encargo});

InformeSeguridad _revisar(Map<String, String> archivos) =>
    AuditoriaSeguridad().revisar(archivos);

class SeguridadScreen extends StatefulWidget {
  final Estudio estudio;
  const SeguridadScreen({super.key, required this.estudio});

  /// Encargo para Code. Sin el fragmento, que podría ser una credencial, ni la
  /// explicación: Code toma cada frase por una exigencia que hay que demostrar.
  static String encargo(Hallazgo h) =>
      '@${h.archivo}:${h.linea} Corrige el fallo de seguridad ${h.cwe ?? h.regla} de esta '
      'línea sin cambiar lo que hace con datos normales. ${h.arreglo}';

  @override
  State<SeguridadScreen> createState() => _SeguridadScreenState();
}

class _SeguridadScreenState extends State<SeguridadScreen> {
  List<List<Hallazgo>>? _grupos;
  String? _error;
  int _archivos = 0;

  @override
  void initState() {
    super.initState();
    _empezar();
  }

  Future<void> _empezar() async {
    final f = widget.estudio.files!;
    final textos = {for (final n in f.names) n: f.contents(n)};
    setState(() {
      _grupos = null;
      _error = null;
      _archivos = textos.length;
    });
    try {
      // Aparte: en un proyecto grande tarda segundos.
      final informe = await compute(_revisar, textos);
      if (mounted) setState(() => _grupos = _agrupar(informe.hallazgos));
    } catch (err) {
      if (mounted) setState(() => _error = '$err');
    }
  }

  /// Un grupo por problema, lo más grave primero: una regla puede salir decenas de veces.
  static List<List<Hallazgo>> _agrupar(List<Hallazgo> todos) {
    final m = <(String, EstadoHallazgo), List<Hallazgo>>{};
    for (final h in todos) {
      (m[(h.regla, h.estado)] ??= []).add(h);
    }
    return m.values.toList()
      ..sort((a, b) {
        final s = b.first.severidad.index.compareTo(a.first.severidad.index);
        return s != 0 ? s : a.first.estado.index.compareTo(b.first.estado.index);
      });
  }

  static (String, Color) _gravedad(Severidad s) => switch (s) {
        Severidad.critica => ('Crítica', AppColors.danger),
        Severidad.alta => ('Alta', AppColors.danger),
        Severidad.media => ('Media', AppColors.warning),
        Severidad.baja => ('Baja', AppColors.textMuted),
        Severidad.info => ('Informativa', AppColors.textMuted),
      };

  static String _estado(EstadoHallazgo e) => switch (e) {
        EstadoHallazgo.confirmada => 'confirmado',
        EstadoHallazgo.duda => 'puede ser una falsa alarma',
        EstadoHallazgo.sinProbar => 'por comprobar',
      };

  void _elegir(Hallazgo h, {bool arreglar = false}) =>
      Navigator.pop<EleccionSeguridad>(context, (
        archivo: h.archivo,
        linea: h.linea,
        encargo: arreglar ? SeguridadScreen.encargo(h) : null,
      ));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Revisión de seguridad'), actions: [
          IconButton(
              tooltip: 'Revisar otra vez',
              onPressed: _grupos == null && _error == null ? null : _empezar,
              icon: const Icon(Icons.refresh)),
        ]),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: _cuerpo(),
            ),
          ),
        ),
      );

  Widget _cuerpo() {
    if (_error case final err?) {
      return Padding(
          padding: const EdgeInsets.all(24),
          child: Text('No se pudo revisar el proyecto: $err'));
    }
    final grupos = _grupos;
    if (grupos == null) {
      return const Column(mainAxisSize: MainAxisSize.min, children: [
        CircularProgressIndicator(),
        SizedBox(height: 16),
        Text('Revisando el código…'),
      ]);
    }
    final n = grupos.fold(0, (s, g) => s + g.length);
    final sitios = n == 1 ? '1 sitio' : '$n sitios';
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      itemCount: grupos.length + 2,
      itemBuilder: (_, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
            child: Text(
                n == 0
                    ? 'No se ha encontrado ningún problema conocido'
                    : 'Conviene mirar $sitios del código',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          );
        }
        return i <= grupos.length ? _grupo(grupos[i - 1]) : _alcance();
      },
    );
  }

  Widget _alcance() => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
        child: Text(
            [
              'Se han revisado $_archivos archivos con reglas que buscan errores conocidos. '
                  'Que no salga nada no demuestra que el proyecto sea seguro.',
              'No se revisan las dependencias, los archivos y carpetas que empiezan por punto '
                  '(.env, .github) ni los que Code no abre.',
              ...widget.estudio.repo!.avisos,
            ].join('\n\n'),
            style: const TextStyle(fontSize: 12, height: 1.4, color: AppColors.textMuted)),
      );

  Widget _grupo(List<Hallazgo> g) {
    final h = g.first;
    final (gravedad, color) = _gravedad(h.severidad);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
          side: const BorderSide(color: AppColors.line),
          borderRadius: BorderRadius.circular(10)),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        title: Text(h.descripcion, style: const TextStyle(fontSize: 14)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text.rich(TextSpan(style: const TextStyle(fontSize: 12), children: [
            TextSpan(
                text: gravedad,
                style: TextStyle(color: color, fontWeight: FontWeight.w700)),
            TextSpan(
                text: ' · ${_estado(h.estado)} · ${g.length == 1 ? '1 sitio' : '${g.length} sitios'}',
                style: const TextStyle(color: AppColors.textMuted)),
          ])),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Cómo se arregla: ${h.arreglo}',
                style: const TextStyle(fontSize: 13)),
          ),
          for (final x in g.take(50)) _sitio(x),
          if (g.length > 50)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Y ${g.length - 50} sitios más.',
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ),
        ],
      ),
    );
  }

  /// La línea entera: el trozo que casa (`eval(`) no dice nada por sí solo.
  String _codigo(Hallazgo h) {
    final lineas = widget.estudio.files!.contents(h.archivo).split('\n');
    final l = h.linea <= lineas.length ? lineas[h.linea - 1].trim() : '';
    return l.contains(h.fragmento) ? l : h.fragmento;
  }

  Widget _sitio(Hallazgo h) {
    final e = widget.estudio;
    final editable = e.repo!.editable(h.archivo);
    return ListTile(
      dense: true,
      onTap: () => _elegir(h),
      title: Text('${h.archivo}:${h.linea}', style: const TextStyle(fontSize: 13)),
      subtitle: Text(
          // Una credencial no se enseña: la pantalla se comparte y se captura.
          h.cwe == 'CWE-798' ? 'Credencial oculta' : _codigo(h),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12)),
      trailing: editable
          ? TextButton(
              onPressed: e.bloqueado ? null : () => _elegir(h, arreglar: true),
              child: const Text('Arreglar'))
          : const Tooltip(
              message: 'Code no cambia este archivo: es una prueba o configuración. Edítalo tú.',
              child: Icon(Icons.lock_outline, size: 18, color: AppColors.textMuted)),
    );
  }
}
