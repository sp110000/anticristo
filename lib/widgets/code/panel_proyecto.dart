// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/code/panel_proyecto.dart
//
// Explorador: archivos, mapa de símbolos, búsqueda en el texto y Git.

import 'dart:convert';

import 'package:flutter/material.dart';
import '../icono_lili.dart';

import '../../app_colors.dart';
import '../../services/code/estudio.dart';
import '../../services/code/repository.dart';
import '../pedir_texto.dart';
import '../../services/code/texto/difusa.dart';

enum _Vista { archivos, mapa, git }

class PanelProyecto extends StatefulWidget {
  final Estudio estudio;
  final void Function(String ruta, [int? linea]) abrir;
  final VoidCallback alCerrar;
  final VoidCallback alCommit;
  final VoidCallback alRama;
  const PanelProyecto(
      {super.key,
      required this.estudio,
      required this.abrir,
      required this.alCerrar,
      required this.alCommit,
      required this.alRama});

  @override
  State<PanelProyecto> createState() => _PanelProyectoState();
}

class _PanelProyectoState extends State<PanelProyecto> {
  var _vista = _Vista.archivos;
  final _filtro = TextEditingController();
  final _plegadas = <String>{};

  Estudio get e => widget.estudio;

  @override
  void initState() {
    super.initState();
    // Un repositorio grande empieza plegado: pintar miles de filas es lento.
    final n = e.files?.names.toList() ?? const <String>[];
    if (n.length > 150) {
      _plegadas.addAll({
        for (final x in n)
          if (x.contains('/')) '${x.split('/').first}/'
      });
    }
  }

  @override
  void dispose() {
    _filtro.dispose();
    super.dispose();
  }

  Future<void> _nuevoArchivo() async {
    final ruta = await pedirTexto(context,
        titulo: 'Nuevo archivo', pista: 'src/nuevo.js', boton: 'Crear');
    if (ruta != null) e.crear(ruta);
  }

  @override
  Widget build(BuildContext context) {
    final repo = e.repo!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        margin: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        child: Row(children: [
          IconoLili(Icons.folder_open_outlined, size: 22, color: AppColors.teal),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(repo.nombre,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('${repo.files.names.length} archivos · ${repo.suite}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
            ]),
          ),
          IconButton(
              tooltip: 'Nuevo archivo',
              onPressed: e.bloqueado ? null : _nuevoArchivo,
              icon: const IconoLili(Icons.note_add_outlined, size: 20)),
        ]),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          for (final (v, t) in [
            (_Vista.archivos, 'Archivos'),
            (_Vista.mapa, 'Mapa del proyecto'),
            if (repo.git != null) (_Vista.git, 'Git'),
          ])
            TextButton(
              onPressed: () => setState(() => _vista = v),
              style: TextButton.styleFrom(
                  backgroundColor: _vista == v ? AppColors.orange.withValues(alpha: .12) : null,
                  visualDensity: VisualDensity.compact,
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 12)),
              child: Text(t,
                  style: TextStyle(
                      fontSize: 13,
                      color: _vista == v ? AppColors.teal : AppColors.textMuted,
                      fontWeight:
                          _vista == v ? FontWeight.w700 : FontWeight.w400)),
            ),
        ]),
      ),
      if (_vista != _Vista.git)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          child: TextField(
            controller: _filtro,
            style: const TextStyle(fontSize: 13),
            decoration: const InputDecoration(
                isDense: true,
                prefixIcon: IconoLili(Icons.search, size: 18),
                prefixIconConstraints: BoxConstraints(minWidth: 34),
                hintText: 'Buscar ruta o texto'),
            onChanged: (_) => setState(() {}),
          ),
        ),
      Expanded(
        child: switch (_vista) {
          _Vista.archivos => _archivos(repo),
          _Vista.mapa => _mapa(repo),
          _Vista.git => _git(repo),
        },
      ),
      const Divider(height: 1),
      TextButton.icon(
          onPressed: e.bloqueado ? null : widget.alCerrar,
          icon: const IconoLili(Icons.close, size: 18),
          label: const Text('Cerrar proyecto')),
    ]);
  }

  Future<void> _opciones(String n) async {
    if (e.bloqueado || !e.repo!.editableAMano(n)) return;
    final que = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(title: Text(n), children: [
        for (final (v, t) in [('mover', 'Renombrar o mover'), ('borrar', 'Borrar')])
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, v), child: Text(t)),
      ]),
    );
    if (!mounted || que == null) return;
    if (que == 'borrar') return e.borrar(n);
    final a = await pedirTexto(context,
        titulo: 'Renombrar o mover', pista: n, boton: 'Mover', inicial: n);
    if (a != null && a != n) e.mover(n, a);
  }

  Widget _fila(String n, {double margen = 0, String? nombre}) {
    final f = e.files!;
    final nuevo = f.created.contains(n), cambiado = f.modified.contains(n);
    return InkWell(
      onTap: () => widget.abrir(n),
      onLongPress: () => _opciones(n),
      onSecondaryTap: () => _opciones(n),
      child: Container(
        color: e.activo == n ? AppColors.surface : null,
        padding: EdgeInsets.fromLTRB(12 + margen, 7, 12, 7),
        child: Row(children: [
          IconoLili(Proteccion.esPrueba(n) ? Icons.rule : Icons.description_outlined,
              size: 16, color: AppColors.placeholder),
          const SizedBox(width: 8),
          Expanded(
              child: Text(nombre ?? n,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: cambiado ? FontWeight.w600 : null))),
          if (cambiado)
            Text(nuevo ? 'nuevo' : 'cambiado',
                style: TextStyle(
                    fontSize: 11,
                    color: nuevo ? AppColors.success : AppColors.warning)),
        ]),
      ),
    );
  }

  Widget _archivos(LocalRepo repo) {
    final q = _filtro.text.trim().toLowerCase();
    final nombres = repo.files.names.toList()..sort();
    if (q.isNotEmpty) {
      final rutas = Difusa.rutas(nombres, q);
      final textos = <(String, int, String)>[];
      for (final n in nombres) {
        var i = 0;
        for (final l in const LineSplitter().convert(repo.files.contents(n))) {
          i++;
          if (l.toLowerCase().contains(q)) textos.add((n, i, l.trim()));
          if (textos.length >= 80) break;
        }
        if (textos.length >= 80) break;
      }
      return ListView(children: [
        for (final n in rutas) _fila(n),
        for (final (n, i, l) in textos)
          InkWell(
            onTap: () => widget.abrir(n, i),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12)),
                Text('línea $i de $n',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
              ]),
            ),
          ),
        if (rutas.isEmpty && textos.isEmpty)
          const Padding(
              padding: EdgeInsets.all(16), child: Text('Sin coincidencias.')),
      ]);
    }
    // Árbol: carpetas primero, plegables.
    final filas = <Widget>[];
    void nivel(String base, int n) {
      final dentro = nombres.where((x) => x.startsWith(base));
      final carpetas = <String>{}, sueltos = <String>[];
      for (final x in dentro) {
        final resto = x.substring(base.length);
        final i = resto.indexOf('/');
        i < 0 ? sueltos.add(x) : carpetas.add(resto.substring(0, i));
      }
      for (final c in carpetas) {
        final ruta = '$base$c/';
        final cerrada = _plegadas.contains(ruta);
        filas.add(InkWell(
          onTap: () => setState(
              () => cerrada ? _plegadas.remove(ruta) : _plegadas.add(ruta)),
          child: Padding(
            padding: EdgeInsets.fromLTRB(8 + n * 14, 6, 12, 6),
            child: Row(children: [
              IconoLili(cerrada ? Icons.chevron_right : Icons.expand_more,
                  size: 18, color: AppColors.placeholder),
              const SizedBox(width: 4),
              Expanded(
                  child: Text(c,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600))),
            ]),
          ),
        ));
        if (!cerrada) nivel(ruta, n + 1);
      }
      for (final x in sueltos) {
        filas.add(_fila(x, margen: n * 14, nombre: x.substring(base.length)));
      }
    }

    nivel('', 0);
    return ListView(children: filas);
  }

  Widget _mapa(LocalRepo repo) {
    final q = _filtro.text.trim().toLowerCase();
    final grafo = repo.files.graph;
    final filas = <Widget>[];
    for (final n in repo.files.names.toList()..sort()) {
      final d = jsonDecode(grafo.describe(n)) as Map;
      final simbolos = (d['symbols'] as List).cast<String>();
      if (q.isNotEmpty &&
          !n.toLowerCase().contains(q) &&
          !simbolos.any((s) => s.toLowerCase().contains(q))) {
        continue;
      }
      if (filas.length >= 200) break;
      final usa = (d['imports'] as List).length, usado = (d['usedBy'] as List).length;
      filas.add(ExpansionTile(
        dense: true,
        shape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        title: Text(n, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        subtitle: Text(
            '${simbolos.length} símbolos · usa $usa · lo usan $usado',
            style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
        children: [
          for (final s in simbolos)
            ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: const EdgeInsets.only(left: 28, right: 12),
              title: Text(s.split(':').first,
                  style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12)),
              onTap: () => widget.abrir(n, int.tryParse(s.split(':').last)),
            ),
          for (final r in {...d['imports'] as List, ...d['usedBy'] as List})
            ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: const EdgeInsets.only(left: 28, right: 12),
              leading: const IconoLili(Icons.link, size: 16),
              title: Text('$r', style: const TextStyle(fontSize: 12)),
              onTap: () => widget.abrir('$r'),
            ),
        ],
      ));
    }
    return ListView(children: filas);
  }

  Widget _git(LocalRepo repo) => ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text('Commit actual ${repo.git!.head.substring(0, 8)}',
              style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 8),
          for (final (c, t) in const [
            ('status', 'Estado de la carpeta'),
            ('diff', 'Cambios sin confirmar'),
            ('log', 'Historial'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: OutlinedButton(
                  onPressed: e.bloqueado ? null : () => e.git(c), child: Text(t)),
            ),
          OutlinedButton(
              onPressed: e.bloqueado ? null : widget.alRama,
              child: const Text('Crear una rama')),
          const SizedBox(height: 6),
          if (e.guardados.isNotEmpty && !e.hayCambios)
            FilledButton(
                onPressed: e.bloqueado ? null : widget.alCommit,
                child: const Text('Ver diff y crear commit local')),
          const SizedBox(height: 8),
          Text(
              'El resultado sale en la consola. El agente solo puede leer Git; '
              'el commit lo confirmas tú y nunca se hace push.',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ],
      );
}

