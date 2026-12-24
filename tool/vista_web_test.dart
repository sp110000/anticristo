// Prepara las páginas de `tool/vista_web_test.cjs` (ver scripts/vista_web_test.sh).
import 'dart:io';
import 'dart:typed_data';

import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/vista_web.dart';

void main(List<String> a) {
  final r = MemoryRepo({
    'index.html': '''<!doctype html><html><head><link rel="stylesheet" href="css/a.css"></head><body>
<p id="t">…</p><img id="i" src="img/p.svg"><a id="e" href="otra.html">Otra</a>
<script src="js/clasico.js"></script>
<script type="module">
import {saludo} from './js/m.js';
document.getElementById('t').textContent = saludo('Ñandú');
localStorage.setItem('k', '1');
const d = await (await fetch('datos.json')).json();
console.log('datos', d.n, localStorage.getItem('k'), clasico);
const {tarde} = await import('./js/tarde.js');
console.log('tarde', tarde);
let fuera = 'bloqueado';
try { await fetch('https://example.com/'); fuera = 'ABIERTO'; } catch {}
console.log('red', fuera);
let app = 'aislada';
try { parent.document.title; app = 'ABIERTA'; } catch {}
console.log('app', app);
try { await caches.keys(); console.log('cache ABIERTA'); } catch { console.log('cache cerrada'); }
new Function('return 1')();
console.log('listo');
throw new Error('a propósito');
</script></body></html>''',
    'otra.html': '<h1>Otra</h1><script>console.log("en otra")</script>',
    'css/a.css': '@import "b.css"; #t{background:url(../img/p.svg)}',
    'css/b.css': '#t{color:rgb(1, 2, 3)}',
    'js/clasico.js': 'window.clasico = "clásico";',
    'js/m.js': "import {hola} from './hola.js';\nexport const saludo = (n) => hola + ', ' + n;",
    'js/hola.js': "export const hola = 'Hola';",
    'js/tarde.js': 'export const tarde = 7;',
    'img/p.svg': '<svg xmlns="http://www.w3.org/2000/svg" width="9" height="7"/>',
    'datos.json': '{"n": 42}',
    'main.js': 'const {x} = require("./lib/x"); console.log("node", x, process.argv.length);',
    'lib/x.js': 'module.exports = {x: 5};',
  }, recursos: {'img/x.png': Uint8List(3)});
  for (final n in ['index.html', 'otra.html', 'main.js']) {
    File('${a[0]}/$n.vista').writeAsStringSync(VistaWeb.empaquetar(r, n));
  }
  File('${a[0]}/politica').writeAsStringSync(VistaWeb.politica);
}
