// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/seguridad_screen.dart
//
// Revisión de seguridad del proyecto abierto en Code, sin modelo y sin red. Busca
// con reglas, compara las dependencias con los fallos conocidos e intenta
// demostrar cada fallo. El arreglo lo hace Intelligence Code, con sus pruebas y la
// revisión de la persona: aquí solo se prepara el encargo.

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';

import '../widgets/movimiento.dart';
import 'package:flutter/services.dart';

import '../app_colors.dart';
import '../services/code/estudio.dart';
import '../services/seguridad/auditoria.dart';
import '../services/seguridad/cve.dart';
import '../services/seguridad/demostrador.dart';
import '../services/seguridad/dependencias.dart';
import '../services/seguridad/deteccion.dart';
import '../services/seguridad/hallazgo.dart';

/// Lo que la persona ha elegido: ver un sitio del código o pedir su arreglo.
typedef EleccionSeguridad = ({String archivo, int linea, String? encargo});

(List<Hallazgo>, DateTime) _revisar((Map<String, String>, Uint8List) e) {
  final cve = CvePack.deBytes(e.$2);
  return (AuditoriaSeguridad(cve: cve).revisar(e.$1).hallazgos, cve.fecha);
}

class SeguridadScreen extends StatefulWidget {
  final Estudio estudio;
  const SeguridadScreen({super.key, required this.estudio});

  @override
  State<SeguridadScreen> createState() => _SeguridadScreenState();
}

class _SeguridadScreenState extends State<SeguridadScreen> {
  List<List<Hallazgo>>? _grupos;
  Map<String, String> _textos = const {};
  Map<Hallazgo, Demostracion> _pruebas = const {};
  DateTime? _fechaCve;
  String? _error;

  /// Cuántos fallos van comprobados y de cuántos; `null` si no se comprueba nada.
  (int, int)? _avance;

  @override
  void initState() {
    super.initState();
    _empezar();
  }

  Future<void> _empezar() async {
    final repo = widget.estudio.repo!;
    setState(() {
      _grupos = _avance = null;
      _error = null;
      _pruebas = const {};
    });
    try {
      final cve = await rootBundle.load(CvePack.recurso);
      final textos = {
        ...await repo.paraRevisar(),
        for (final n in repo.files.names) n: repo.files.contents(n),
      };
      // Aparte: en un proyecto grande tarda segundos.
      final (hallazgos, fecha) =
          await compute(_revisar, (textos, cve.buffer.asUint8List(cve.offsetInBytes, cve.lengthInBytes)));
      if (!mounted) return;
      setState(() {
        _textos = textos;
        _fechaCve = fecha;
        _grupos = _agrupar(hallazgos);
      });
      if (!hallazgos.any(Demostrador.sabe)) return;
      final r = await Demostrador(repo).demostrar(hallazgos,
          parado: () => !mounted,
          avance: (i, n) => mounted ? setState(() => _avance = (i, n)) : null);
      if (!mounted) return;
      setState(() {
        _avance = null;
        _pruebas = {for (final (h, d) in r) if (d != null) h: d};
        _grupos = _agrupar([for (final (h, _) in r) h]);
      });
    } catch (err) {
      if (mounted) {
        setState(() {
          _avance = null;
          _error = '$err';
        });
      }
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
        encargo: arreglar ? h.encargo : null,
      ));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Intelligence'), actions: [
          IconButton(
              tooltip: 'Revisar otra vez',
              onPressed: (_grupos == null || _avance != null) && _error == null ? null : _empezar,
              icon: const Icon(Icons.refresh)),
        ]),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Entrada(child: _cuerpo()),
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
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Revisión de seguridad', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                const SizedBox(height: 14),
                FilledButton.icon(onPressed: _avance == null ? _empezar : null,
                  icon: const Icon(Icons.refresh), label: const Text('Revisar otra vez')),
                const SizedBox(height: 18),
                Text(
                  n == 0
                      ? 'No se ha encontrado ningún problema conocido'
                      : 'Conviene mirar $sitios del proyecto',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              if (_avance case final a?) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(minHeight: 2, value: a.$1 == 0 ? null : a.$1 / a.$2),
                const SizedBox(height: 6),
                Text('Comprobando si se pueden aprovechar: ${a.$1} de ${a.$2}',
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ],
            ]),
          );
        }
        return i <= grupos.length ? _grupo(grupos[i - 1]) : _alcance();
      },
    );
  }

  Widget _alcance() {
    final f = _fechaCve!;
    final sinProbar = _avance == null &&
        _grupos!.any((g) => g.any((h) => h.estado == EstadoHallazgo.sinProbar && Demostrador.sabe(h)));
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
      child: Text(
          [
            'Se han revisado ${_textos.length} archivos con reglas que buscan errores conocidos. '
                'Que no salga nada no demuestra que el proyecto sea seguro.',
            if (_pruebas.isNotEmpty)
              'Para confirmar un fallo se llama a la función con un dato de prueba, en una copia '
                  'y sin ejecutar la orden, la consulta ni el código que recibiría.',
            if (sinProbar)
              'Los que siguen «por comprobar» no se han podido ejecutar aquí por separado.',
            if (_textos.keys.any((r) => RevisorDependencias.ecosistema(r).isNotEmpty))
              'Las dependencias se comparan con los avisos publicados hasta el '
                  '${f.day}/${f.month}/${f.year}, que van dentro de la app. Los posteriores no salen'
                  '${DateTime.now().difference(f).inDays > 90 ? ': actualiza Intelligence para tener los nuevos' : ''}.',
            'No se revisan los archivos y carpetas que empiezan por punto, salvo los flujos de '
                'GitHub, ni los que Code no abre.',
            ...widget.estudio.repo!.avisos,
          ].join('\n\n'),
          style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.textMuted)),
    );
  }

  Future<void> _copiarRegla(ReglaDeteccion r) async {
    await Clipboard.setData(ClipboardData(text: r.sigma));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Regla copiada. Es formato Sigma: impórtala en el sistema que vigila '
            'los registros de tu servidor web.')));
  }

  Widget _grupo(List<Hallazgo> g) {
    final h = g.first;
    final (gravedad, color) = _gravedad(h.severidad);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
          side: BorderSide(color: AppColors.line),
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
                style: TextStyle(color: AppColors.textMuted)),
          ])),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Cómo se arregla: ${h.arreglo}',
                style: const TextStyle(fontSize: 13)),
          ),
          if (h.estado != EstadoHallazgo.duda)
            if (ReglaDeteccion.porCwe[h.cwe] case final r?)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                  child: TextButton.icon(
                      onPressed: () => _copiarRegla(r),
                      icon: const Icon(Icons.copy, size: 16),
                      label: const Text('Copiar regla para detectar intentos')),
                ),
              ),
          for (final x in g.take(50)) _sitio(x),
          if (g.length > 50)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Y ${g.length - 50} sitios más.',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ),
        ],
      ),
    );
  }

  /// La línea entera: el trozo que casa (`eval(`) no dice nada por sí solo.
  String _codigo(Hallazgo h) {
    final lineas = (_textos[h.archivo] ?? '').split('\n');
    final l = h.linea <= lineas.length ? lineas[h.linea - 1].trim() : '';
    return l.contains(h.fragmento) ? l : h.fragmento;
  }

  Widget _sitio(Hallazgo h) {
    final e = widget.estudio;
    final abierto = e.repo!.files.names.contains(h.archivo);
    final dependencia = RevisorDependencias.ecosistema(h.archivo).isNotEmpty;
    final prueba = _pruebas[h]?.explicacion;
    return ListTile(
      dense: true,
      onTap: abierto ? () => _elegir(h) : null,
      title: Text('${h.archivo}:${h.linea}', style: const TextStyle(fontSize: 13)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
            // Una credencial no se enseña: la pantalla se comparte y se captura.
            h.cwe == 'CWE-798' ? 'Credencial oculta' : _codigo(h),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12)),
        if (prueba != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(prueba, style: const TextStyle(fontSize: 12)),
          ),
      ]),
      trailing: dependencia
          ? null
          : abierto && e.repo!.editable(h.archivo)
              ? TextButton(
                  onPressed: e.bloqueado ? null : () => _elegir(h, arreglar: true),
                  child: const Text('Arreglar'))
              : Tooltip(
                  message: abierto || h.cwe != 'CWE-798'
                      ? 'Code no cambia este archivo: es una prueba o configuración. Edítalo tú.'
                      : 'Code no abre archivos con credenciales. Edítalo tú.',
                  child: Icon(Icons.lock_outline, size: 18, color: AppColors.textMuted)),
    );
  }
}
