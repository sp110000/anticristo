// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/app_datos.dart
//
// Una app de registros (inventario, agenda, historias clínicas…) son siempre las
// mismas piezas. El modelo decide QUÉ se guarda, que es lo que sabe hacer, y el
// código escribe la app: así compila siempre, también con un modelo de 1,5B.
// No usa paquetes: se compila sin conexión con solo tener Flutter.
import 'app_datos_piezas.dart';
import 'gramatica_code.dart';

enum TipoCampo { texto, largo, entero, decimal, fecha, sino, opciones }

class Campo {
  final String nombre, id;
  final TipoCampo tipo;
  final bool obligatorio;
  final List<String> opciones;
  const Campo(this.nombre, this.id, this.tipo, {this.obligatorio = false, this.opciones = const []});

  String get dart => switch (tipo) {
        TipoCampo.entero => 'int?', TipoCampo.decimal => 'double?', TipoCampo.fecha => 'DateTime?',
        TipoCampo.sino => 'bool', _ => 'String' };
}

class Entidad {
  final String nombre, clase, id;

  /// Clase a la que pertenece: una consulta es de un paciente.
  final String? padre;
  final List<Campo> campos;
  const Entidad(this.nombre, this.clase, this.id, this.padre, this.campos);

  String get plural => AppDatos.plural(nombre);
  String get lista => AppDatos.identificador(plural);

  /// El campo que la nombra en una lista.
  Campo get titulo => campos.firstWhere((c) => c.tipo == TipoCampo.texto, orElse: () => campos.first);
}

class AppDatos {
  final String titulo;
  final List<Entidad> entidades;
  final bool pdf;
  const AppDatos(this.titulo, this.entidades, {this.pdf = false});

  static final _registro = RegExp(
      r'\b(crud|registr\w+|gesti[oó]n\w*|gestionar|inventarios?|agenda|historias? cl[ií]nicas?|cat[aá]logo|'
      r'contactos|clientes|pacientes|productos|citas|gastos|tareas|notas|biblioteca|almacenar|persistencia|'
      r'guard(a|ar|e|en)\s+(los\s+)?datos|base de datos)(?![\wáéíóúñ])', caseSensitive: false);

  /// ¿Lo que se pide es, en el fondo, guardar y consultar registros?
  static bool pide(String encargo) => _registro.hasMatch(encargo);
  static bool pidePdf(String encargo) => RegExp(r'\bpdf\b', caseSensitive: false).hasMatch(encargo);

  static const formato = 'Una línea «app: título». Después, por cada cosa que se guarda, una línea '
      '«entidad: Nombre» en singular (o «entidad: Nombre de Otra» si pertenece a otra) y sus campos:\n'
      'campo: nombre | tipo\ncampo: nombre | tipo | obligatorio\n'
      'Tipos: texto, largo (varias líneas), entero, decimal, fecha, sino, opciones: A, B, C\n'
      'Ejemplo:\napp: Biblioteca\nentidad: Libro\ncampo: título | texto | obligatorio\ncampo: páginas | entero\n'
      'entidad: Préstamo de Libro\ncampo: persona | texto | obligatorio\ncampo: devuelto | sino\n';

  static const gramatica = '''
root ::= pienso? "app: " nombre "\\n" entidad (entidad (entidad (entidad entidad?)?)?)?
entidad ::= "entidad: " nombre "\\n" campo campo campo? campo? campo? campo? campo? campo? campo? campo? campo? campo?
campo ::= "campo: " nombre " | " tipo (" | obligatorio")? "\\n"
tipo ::= "texto" | "largo" | "entero" | "decimal" | "fecha" | "sino" | "opciones: " [^\\n|]{1,120}
nombre ::= [A-ZÁÉÍÓÚÑa-záéíóúñü] [A-ZÁÉÍÓÚÑa-záéíóúñü0-9 ]{0,40}
${GramaticaCode.pienso}
''';

  static AppDatos? leer(String texto, String encargo) {
    var titulo = 'Mi app';
    final crudas = <(String, String?, List<Campo>)>[];
    for (final l in texto.split('\n')) {
      final m = RegExp(r'^\s*[-*]?\s*(app|entidad|campo):\s*(.+?)\s*$', caseSensitive: false).firstMatch(l);
      if (m == null) continue;
      final v = m[2]!;
      switch (m[1]!.toLowerCase()) {
        case 'app':
          titulo = v;
        case 'entidad':
          final d = RegExp(r'^(.+?) de (?:la |el |un |una )?(.+)$').firstMatch(v);
          crudas.add((d == null ? v : d[1]!, d?[2], []));
        case 'campo' when crudas.isNotEmpty:
          final p = v.split('|').map((x) => x.trim()).toList();
          final t = p.length < 2 ? 'texto' : p[1].toLowerCase();
          final opciones = t.startsWith('opciones')
              ? {for (final o in p[1].substring(p[1].indexOf(':') + 1).split(RegExp(r'[,/]'))) o.trim()}
                  .where((o) => o.isNotEmpty && !o.toLowerCase().startsWith('opciones')).toList()
              : const <String>[];
          final tipo = opciones.length > 1 ? TipoCampo.opciones
              : TipoCampo.values.where((x) => x != TipoCampo.opciones && x.name == t).firstOrNull ?? TipoCampo.texto;
          final campos = crudas.last.$3;
          var id = identificador(p[0]);
          if (_reservadas.contains(id)) id = '${id}Dato';
          if (id.isEmpty || campos.length >= 14 || campos.any((c) => c.id == id)) continue;
          campos.add(Campo(p[0], id, tipo, obligatorio: p.length > 2 && p[2].startsWith('oblig'), opciones: opciones));
      }
    }
    final nombres = <String, String>{}; // identificador → clase
    for (final (n, _, c) in crudas) {
      final id = identificador(n);
      if (id.isNotEmpty && c.isNotEmpty && !nombres.containsKey(id)) nombres[id] = _clase(id);
    }
    final out = <Entidad>[];
    for (final (n, padre, campos) in crudas) {
      final id = identificador(n), clase = nombres[id];
      if (clase == null || out.any((e) => e.clase == clase)) continue;
      final p = padre == null ? null : nombres[identificador(padre)] ?? nombres[identificador(singular(padre))];
      // Sin algo que la nombre, una lista de registros no se puede leer. Y el
      // dato que ya da la relación no se escribe a mano otra vez.
      final propios = campos.where((c) => p == null || c.nombre.toLowerCase() != padre!.toLowerCase()).toList();
      if (propios.isEmpty) continue;
      if (!propios.any((c) => c.obligatorio)) {
        final i = propios.indexWhere((c) => c.tipo == TipoCampo.texto);
        if (i >= 0) propios[i] = Campo(propios[i].nombre, propios[i].id, propios[i].tipo, obligatorio: true);
      }
      out.add(Entidad(_mayuscula(n), clase, id, p == clase ? null : p, propios));
    }
    // Un hijo cuyo padre se quedó fuera, o un círculo, pasa a ir por su cuenta.
    bool llega(Entidad e) {
      var x = e;
      for (var i = 0; i < 6; i++) {
        if (x.padre == null) return true;
        x = out.firstWhere((y) => y.clase == x.padre);
      }
      return false;
    }

    final buenas = [for (final e in out) llega(e) ? e : Entidad(e.nombre, e.clase, e.id, null, e.campos)];
    return buenas.isEmpty ? null : AppDatos(_mayuscula(titulo), buenas, pdf: pidePdf(encargo));
  }

  static const _reservadas = {'id', 'titulo', 'coincide', 'aJson', 'deJson', 'class', 'var', 'final', 'const', 'in', 'is', 'do',
    'for', 'if', 'new', 'this', 'null', 'true', 'false', 'enum', 'default', 'hashCode', 'runtimeType', 'toString', 'super', 'set',
    'get', 'case', 'late', 'with', 'void', 'return', 'switch', 'assert', 'extends', 'static', 'import', 'part', 'show', 'on'};
  static const _sinTilde = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n', 'Á': 'A', 'É': 'E', 'Í': 'I', 'Ó': 'O', 'Ú': 'U', 'Ñ': 'N'};

  /// «Fecha de nacimiento» → `fechaNacimiento`.
  static String identificador(String s) {
    final w = s.split('').map((c) => _sinTilde[c] ?? c).join().split(RegExp(r'[^A-Za-z0-9]+'))
        .where((x) => x.isNotEmpty && !const {'de', 'del', 'la', 'el', 'los', 'las', 'y'}.contains(x.toLowerCase())).toList();
    if (w.isEmpty) return '';
    final r = w.first.toLowerCase() + w.skip(1).map((x) => x[0].toUpperCase() + x.substring(1).toLowerCase()).join();
    return RegExp(r'^\d').hasMatch(r) ? 'n$r' : r;
  }

  static String _mayuscula(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
  // Nombres que ya usan Dart o Flutter: una clase igual no compila.
  static const _ocupadas = {'Text', 'Form', 'Row', 'Column', 'Card', 'Image', 'Icon', 'Table', 'List', 'Map', 'Set', 'Object', 'Function', 'Type',
    'Repositorio', 'Almacen', 'App', 'Inicio', 'Element', 'State', 'Color', 'Banner', 'Material', 'Radio', 'Switch', 'Record', 'Enum'};
  static String _clase(String id) {
    final c = _mayuscula(id);
    return _ocupadas.contains(c) ? '${c}Dato' : c;
  }

  /// Plural en español de un nombre de una o dos palabras.
  static String plural(String s) => s.split(' ').indexed.map((e) {
        final w = e.$2;
        if (RegExp(r'^(de|del|la|el|los|las|y|a)$', caseSensitive: false).hasMatch(w) ||
            s.split(' ').take(e.$1).any((x) => x == 'de' || x == 'del')) {
          return w;
        }
        if (RegExp(r'[aeiouáéó]$').hasMatch(w)) return '${w}s';
        if (w.endsWith('z')) return '${w.substring(0, w.length - 1)}ces';
        if (RegExp(r'ión$').hasMatch(w)) return '${w.substring(0, w.length - 2)}ones';
        return w.endsWith('s') ? w : '${w}es';
      }).join(' ');
  static String singular(String s) => s.endsWith('ciones') ? '${s.substring(0, s.length - 4)}ón'
      : s.endsWith('ces') ? '${s.substring(0, s.length - 3)}z' : RegExp(r'[^aeiou]es$').hasMatch(s) ? s.substring(0, s.length - 2)
      : s.replaceFirst(RegExp(r's$'), '');

  /// Datos que la persona enumera («con nombre, documento y edad») y que no
  /// están en el diseño.
  List<String> faltan(String encargo) {
    String raiz(String x) {
      final i = identificador(x).toLowerCase();
      return i.length > 5 ? i.substring(0, 5) : i;
    }
    final hay = {
      for (final e in entidades) ...[
        raiz(e.nombre), for (final w in e.nombre.split(' ')) raiz(w),
        for (final c in e.campos) for (final w in [c.nombre, ...c.nombre.split(' ')]) raiz(w),
      ]
    };
    final out = <String>[];
    for (final m in RegExp(r'\b(?:con|campos?|datos?|incluye|tiene|guarda)\b:?\s+([^.;:\n(]+)', caseSensitive: false).allMatches(encargo)) {
      final partes = m[1]!.split(RegExp(r',|\s+[ye]\s+'));
      if (partes.length < 3) continue; // no es una lista
      for (final x in partes) {
        final t = x.trim().replaceFirst(RegExp(r'^(su|sus|el|la|los|las|un|una)\s+', caseSensitive: false), '');
        if (t.isEmpty || t.split(' ').length > 4 || _oficio.hasMatch(t)) continue;
        if (![t, ...t.split(' ')].any((w) => w.length > 2 && hay.contains(raiz(w)))) out.add(t);
      }
    }
    return out;
  }
  static final _oficio = RegExp(r'naveg|formular|almacen|persist|pdf|datos|local|interfaz|pantalla|buscador|b[uú]squeda|prueba|sint[eé]tic|lista|editar|borrar|crear', caseSensitive: false);

  List<Entidad> get raices => entidades.where((e) => e.padre == null).toList();
  Iterable<Entidad> hijas(Entidad e) => entidades.where((x) => x.padre == e.clase);

  /// Todos los archivos de la app.
  Map<String, String> archivos() => PiezasApp(this).archivos();

  /// Lo que se va a construir, para enseñarlo antes.
  String get resumen => [
        titulo,
        for (final e in entidades)
          '· ${e.nombre}${e.padre == null ? '' : ' (de ${entidades.firstWhere((x) => x.clase == e.padre).nombre})'}: '
              '${e.campos.map((c) => c.nombre + (c.obligatorio ? '*' : '')).join(', ')}',
        if (pdf) '· Informe en PDF de cada ${raices.map((e) => e.nombre.toLowerCase()).join(' y ')}',
      ].join('\n');
}
