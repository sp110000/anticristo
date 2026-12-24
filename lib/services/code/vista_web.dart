// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/vista_web.dart
//
// Prepara una página del proyecto para verla. En el navegador y en Android la
// página va entera en un documento (dentro de un marco sin origen no se pueden
// pedir archivos); en escritorio la sirve [ServidorVista] tal cual.

import 'dart:convert';

import 'package:markdown/markdown.dart' as md;
import 'package:path/path.dart' as p;

import 'ejecucion.dart';
import 'repository.dart';

class VistaWeb {
  /// Lo único que puede hacer la página: nada de red ni de salir a otro sitio.
  static const politica = "sandbox allow-scripts allow-forms allow-modals allow-pointer-lock; "
      "default-src 'none'; script-src 'unsafe-inline' 'unsafe-eval' data: blob:; "
      "style-src 'unsafe-inline' data: blob:; img-src data: blob:; font-src data: blob:; "
      "media-src data: blob:; connect-src data: blob:; worker-src blob: data:; "
      "form-action 'none'; base-uri 'none'";

  static final _html = RegExp(r'\.x?html?$', caseSensitive: false);
  static final _js = RegExp(r'\.[cm]?js$', caseSensitive: false);
  static final _modulo = RegExp(r'^\s*(import\b(?!\s*\()|export\b)', multiLine: true);

  static bool esPagina(String n) => _html.hasMatch(n);

  /// Páginas del proyecto que se pueden ver, la más probable primero.
  /// [conJs]: también los guiones sueltos, donde no hay Node que los ejecute.
  static List<Arranque> paginas(LocalRepo repo, {String? abierto, required bool conJs}) {
    final n = repo.files.names;
    int peso(String x) =>
        (x == abierto ? -1000 : 0) +
        (RegExp(r'(^|/)index\.html?$').hasMatch(x) ? 0 : 10) +
        '/'.allMatches(x).length * 3 +
        (Proteccion.esPrueba(x) ? 100 : 0);
    // Una página de Vite o similar no funciona sin su compilador.
    bool compilada(String x) => RegExp(r'''<script[^>]+src=["'][^"']+\.(tsx?|jsx|vue|svelte)["']''')
        .hasMatch(repo.files.contents(x));
    final paginas = n.where((x) => esPagina(x) && !compilada(x)).toList()
      ..sort((a, b) => peso(a).compareTo(peso(b)));
    final js = [
      if (abierto != null && _js.hasMatch(abierto) && n.contains(abierto) && !Proteccion.esPrueba(abierto)) abierto,
      ...n.where((x) => RegExp(r'(^|/)(main|index|app|juego|game)\.[cm]?js$').hasMatch(x)),
    ];
    return [
      for (final x in paginas) Arranque('Página · $x', archivo: x, pagina: true),
      if (abierto != null && RegExp(r'\.(svg|md|markdown)$', caseSensitive: false).hasMatch(abierto) && n.contains(abierto))
        Arranque('Vista · $abierto', archivo: abierto, pagina: true),
      if (conJs) for (final x in js.toSet()) Arranque('JavaScript · $x', archivo: x, pagina: true),
    ];
  }

  static const _tipos = {
    'html': 'text/html', 'htm': 'text/html', 'css': 'text/css', 'js': 'text/javascript',
    'mjs': 'text/javascript', 'cjs': 'text/javascript', 'json': 'application/json',
    'svg': 'image/svg+xml', 'png': 'image/png', 'jpg': 'image/jpeg', 'jpeg': 'image/jpeg',
    'gif': 'image/gif', 'webp': 'image/webp', 'avif': 'image/avif', 'ico': 'image/x-icon',
    'bmp': 'image/bmp', 'mp3': 'audio/mpeg', 'wav': 'audio/wav', 'ogg': 'audio/ogg',
    'm4a': 'audio/mp4', 'mp4': 'video/mp4', 'webm': 'video/webm', 'ttf': 'font/ttf',
    'otf': 'font/otf', 'woff': 'font/woff', 'woff2': 'font/woff2', 'wasm': 'application/wasm',
    'xml': 'text/xml', 'txt': 'text/plain', 'csv': 'text/csv', 'md': 'text/markdown',
  };
  static String tipo(String n) =>
      _tipos[p.posix.extension(n).replaceFirst('.', '').toLowerCase()] ?? 'text/plain';

  /// Documento de una vista que no es una página por sí misma.
  static String? envoltorio(LocalRepo repo, String ruta) {
    final texto = repo.files.contents(ruta);
    const e = HtmlEscape();
    if (RegExp(r'\.svg$', caseSensitive: false).hasMatch(ruta)) {
      return '<!doctype html><meta charset="utf-8"><body style="margin:0;display:grid;place-items:center;min-height:100vh">'
          '<img style="max-width:100vw;max-height:100vh" src="/${e.convert(ruta)}">';
    }
    if (RegExp(r'\.(md|markdown)$', caseSensitive: false).hasMatch(ruta)) {
      return '<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">'
          '<body style="font:16px/1.6 system-ui;max-width:46rem;margin:auto;padding:1rem">'
          '${md.markdownToHtml(texto, extensionSet: md.ExtensionSet.gitHubWeb)}';
    }
    if (_js.hasMatch(ruta)) {
      final cabeza = '<!doctype html><meta charset="utf-8"><title>${e.convert(ruta)}</title><body>';
      if (_modulo.hasMatch(texto) || ruta.endsWith('.mjs')) {
        return '$cabeza<script type="module" src="/${e.convert(ruta)}"></script>';
      }
      final fuentes = {
        for (final n in repo.files.names)
          if (RegExp(r'\.(c?js|json)$').hasMatch(n)) n: repo.files.contents(n)
      };
      return '$cabeza<script>${_guionSeguro('($_commonJs)(${jsonEncode(fuentes)},${jsonEncode(ruta)})')}</script>';
    }
    return null;
  }

  /// `require` entre archivos del proyecto, para guiones de Node sencillos.
  static const _commonJs = r'''function(F,ent){
var C={};
function busca(r,de){
 if(!/^\.{0,2}\//.test(r))throw Error('El módulo «'+r+'» no está disponible en la vista previa.');
 var s=(r[0]==='/'?r:de.split('/').slice(0,-1).join('/')+'/'+r).split('/'),o=[];
 s.forEach(function(x){if(x==='..')o.pop();else if(x&&x!=='.')o.push(x)});
 var b=o.join('/'),k=[b,b+'.js',b+'.cjs',b+'.json',b+'/index.js'].find(function(x){return x in F});
 if(!k)throw Error('No existe '+b);return k;
}
var P={argv:['node',ent],env:{},platform:'browser',cwd:function(){return '/'},exit:function(n){throw {salida:n||0}},
 nextTick:queueMicrotask,stdout:{write:function(t){console.log(String(t).replace(/\n$/,''))}},on:function(){}};
function carga(k){
 if(C[k])return C[k].exports;
 var m=C[k]={exports:{}};
 if(/\.json$/.test(k))return m.exports=JSON.parse(F[k]);
 Function('require','module','exports','__filename','__dirname','process',F[k].replace(/^#!.*/,'')+'\n//# sourceURL='+k)
  (Object.assign(function(r){return carga(busca(r,k))},{main:C[ent]}),m,m.exports,k,k.split('/').slice(0,-1).join('/'),P);
 return m.exports;
}
try{carga(ent)}catch(e){if(!e||e.salida===undefined)throw e}
}''';

  static String _guionSeguro(String js) =>
      js.replaceAll(RegExp(r'</(script)', caseSensitive: false), r'<\/script').replaceAll('<!--', r'<\!--');

  /// Consola y errores hacia la app. [canal]: función que recibe el mensaje.
  static String _guion(String canal) => '''(function(){
var enviar=$canal;
function t(x){try{if(x instanceof Error)return x.stack&&x.stack.indexOf(x.message)>=0?x.stack:x+(x.stack?'\\n'+x.stack:'');
 if(typeof x==='object'&&x!==null)return JSON.stringify(x);return String(x)}catch(e){return String(x)}}
['log','info','debug','warn','error'].forEach(function(n){var o=console[n];console[n]=function(){
 enviar({nivel:n,texto:Array.prototype.map.call(arguments,t).join(' ')});o.apply(console,arguments)}});
addEventListener('error',function(e){if(e.target&&e.target!==window){
  var u=e.target.src||e.target.href;if(u)enviar({nivel:'error',texto:'No se pudo cargar '+String(u).slice(0,200)});return}
 enviar({nivel:'error',texto:(e.error&&e.error.stack&&e.error.stack.indexOf(e.message.replace(/^Uncaught /,''))>=0?e.error.stack:e.message)+
  (e.filename&&e.filename.slice(0,5)!=='data:'?'\\n  en '+e.filename+':'+e.lineno:'')})},true);
addEventListener('unhandledrejection',function(e){enviar({nivel:'error',texto:'Promesa rechazada: '+t(e.reason)})});
addEventListener('securitypolicyviolation',function(e){if(/^https?:/.test(e.blockedURI))
 enviar({nivel:'warn',texto:'La vista previa no tiene internet: '+e.blockedURI.slice(0,200)})});
try{localStorage.length}catch(e){['localStorage','sessionStorage'].forEach(function(n){var m=new Map();
 var a={getItem:function(k){k=String(k);return m.has(k)?m.get(k):null},setItem:function(k,v){m.set(String(k),String(v))},
 removeItem:function(k){m.delete(String(k))},clear:function(){m.clear()},key:function(i){return Array.from(m.keys())[i]||null}};
 Object.defineProperty(window,n,{value:new Proxy(a,{get:function(o,k){return k==='length'?m.size:k in o?o[k]:typeof k==='string'&&m.has(k)?m.get(k):undefined},
 set:function(o,k,v){m.set(String(k),String(v));return true},deleteProperty:function(o,k){m.delete(String(k));return true}})})})}
})();''';

  /// Para [ServidorVista]: la página avisa por HTTP y se recarga al cambiar.
  static String guionServidor(int version) => '${_guion("function(m){fetch('/__anticristo/consola',{method:'POST',body:JSON.stringify(m),keepalive:true}).catch(function(){})}")}'
      '(function(){var v=$version;setInterval(function(){fetch("/__anticristo/version").then(function(r){return r.text()})'
      '.then(function(n){if(+n!==v)location.reload()}).catch(function(){})},700)})();';

  static String inyectar(String html, String guion) {
    final s = '<script>${_guionSeguro(guion)}</script>';
    final m = RegExp(r'<head[^>]*>|<html[^>]*>|<!doctype[^>]*>', caseSensitive: false)
        .allMatches(html)
        .fold<RegExpMatch?>(null, (a, b) => b.start < 4000 ? b : a);
    return m == null ? '$s$html' : html.replaceRange(m.end, m.end, s);
  }

  static String resolver(String de, String ruta) {
    final u = ruta.split(RegExp(r'[?#]')).first;
    String limpia;
    try {
      limpia = Uri.decodeFull(u);
    } catch (_) {
      limpia = u;
    }
    return p.posix.normalize(limpia.startsWith('/')
        ? limpia.substring(1)
        : p.posix.join(p.posix.dirname(de), limpia));
  }

  /// La página con todo dentro. [nativo]: la muestra un WebView, que ya enseña
  /// su consola y avisa de los enlaces.
  static String empaquetar(LocalRepo repo, String ruta, {bool nativo = false}) =>
      _Paquete(repo, ruta, nativo).documento();
}

class _Paquete {
  final LocalRepo repo;
  final String ruta;
  final bool nativo;
  _Paquete(this.repo, this.ruta, this.nativo);

  static final _local = RegExp(r'^(?!([a-z][a-z0-9+.\-]*:|//|#))', caseSensitive: false);
  static final _importa = RegExp(
      r'''((?:^|[;}\s])(?:import|export)\s*(?:[\w$*{}\s,]*?\sfrom\s*|[{*][^'"`;]*?from\s*)?|\bimport\s*\(\s*)(["'])([^"'\n]+)\2''');
  final _modulos = <String, String>{};

  String? _texto(String n) => repo.files.names.contains(n) ? repo.files.contents(n) : null;

  String? _datos(String n) {
    final t = _texto(n);
    final b = t != null ? utf8.encode(t) : repo.recurso(n);
    return b == null ? null : 'data:${VistaWeb.tipo(n)};base64,${base64Encode(b)}';
  }

  String _js(String n, String codigo) =>
      'data:text/javascript;charset=utf-8;base64,${base64Encode(utf8.encode('$codigo\n//# sourceURL=$n'))}';

  String _css(String n, String css, [Set<String>? vistos]) {
    vistos ??= {n};
    css = css.replaceAllMapped(
        RegExp(r'''@import\s+(?:url\(\s*)?["']?([^"')\s;]+)["']?\s*\)?\s*([^;]*);'''), (m) {
      final d = VistaWeb.resolver(n, m[1]!);
      final t = _local.hasMatch(m[1]!) ? _texto(d) : null;
      if (t == null || !vistos!.add(d)) return '';
      final dentro = _css(d, t, vistos);
      return m[2]!.trim().isEmpty ? dentro : '@media ${m[2]} {$dentro}';
    });
    return css.replaceAllMapped(RegExp(r'''url\(\s*(["']?)([^"')]+)\1\s*\)'''), (m) {
      final d = _local.hasMatch(m[2]!) ? _datos(VistaWeb.resolver(n, m[2]!)) : null;
      return d == null ? m[0]! : 'url("$d")';
    });
  }

  /// Los `import` relativos pasan a nombres fijos del mapa de importación.
  String _modulo(String n, String codigo) => codigo.replaceAllMapped(_importa, (m) {
        if (!RegExp(r'^\.{0,2}/').hasMatch(m[3]!)) return m[0]!;
        final d = VistaWeb.resolver(n, m[3]!);
        final t = _texto(d);
        if (t == null) return m[0]!;
        if (!_modulos.containsKey(d)) {
          _modulos[d] = '';
          _modulos[d] = _js(d, _modulo(d, d.endsWith('.json') ? 'export default $t' : t));
        }
        return '${m[1]}${m[2]}vista:/$d${m[2]}';
      });

  static String? _attr(String etiqueta, String nombre) {
    final m = RegExp('\\s$nombre\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\'|([^\\s>]+))', caseSensitive: false)
        .firstMatch(etiqueta);
    return m == null ? null : m[1] ?? m[2] ?? m[3];
  }

  static String _pon(String etiqueta, String nombre, String valor) => etiqueta.replaceFirstMapped(
      RegExp('(\\s$nombre\\s*=\\s*)(?:"[^"]*"|\'[^\']*\'|[^\\s>]+)', caseSensitive: false),
      (m) => '${m[1]}"$valor"');

  String documento() {
    var html = VistaWeb.envoltorio(repo, ruta) ?? repo.files.contents(ruta);
    html = html.replaceAllMapped(
        RegExp(r'(<script\b[^>]*>)([\s\S]*?)(</script\s*>)', caseSensitive: false), (m) {
      final et = m[1]!, src = _attr(et, 'src');
      final modulo = _attr(et, 'type') == 'module';
      if (src == null) {
        return modulo ? '$et${VistaWeb._guionSeguro(_modulo(ruta, m[2]!))}${m[3]}' : m[0]!;
      }
      if (!_local.hasMatch(src)) return m[0]!;
      final d = VistaWeb.resolver(ruta, src), t = _texto(d);
      return t == null ? m[0]! : '${_pon(et, 'src', _js(d, modulo ? _modulo(d, t) : t))}${m[3]}';
    });
    html = html.replaceAllMapped(RegExp(r'(<style\b[^>]*>)([\s\S]*?)(</style>)', caseSensitive: false),
        (m) => '${m[1]}${_css(ruta, m[2]!)}${m[3]}');
    html = html.replaceAllMapped(
        RegExp(r'<(link|img|source|video|audio|image|input|track|embed|object|use)\b[^>]*>', caseSensitive: false), (m) {
      var et = m[0]!;
      final href = _attr(et, 'href');
      if (m[1]!.toLowerCase() == 'link' && href != null && _local.hasMatch(href)) {
        final d = VistaWeb.resolver(ruta, href);
        if ((_attr(et, 'rel') ?? '').toLowerCase().contains('stylesheet')) {
          final t = _texto(d);
          final media = _attr(et, 'media');
          return t == null ? et : '<style${media == null ? '' : ' media="$media"'}>${_css(d, t)}</style>';
        }
        final datos = _datos(d);
        return datos == null ? et : _pon(et, 'href', datos);
      }
      for (final a in ['src', 'poster', 'data']) {
        final v = _attr(et, a);
        if (v == null || v.isEmpty || !_local.hasMatch(v)) continue;
        final datos = _datos(VistaWeb.resolver(ruta, v));
        if (datos != null) et = _pon(et, a, datos);
      }
      return et;
    });

    // Archivos que el código pide por su nombre mientras corre.
    final todo = [for (final n in repo.files.names) repo.files.contents(n)].join('\n');
    final sueltos = <String, String>{};
    var libre = 24000000;
    for (final n in {...repo.files.names, ...repo.nombresRecursos}) {
      if (RegExp(r'\.(m?js|cjs|css|x?html?|ts|tsx|jsx|dart|py|md)$').hasMatch(n)) continue;
      if (!todo.contains(p.posix.basename(n))) continue;
      final d = _datos(n);
      if (d == null || (libre -= d.length) < 0) continue;
      sueltos[n] = d;
    }
    final mapa = _modulos.isEmpty
        ? ''
        : '<script type="importmap">${jsonEncode({
            'imports': {for (final e in _modulos.entries) 'vista:/${e.key}': e.value}
          })}</script>';
    final canal = nativo ? 'function(){}' : "function(m){m.anticristo=1;parent.postMessage(m,'*')}";
    html = VistaWeb.inyectar(html,
        '${VistaWeb._guion(canal)}($_archivos)(${jsonEncode(sueltos)},${jsonEncode(ruta)},$nativo);');
    // El mapa tiene que ir antes que cualquier módulo.
    final i = html.indexOf('</script>') + 9;
    return html.replaceRange(i, i, mapa);
  }

  /// `fetch`, XHR, imágenes y enlaces que apuntan a archivos del proyecto.
  static const _archivos = r'''function(A,ruta,nativo){
function busca(u){
 u=String(u);if(/^(data|blob|https?|\/\/)/i.test(u)&&!/^https:\/\/vista\.invalid\//.test(u))return null;
 u=u.replace(/^https:\/\/vista\.invalid/,'').split(/[?#]/)[0];
 var s=(u[0]==='/'?u:ruta.split('/').slice(0,-1).join('/')+'/'+u).split('/'),o=[];
 s.forEach(function(x){if(x==='..')o.pop();else if(x&&x!=='.')o.push(x)});
 try{return decodeURIComponent(o.join('/'))}catch(e){return o.join('/')}
}
var f0=window.fetch;
window.fetch=function(q,o){var k=busca(q&&q.url||q);if(k===null)return f0(q,o);
 return k in A?f0(A[k]):Promise.resolve(new Response('No existe',{status:404}))};
var ab=XMLHttpRequest.prototype.open;
XMLHttpRequest.prototype.open=function(){var a=[].slice.call(arguments),k=busca(a[1]);
 if(k!==null&&k in A)a[1]=A[k];return ab.apply(this,a)};
[HTMLImageElement,HTMLMediaElement,HTMLSourceElement].forEach(function(C){
 var d=Object.getOwnPropertyDescriptor(C.prototype,'src');
 Object.defineProperty(C.prototype,'src',{get:d.get,set:function(v){var k=busca(v);d.set.call(this,k!==null&&A[k]||v)}});
 var s=C.prototype.setAttribute;
 C.prototype.setAttribute=function(n,v){var k=n==='src'?busca(v):null;s.call(this,n,k!==null&&A[k]||v)}});
var Au=window.Audio;window.Audio=function(u){var a=new Au();if(u)a.src=u;return a};
if(!nativo)addEventListener('click',function(e){
 var a=e.target.closest&&e.target.closest('a[href]');if(!a||e.defaultPrevented)return;
 var h=a.getAttribute('href');if(h[0]==='#'||/^javascript:/i.test(h))return;
 e.preventDefault();var k=busca(h);
 parent.postMessage(k===null?{anticristo:1,nivel:'warn',texto:'La vista previa no tiene internet: '+h}:{anticristo:1,ir:k},'*')});
}''';
}
