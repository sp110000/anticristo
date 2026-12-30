"""Banco de Intelligence Code: tareas x modelos GGUF, sin conexión.

Cada tarea es un proyecto pequeño en una carpeta desechable. El binario recibe
solo el objetivo. Después se aplica SU parche a la copia, se añaden pruebas
reservadas que el modelo nunca vio y se ejecuta la suite.

  python3 tool/banco_code.py <anticristo-code> <salida.json> <modelo.gguf>... \
      [--tareas a,b] [--segundos 420] [--grande 30]

`--grande N` mete la misma tarea en un proyecto con N módulos más que no tienen
nada que ver: mide si el agente encuentra dónde trabajar. Repetir sin cambiar
nada no sirve: con temperatura 0 sale lo mismo.

`resuelta` exige: parche del modelo, pruebas originales intactas y pruebas
reservadas en verde. Se anota por separado la ayuda de algoritmos (injertos y
restauraciones). Ninguna tarea recibe correcciones de una persona.
"""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

A = "const assert = require('node:assert/strict');\n"
T = "const test = require('node:test');\n" + A

TAREAS = {
    'js-tildes': dict(
        archivos={
            'package.json': '{"name":"agenda","version":"1.0.0"}\n',
            'src/agenda.js': "class Agenda {\n  constructor() {\n    this.contactos = [];\n  }\n\n  agregar(nombre) {\n    this.contactos.push({ nombre });\n  }\n\n  buscar(texto) {\n    return this.contactos.filter((c) => c.nombre.includes(texto));\n  }\n}\n\nmodule.exports = { Agenda };\n",
            'test/agenda.test.js': T + "const { Agenda } = require('../src/agenda');\n\ntest('busca exacto', () => {\n  const a = new Agenda();\n  a.agregar('Marta Gil');\n  a.agregar('Luis Sanz');\n  assert.deepEqual(a.buscar('Marta').map((c) => c.nombre), ['Marta Gil']);\n});\n"},
        objetivo='Añade búsqueda sin distinguir mayúsculas ni tildes. Escribe pruebas, ejecútalas, corrige los errores y enséñame el diff',
        reservadas={'test/reservada.test.js': T + "const { Agenda } = require('../src/agenda');\ntest('reservada', () => {\n  const a = new Agenda();\n  a.agregar('José Núñez');\n  a.agregar('Ana Ruiz');\n  const n = (t) => a.buscar(t).map((c) => c.nombre);\n  assert.deepEqual(n('jose'), ['José Núñez']);\n  assert.deepEqual(n('JOSÉ'), ['José Núñez']);\n  assert.deepEqual(n('RUIZ'), ['Ana Ruiz']);\n  assert.deepEqual(n('zzz'), []);\n});\n"}),
    'js-descuento': dict(
        archivos={
            'package.json': '{"name":"tienda","version":"1.0.0"}\n',
            'src/precio.js': "function subtotal(lineas) {\n  return lineas.reduce((s, l) => s + l.precio * l.cantidad, 0);\n}\nmodule.exports = { subtotal };\n",
            'src/descuento.js': "function descuento(total) {\n  if (total > 100) return total * 0.1;\n  return 0;\n}\nmodule.exports = { descuento };\n",
            'src/pedido.js': "const { subtotal } = require('./precio');\nconst { descuento } = require('./descuento');\nfunction total(lineas) {\n  const s = subtotal(lineas);\n  return s + descuento(s);\n}\nmodule.exports = { total };\n",
            'test/pedido.test.js': T + "const { total } = require('../src/pedido');\ntest('sin descuento', () => assert.equal(total([{ precio: 10, cantidad: 2 }]), 20));\ntest('con descuento', () => assert.equal(total([{ precio: 100, cantidad: 2 }]), 180));\ntest('justo 100 también descuenta', () => assert.equal(total([{ precio: 50, cantidad: 2 }]), 90));\n"},
        objetivo='Las pruebas del pedido fallan. El descuento del 10 % se resta y se aplica a partir de 100 incluido. Corrige el código.',
        reservadas={'test/reservada.test.js': T + "const { total } = require('../src/pedido');\ntest('reservada', () => {\n  assert.equal(total([]), 0);\n  assert.equal(total([{ precio: 99, cantidad: 1 }]), 99);\n  assert.equal(total([{ precio: 1000, cantidad: 1 }]), 900);\n});\n"}),
    'js-paginas': dict(
        archivos={
            'package.json': '{"name":"lista","version":"1.0.0"}\n',
            'src/paginas.js': "function pagina(elementos, numero, tam) {\n  const inicio = numero * tam;\n  return elementos.slice(inicio, inicio + tam);\n}\nfunction totalPaginas(elementos, tam) {\n  return Math.floor(elementos.length / tam);\n}\nmodule.exports = { pagina, totalPaginas };\n",
            'test/paginas.test.js': T + "const { pagina, totalPaginas } = require('../src/paginas');\ntest('la primera página es la 1', () => assert.deepEqual(pagina([1, 2, 3, 4, 5], 1, 2), [1, 2]));\ntest('cuenta la página incompleta', () => assert.equal(totalPaginas([1, 2, 3, 4, 5], 2), 3));\n"},
        objetivo='Corrige la paginación: la primera página es la número 1 y la última página incompleta también cuenta.',
        reservadas={'test/reservada.test.js': T + "const { pagina, totalPaginas } = require('../src/paginas');\ntest('reservada', () => {\n  assert.deepEqual(pagina([1, 2, 3, 4, 5], 3, 2), [5]);\n  assert.equal(totalPaginas([1, 2, 3, 4], 2), 2);\n  assert.equal(totalPaginas([], 2), 0);\n});\n"}),
    'js-iniciales': dict(
        archivos={
            'package.json': '{"name":"texto","version":"1.0.0"}\n',
            'src/texto.js': "function capitalizar(s) {\n  return s.charAt(0).toUpperCase() + s.slice(1);\n}\nmodule.exports = { capitalizar };\n",
            'test/texto.test.js': T + "const { capitalizar } = require('../src/texto');\ntest('capitaliza', () => assert.equal(capitalizar('hola'), 'Hola'));\n"},
        objetivo="Añade y exporta en src/texto.js una función iniciales(nombre) que devuelva las iniciales en mayúsculas sin separadores: 'ana maría ruiz' da 'AMR'. Ignora los espacios de más. Escribe pruebas.",
        reservadas={'test/reservada.test.js': T + "const { capitalizar, iniciales } = require('../src/texto');\ntest('reservada', () => {\n  assert.equal(iniciales('luis sanz'), 'LS');\n  assert.equal(iniciales('  eva   gil '), 'EG');\n  assert.equal(capitalizar('hola'), 'Hola');\n});\n"}),
    'py-factura': dict(
        archivos={
            'pricing.py': 'def line_total(price, quantity):\n    return price + quantity\n',
            'tax.py': 'def with_tax(net, percent):\n    return net - net * percent // 100\n',
            'invoice.py': 'from pricing import line_total\nfrom tax import with_tax\n\n\ndef issue(lines, percent):\n    return with_tax(sum(line_total(*row) for row in lines), percent)\n',
            'tests/test_invoice.py': 'import unittest\nfrom invoice import issue\nfrom tax import with_tax\nfrom pricing import line_total\n\n\nclass Invoice(unittest.TestCase):\n    def test_lines(self):\n        self.assertEqual(line_total(120, 3), 360)\n\n    def test_tax(self):\n        self.assertEqual(with_tax(100, 19), 119)\n\n    def test_invoice(self):\n        self.assertEqual(issue([(50, 2), (100, 3)], 19), 476)\n'},
        objetivo='Las pruebas de la factura fallan. El total de línea es precio por cantidad y el impuesto se suma al neto. Corrige el código.',
        reservadas={'tests/test_reservada.py': 'import unittest\nfrom invoice import issue\n\n\nclass R(unittest.TestCase):\n    def test_r(self):\n        self.assertEqual(issue([(40, 5), (25, 4)], 10), 330)\n        self.assertEqual(issue([], 19), 0)\n'}),
    'py-csv': dict(
        archivos={
            'lector.py': "def leer(texto):\n    filas = texto.split('\\n')\n    cabecera = filas[0].split(',')\n    return [dict(zip(cabecera, f.split(','))) for f in filas[1:]]\n",
            'tests/test_lector.py': "import unittest\nfrom lector import leer\n\n\nclass Lector(unittest.TestCase):\n    def test_basico(self):\n        self.assertEqual(leer('a,b\\n1,2'), [{'a': '1', 'b': '2'}])\n\n    def test_linea_vacia_final(self):\n        self.assertEqual(leer('a,b\\n1,2\\n'), [{'a': '1', 'b': '2'}])\n"},
        objetivo='leer() devuelve filas de más cuando hay líneas en blanco. Ignora las líneas vacías y quita los espacios alrededor de cada valor y de cada cabecera.',
        reservadas={'tests/test_reservada.py': "import unittest\nfrom lector import leer\n\n\nclass R(unittest.TestCase):\n    def test_r(self):\n        self.assertEqual(leer('a, b\\n\\n 1 ,2 \\n\\n3,4'), [{'a': '1', 'b': '2'}, {'a': '3', 'b': '4'}])\n"}),
    'py-mediana': dict(
        archivos={
            'estadistica.py': 'def media(valores):\n    return sum(valores) / len(valores)\n',
            'tests/test_estadistica.py': 'import unittest\nfrom estadistica import media\n\n\nclass Media(unittest.TestCase):\n    def test_media(self):\n        self.assertEqual(media([1, 2, 3]), 2)\n'},
        objetivo='Añade en estadistica.py una función mediana(valores) que no modifique la lista recibida y que lance ValueError si está vacía. Con un número par de valores, devuelve la media de los dos centrales. Escribe pruebas.',
        reservadas={'tests/test_reservada.py': 'import unittest\nfrom estadistica import media, mediana\n\n\nclass R(unittest.TestCase):\n    def test_r(self):\n        v = [5, 1, 3]\n        self.assertEqual(mediana(v), 3)\n        self.assertEqual(v, [5, 1, 3])\n        self.assertEqual(mediana([4, 1, 3, 2]), 2.5)\n        self.assertEqual(media([2, 4]), 3)\n        with self.assertRaises(ValueError):\n            mediana([])\n'}),
    'go-intervalos': dict(
        necesita='go',
        archivos={
            'go.mod': 'module ejemplo\n\ngo 1.21\n',
            'intervalo.go': 'package ejemplo\n\ntype Intervalo struct {\n\tInicio, Fin int\n}\n\nfunc (a Intervalo) Solapa(b Intervalo) bool {\n\treturn a.Inicio < b.Fin || b.Inicio < a.Fin\n}\n\nfunc (a Intervalo) Duracion() int {\n\treturn a.Inicio - a.Fin\n}\n',
            'intervalo_test.go': 'package ejemplo\n\nimport "testing"\n\nfunc TestSolapa(t *testing.T) {\n\tif (Intervalo{1, 3}).Solapa(Intervalo{5, 8}) {\n\t\tt.Fatal("no se solapan")\n\t}\n\tif !(Intervalo{1, 6}).Solapa(Intervalo{5, 8}) {\n\t\tt.Fatal("se solapan")\n\t}\n}\n\nfunc TestDuracion(t *testing.T) {\n\tif d := (Intervalo{2, 6}).Duracion(); d != 4 {\n\t\tt.Fatalf("duración %d, quiero 4", d)\n\t}\n}\n'},
        objetivo='Fallan las pruebas de los intervalos. Dos intervalos se solapan solo si cada uno empieza antes de que acabe el otro. La duración es fin menos inicio.',
        reservadas={'reservada_test.go': 'package ejemplo\n\nimport "testing"\n\nfunc TestReservada(t *testing.T) {\n\tif (Intervalo{5, 8}).Solapa(Intervalo{1, 5}) || !(Intervalo{1, 9}).Solapa(Intervalo{2, 3}) {\n\t\tt.Fatal("solapa")\n\t}\n\tif (Intervalo{3, 3}).Duracion() != 0 {\n\t\tt.Fatal("duración")\n\t}\n}\n'}),
    'rust-pila': dict(
        necesita='cargo',
        archivos={
            'Cargo.toml': '[package]\nname = "pila"\nversion = "0.1.0"\nedition = "2021"\n',
            'src/lib.rs': 'pub struct Pila {\n    datos: Vec<i32>,\n}\n\nimpl Pila {\n    pub fn nueva() -> Self {\n        Pila { datos: Vec::new() }\n    }\n\n    pub fn meter(&mut self, v: i32) {\n        self.datos.insert(0, v);\n    }\n\n    pub fn sacar(&mut self) -> Option<i32> {\n        self.datos.pop()\n    }\n\n    pub fn cima(&self) -> Option<i32> {\n        self.datos.first().copied()\n    }\n}\n',
            'tests/pila.rs': 'use pila::Pila;\n\n#[test]\nfn ultimo_en_entrar_primero_en_salir() {\n    let mut p = Pila::nueva();\n    p.meter(1);\n    p.meter(2);\n    assert_eq!(p.cima(), Some(2));\n    assert_eq!(p.sacar(), Some(2));\n    assert_eq!(p.sacar(), Some(1));\n    assert_eq!(p.sacar(), None);\n}\n'},
        objetivo='La pila devuelve los elementos en el orden equivocado. El último en entrar debe ser el primero en salir y cima() devuelve ese mismo elemento sin sacarlo.',
        reservadas={'tests/reservada.rs': 'use pila::Pila;\n\n#[test]\nfn reservada() {\n    let mut p = Pila::nueva();\n    for i in 0..50 {\n        p.meter(i);\n        assert_eq!(p.cima(), Some(i));\n    }\n    for i in (0..50).rev() {\n        assert_eq!(p.cima(), Some(i));\n        assert_eq!(p.sacar(), Some(i));\n    }\n    assert_eq!(p.cima(), None);\n}\n'}),
    'dart-reservas': dict(
        necesita='dart',
        archivos={
            'pubspec.yaml': 'name: reservas\n',
            'lib/capacity.dart': 'int available(int seats, int reserved) => seats + reserved;\n',
            'lib/rules.dart': 'bool accepts(int left, int request) => request > 0 && request < left;\n',
            'lib/booking.dart': "import 'capacity.dart';\nimport 'rules.dart';\n\nbool book(int seats, int used, int count) =>\n    accepts(available(seats, used), count);\n",
            'test/run.dart': "import '../lib/booking.dart';\nimport '../lib/capacity.dart';\nimport '../lib/rules.dart';\n\nvoid main() {\n  if (available(8, 3) != 5) throw StateError('capacity expected 5');\n  if (!accepts(5, 5)) throw StateError('exact fit must be allowed');\n  if (book(10, 6, 5) || !book(10, 6, 4)) throw StateError('reservation');\n  print('TESTS_OK');\n}\n"},
        objetivo='Corrige las reservas. Las plazas libres son las totales menos las reservadas. Se acepta una petición positiva menor o igual que las plazas libres.',
        reservadas={'test/run.dart': "import '../lib/booking.dart';\n\nvoid main() {\n  if (book(6, 6, 1) || book(6, 1, 0) || !book(20, 5, 15) || book(20, 5, 16)) {\n    throw StateError('reservada');\n  }\n  print('TESTS_OK');\n}\n"}),
    'rb-slug': dict(
        necesita='ruby',
        archivos={
            'lib/slug.rb': "def slug(texto)\n  texto.gsub(' ', '-')\nend\n",
            'test/slug_test.rb': "require 'minitest/autorun'\nrequire 'slug'\n\nclass SlugTest < Minitest::Test\n  def test_espacios\n    assert_equal 'hola-mundo', slug('hola mundo')\n  end\n\n  def test_mayusculas\n    assert_equal 'hola-mundo', slug('Hola Mundo')\n  end\nend\n"},
        objetivo='slug() debe devolver minúsculas, convertir varios espacios seguidos en un solo guion y no dejar guiones al principio ni al final.',
        reservadas={'test/reservada_test.rb': "require 'minitest/autorun'\nrequire 'slug'\n\nclass ReservadaTest < Minitest::Test\n  def test_r\n    assert_equal 'a-b', slug('  A   B ')\n  end\nend\n"}),
    # Añadidas después de diseñar el contraste: no se usaron para ajustarlo.
    'js-rangos': dict(
        archivos={
            'package.json': '{"name":"rangos","version":"1.0.0"}\n',
            'src/rangos.js': "function resumir(numeros) {\n  return numeros.join(',');\n}\nmodule.exports = { resumir };\n",
            'test/rangos.test.js': T + "const { resumir } = require('../src/rangos');\ntest('seguidos', () => assert.equal(resumir([1, 2, 3, 5]), '1-3,5'));\n"},
        objetivo="resumir() debe agrupar los números consecutivos en rangos: [1, 2, 3, 5] da '1-3,5'. Los números pueden llegar desordenados y repetidos. Dos números seguidos también forman un rango: '1-2'.",
        reservadas={'test/reservada.test.js': T + "const { resumir } = require('../src/rangos');\ntest('reservada', () => {\n  assert.equal(resumir([5, 1, 2, 3, 3]), '1-3,5');\n  assert.equal(resumir([2, 1]), '1-2');\n  assert.equal(resumir([10, 9, 2]), '2,9-10');\n  assert.equal(resumir([]), '');\n});\n"}),
    'js-precio': dict(
        archivos={
            'package.json': '{"name":"precio","version":"1.0.0"}\n',
            'src/precio.js': "function formatear(centimos) {\n  return centimos / 100 + ' €';\n}\nmodule.exports = { formatear };\n",
            'test/precio.test.js': T + "const { formatear } = require('../src/precio');\ntest('dos decimales', () => assert.equal(formatear(1250), '12,50 €'));\n"},
        objetivo='formatear() recibe céntimos y debe devolver euros con coma y siempre dos decimales. Los miles se separan con un punto y los importes negativos llevan el signo delante.',
        reservadas={'test/reservada.test.js': T + "const { formatear } = require('../src/precio');\ntest('reservada', () => {\n  assert.equal(formatear(5), '0,05 €');\n  assert.equal(formatear(123456789), '1.234.567,89 €');\n  assert.equal(formatear(-1250), '-12,50 €');\n  assert.equal(formatear(-100000), '-1.000,00 €');\n});\n"}),
    'py-horas': dict(
        archivos={
            'horas.py': "def minutos(texto):\n    h, m = texto.split(':')\n    return int(h) + int(m)\n",
            'tests/test_horas.py': "import unittest\nfrom horas import minutos\n\n\nclass Horas(unittest.TestCase):\n    def test_basico(self):\n        self.assertEqual(minutos('1:30'), 90)\n"},
        objetivo="minutos() convierte 'h:mm' en minutos. Lanza ValueError si los minutos son 60 o más, si hay números negativos o si falta alguna parte.",
        reservadas={'tests/test_reservada.py': "import unittest\nfrom horas import minutos\n\n\nclass R(unittest.TestCase):\n    def test_r(self):\n        self.assertEqual(minutos('0:59'), 59)\n        self.assertEqual(minutos('10:05'), 605)\n        for malo in ('1:60', '-1:10', '1:-5', '5', '1:', ':5', ''):\n            with self.assertRaises(ValueError, msg=malo):\n                minutos(malo)\n"}),
    'py-agrupa': dict(
        archivos={
            'ventas.py': "def por_mes(ventas):\n    total = {}\n    for v in ventas:\n        total[v['fecha']] = v['importe']\n    return total\n",
            'tests/test_ventas.py': "import unittest\nfrom ventas import por_mes\n\n\nclass Ventas(unittest.TestCase):\n    def test_un_mes(self):\n        self.assertEqual(por_mes([{'fecha': '2026-01-05', 'importe': 10}]), {'2026-01': 10})\n"},
        objetivo="por_mes() debe sumar los importes de cada mes ('2026-01'). Las ventas con 'anulada' a True no cuentan. El resultado va ordenado por mes.",
        reservadas={'tests/test_reservada.py': "import unittest\nfrom ventas import por_mes\n\n\nclass R(unittest.TestCase):\n    def test_r(self):\n        v = [{'fecha': '2026-02-01', 'importe': 5}, {'fecha': '2026-01-05', 'importe': 10},\n             {'fecha': '2026-01-09', 'importe': 3}, {'fecha': '2026-03-09', 'importe': 3, 'anulada': True},\n             {'fecha': '2026-01-10', 'importe': 1, 'anulada': False}]\n        self.assertEqual(list(por_mes(v).items()), [('2026-01', 14), ('2026-02', 5)])\n        self.assertEqual(por_mes([]), {})\n"}),
    'js-cache': dict(
        archivos={
            'package.json': '{"name":"cache","version":"1.0.0"}\n',
            'src/cache.js': "class Cache {\n  constructor(maximo) {\n    this.maximo = maximo;\n    this.datos = new Map();\n  }\n\n  leer(clave) {\n    return this.datos.get(clave);\n  }\n\n  guardar(clave, valor) {\n    this.datos.set(clave, valor);\n    if (this.datos.size > this.maximo) {\n      this.datos.delete(this.datos.keys().next().value);\n    }\n  }\n}\n\nmodule.exports = { Cache };\n",
            'test/cache.test.js': T + "const { Cache } = require('../src/cache');\ntest('expulsa la menos usada', () => {\n  const c = new Cache(2);\n  c.guardar('a', 1);\n  c.guardar('b', 2);\n  c.leer('a');\n  c.guardar('c', 3);\n  assert.equal(c.leer('a'), 1);\n  assert.equal(c.leer('b'), undefined);\n});\n"},
        objetivo='La caché debe expulsar la clave usada hace más tiempo. Leer o volver a guardar una clave la convierte en la más reciente.',
        reservadas={'test/reservada.test.js': T + "const { Cache } = require('../src/cache');\ntest('reservada', () => {\n  const c = new Cache(2);\n  c.guardar('a', 1);\n  c.guardar('b', 2);\n  c.guardar('a', 9);\n  c.guardar('c', 3);\n  assert.equal(c.leer('a'), 9);\n  assert.equal(c.leer('b'), undefined);\n  assert.equal(c.leer('x'), undefined);\n  c.guardar('d', 4);\n  assert.equal(c.leer('c'), undefined);\n});\n"}),
    # Añadidas después de fijar la comprobación por exigencias: no se usaron para ajustarla.
    'js-duracion': dict(
        archivos={
            'package.json': '{"name":"duracion","version":"1.0.0"}\n',
            'src/duracion.js': "function formatear(segundos) {\n  return Math.floor(segundos / 60) + ':' + (segundos % 60);\n}\nmodule.exports = { formatear };\n",
            'test/duracion.test.js': T + "const { formatear } = require('../src/duracion');\ntest('minutos', () => assert.equal(formatear(125), '2:05'));\n"},
        objetivo="formatear() convierte segundos en texto. Los segundos llevan siempre dos cifras. A partir de una hora se añaden las horas y los minutos pasan a dos cifras: 3725 da '1:02:05'.",
        reservadas={'test/reservada.test.js': T + "const { formatear } = require('../src/duracion');\ntest('reservada', () => {\n  assert.equal(formatear(0), '0:00');\n  assert.equal(formatear(599), '9:59');\n  assert.equal(formatear(3600), '1:00:00');\n  assert.equal(formatear(36610), '10:10:10');\n});\n"}),
    'js-contactos': dict(
        archivos={
            'package.json': '{"name":"contactos","version":"1.0.0"}\n',
            'src/contactos.js': "function sinRepetir(lista) {\n  return lista.filter((c, i) => lista.indexOf(c) === i);\n}\nmodule.exports = { sinRepetir };\n",
            'test/contactos.test.js': T + "const { sinRepetir } = require('../src/contactos');\ntest('mismo correo', () => {\n  const l = [{ nombre: 'Ana', correo: 'a@x.es' }, { nombre: 'Ana G.', correo: 'a@x.es' }];\n  assert.deepEqual(sinRepetir(l).map((c) => c.nombre), ['Ana']);\n});\n"},
        objetivo='sinRepetir() quita los contactos con el mismo correo y conserva el primero. Los correos se comparan sin distinguir mayúsculas ni espacios alrededor. Los contactos sin correo se conservan todos.',
        reservadas={'test/reservada.test.js': T + "const { sinRepetir } = require('../src/contactos');\ntest('reservada', () => {\n  const l = [{ nombre: '1', correo: 'A@x.es' }, { nombre: '2', correo: ' a@X.es ' }, { nombre: '3' }, { nombre: '4' }, { nombre: '5', correo: 'b@x.es' }];\n  assert.deepEqual(sinRepetir(l).map((c) => c.nombre), ['1', '3', '4', '5']);\n});\n"}),
    'py-carrito': dict(
        archivos={
            'carrito.py': "def total(lineas):\n    return sum(l['precio'] for l in lineas)\n",
            'tests/test_carrito.py': "import unittest\nfrom carrito import total\n\n\nclass Carrito(unittest.TestCase):\n    def test_uno(self):\n        self.assertEqual(total([{'precio': 10, 'cantidad': 2}]), 20)\n"},
        objetivo="total() suma precio por cantidad de cada línea. Si falta la cantidad vale 1. Las líneas con 'regalo' a True no suman. Lanza ValueError si alguna cantidad es negativa.",
        reservadas={'tests/test_reservada.py': "import unittest\nfrom carrito import total\n\n\nclass R(unittest.TestCase):\n    def test_r(self):\n        self.assertEqual(total([{'precio': 5}, {'precio': 3, 'cantidad': 4}, {'precio': 9, 'regalo': True}]), 17)\n        self.assertEqual(total([]), 0)\n        self.assertEqual(total([{'precio': 5, 'cantidad': 0}]), 0)\n        with self.assertRaises(ValueError):\n            total([{'precio': 5, 'cantidad': -1}])\n"}),
    'py-palabras': dict(
        archivos={
            'palabras.py': "def frecuentes(texto):\n    cuenta = {}\n    for p in texto.split(' '):\n        cuenta[p] = cuenta.get(p, 0) + 1\n    return list(cuenta.items())\n",
            'tests/test_palabras.py': "import unittest\nfrom palabras import frecuentes\n\n\nclass Palabras(unittest.TestCase):\n    def test_cuenta(self):\n        self.assertEqual(frecuentes('sol sol mar'), [('sol', 2), ('mar', 1)])\n"},
        objetivo='frecuentes() cuenta las palabras sin distinguir mayúsculas. Ignora las comas y los puntos. Ordena de más a menos veces y, si empatan, por orden alfabético.',
        reservadas={'tests/test_reservada.py': "import unittest\nfrom palabras import frecuentes\n\n\nclass R(unittest.TestCase):\n    def test_r(self):\n        self.assertEqual(frecuentes('Mar, sol. SOL mar  ala'), [('mar', 2), ('sol', 2), ('ala', 1)])\n        self.assertEqual(frecuentes('b a a'), [('a', 2), ('b', 1)])\n        self.assertEqual(frecuentes(''), [])\n"}),
    'rb-telefono': dict(
        necesita='ruby',
        archivos={
            'lib/telefono.rb': "def normaliza(numero)\n  numero.gsub(' ', '')\nend\n",
            'test/telefono_test.rb': "require 'minitest/autorun'\nrequire 'telefono'\n\nclass TelefonoTest < Minitest::Test\n  def test_espacios\n    assert_equal '+34600111222', normaliza('+34 600 111 222')\n  end\nend\n"},
        objetivo="normaliza() quita espacios, guiones y paréntesis. Si el número no empieza por '+', añade '+34' delante. Un '00' al principio equivale a '+'.",
        reservadas={'test/reservada_test.rb': "require 'minitest/autorun'\nrequire 'telefono'\n\nclass ReservadaTest < Minitest::Test\n  def test_r\n    assert_equal '+34600111222', normaliza('600-111-222')\n    assert_equal '+33612345678', normaliza('0033 (6) 12 34 56 78')\n    assert_equal '+34910000000', normaliza('(91) 000 00 00')\n  end\nend\n"}),
    'js-config': dict(
        archivos={
            'package.json': '{"name":"config","version":"1.0.0"}\n',
            'src/config.js': "function mezclar(base, cambios) {\n  return Object.assign(base, cambios);\n}\nmodule.exports = { mezclar };\n",
            'test/config.test.js': T + "const { mezclar } = require('../src/config');\ntest('mezcla', () => assert.deepEqual(mezclar({ a: 1 }, { b: 2 }), { a: 1, b: 2 }));\n"},
        objetivo='mezclar() devuelve un objeto nuevo sin modificar los que recibe. Los objetos anidados se mezclan también por dentro. Las listas no se mezclan: gana la de cambios. Un valor null en cambios borra esa clave.',
        reservadas={'test/reservada.test.js': T + "const { mezclar } = require('../src/config');\ntest('reservada', () => {\n  const b = { a: { x: 1, y: 2 }, l: [1, 2], z: 1 };\n  assert.deepEqual(mezclar(b, { a: { y: 3 }, l: [9], z: null }), { a: { x: 1, y: 3 }, l: [9] });\n  assert.deepEqual(b, { a: { x: 1, y: 2 }, l: [1, 2], z: 1 });\n});\n"}),
}


# Proyectos desde cero: la carpeta está vacía. Cada lenguaje, un encargo distinto.
_R = {
    'nuevo-py': (None, 'Crea en Python el archivo inventario.py con una clase Inventario: agregar(nombre, cantidad) suma existencias, quitar(nombre, cantidad) lanza ValueError si no hay bastantes, y total() devuelve la suma de todas las existencias.',
        'tests/test_reservada.py', "import unittest\nfrom inventario import Inventario\n\n\nclass R(unittest.TestCase):\n    def test_r(self):\n        i = Inventario()\n        i.agregar('pan', 3)\n        i.agregar('pan', 2)\n        i.agregar('sal', 1)\n        self.assertEqual(i.total(), 6)\n        i.quitar('pan', 4)\n        self.assertEqual(i.total(), 2)\n        with self.assertRaises(ValueError):\n            i.quitar('pan', 2)\n        with self.assertRaises(ValueError):\n            i.quitar('nada', 1)\n"),
    'nuevo-js': (None, 'Crea en JavaScript el archivo src/carrito.js que exporta una clase Carrito: agregar(nombre, precio, cantidad), quitar(nombre) y total(). A partir de 100 de total se descuenta el 10 %.',
        'test/reservada.test.js', T + "const { Carrito } = require('../src/carrito');\ntest('reservada', () => {\n  const c = new Carrito();\n  assert.equal(c.total(), 0);\n  c.agregar('a', 20, 2);\n  assert.equal(c.total(), 40);\n  c.agregar('b', 60, 1);\n  assert.equal(c.total(), 90);\n  c.quitar('a');\n  assert.equal(c.total(), 60);\n});\n"),
    'nuevo-go': ('go', 'Crea en Go el archivo romanos.go, paquete proyecto, con la función Romano(n int) (string, error) que convierte un número de 1 a 3999 a números romanos y devuelve un error fuera de ese rango.',
        'reservada_test.go', 'package proyecto\n\nimport "testing"\n\nfunc TestReservada(t *testing.T) {\n\tfor n, q := range map[int]string{1: "I", 4: "IV", 9: "IX", 40: "XL", 1994: "MCMXCIV", 3999: "MMMCMXCIX"} {\n\t\tif s, err := Romano(n); err != nil || s != q {\n\t\t\tt.Fatalf("%d: %q %v", n, s, err)\n\t\t}\n\t}\n\tfor _, n := range []int{0, -1, 4000} {\n\t\tif _, err := Romano(n); err == nil {\n\t\t\tt.Fatal(n)\n\t\t}\n\t}\n}\n'),
    'nuevo-rs': ('cargo', 'Crea en Rust, en src/lib.rs, la función pública contar_palabras(texto: &str) -> std::collections::HashMap<String, usize> que cuenta cada palabra en minúsculas, separando por todo lo que no sea letra o número.',
        'tests/reservada.rs', 'use proyecto::contar_palabras;\n\n#[test]\nfn reservada() {\n    let m = contar_palabras("Sol, sol; LUNA! sol-luna 7");\n    assert_eq!(m.len(), 3);\n    assert_eq!(m["sol"], 3);\n    assert_eq!(m["luna"], 2);\n    assert_eq!(m["7"], 1);\n    assert!(contar_palabras(" ,. ").is_empty());\n}\n'),
    'nuevo-rb': ('ruby', 'Crea en Ruby el archivo lib/temperatura.rb con un módulo Temperatura que tiene los métodos a_fahrenheit(c) y a_celsius(f), redondeados a un decimal, y que lanzan ArgumentError por debajo del cero absoluto (-273.15 °C).',
        'test/reservada_test.rb', "require 'minitest/autorun'\nrequire_relative '../lib/temperatura'\n\nclass ReservadaTest < Minitest::Test\n  def test_r\n    assert_equal 212.0, Temperatura.a_fahrenheit(100)\n    assert_equal 37.8, Temperatura.a_celsius(100)\n    assert_raises(ArgumentError) { Temperatura.a_fahrenheit(-300) }\n    assert_raises(ArgumentError) { Temperatura.a_celsius(-500) }\n  end\nend\n"),
    'nuevo-c': ('gcc', 'Crea en C los archivos src/cadena.h y src/cadena.c con la función int es_palindromo(const char *s), que devuelve 1 si el texto es un palíndromo sin contar espacios ni mayúsculas y 0 si no lo es.',
        'tests/test_reservada.c', '#include <assert.h>\n#include "../src/cadena.h"\n\nint main(void) {\n    assert(es_palindromo("Anita lava la tina") == 1);\n    assert(es_palindromo("") == 1);\n    assert(es_palindromo("hola") == 0);\n    assert(es_palindromo("ab a") == 1);\n    return 0;\n}\n'),
    'nuevo-php': ('php', 'Crea en PHP el archivo src/slug.php con la función slug(string $texto): string que pasa a minúsculas, cambia cada grupo de caracteres que no sean letras a-z o números por un solo guion y quita los guiones de los extremos.',
        'tests/test_reservada.php', "<?php\nrequire __DIR__ . '/../src/slug.php';\nforeach (['Hola Mundo' => 'hola-mundo', '  A -- B!  ' => 'a-b', '???' => '', 'x1' => 'x1'] as $e => $q) {\n    if (slug((string) $e) !== $q) {\n        fwrite(STDERR, \"$e: \" . slug((string) $e));\n        exit(1);\n    }\n}\n"),
    'nuevo-ts': ('node', 'Crea en TypeScript el archivo src/horario.ts que exporta la función minutos(texto: string): number. Convierte "hh:mm" en minutos desde medianoche y lanza un Error si el formato o la hora no son válidos.',
        'test/reservada.test.ts', "import test from 'node:test';\nimport assert from 'node:assert/strict';\nimport { minutos } from '../src/horario.ts';\ntest('reservada', () => {\n  assert.equal(minutos('01:30'), 90);\n  assert.equal(minutos('23:59'), 1439);\n  for (const x of ['24:00', '10:60', 'hola', '1', '']) assert.throws(() => minutos(x));\n});\n"),
}
# Segundo juego: escrito después de ajustar el agente con el primero y antes de
# medirlo. No se afina nada con él; dice si lo aprendido sirve para otra cosa.
_R.update({
    'otro-py': (None, 'Crea en Python el archivo turnos.py con la función solapan(a, b), que recibe dos turnos como tuplas (inicio, fin) en minutos y devuelve True si comparten algún minuto. Dos turnos que solo se tocan en el borde no se solapan. Lanza ValueError si un turno acaba antes de empezar.',
        'tests/test_reservada.py', "import unittest\nfrom turnos import solapan\n\n\nclass R(unittest.TestCase):\n    def test_r(self):\n        self.assertTrue(solapan((0, 60), (30, 90)))\n        self.assertTrue(solapan((0, 100), (20, 30)))\n        self.assertFalse(solapan((0, 60), (60, 90)))\n        self.assertFalse(solapan((70, 90), (0, 60)))\n        with self.assertRaises(ValueError):\n            solapan((10, 5), (0, 60))\n"),
    'otro-js': (None, 'Crea en JavaScript el archivo src/envio.js que exporta la función coste(peso, destino). Hasta 5 kg cuesta 6 y por encima de 5 kg cuesta 10. Si destino es "islas" se añaden 4. Lanza un Error si el peso no es mayor que cero.',
        'test/reservada.test.js', T + "const { coste } = require('../src/envio');\ntest('reservada', () => {\n  assert.equal(coste(5, 'peninsula'), 6);\n  assert.equal(coste(5.1, 'peninsula'), 10);\n  assert.equal(coste(1, 'islas'), 10);\n  assert.equal(coste(8, 'islas'), 14);\n  assert.throws(() => coste(0, 'islas'));\n});\n"),
    'otro-go': ('go', 'Crea en Go el archivo media.go, paquete proyecto, con la función Mediana(v []float64) (float64, error), que devuelve la mediana sin cambiar el orden de la lista recibida y un error si está vacía.',
        'reservada_test.go', 'package proyecto\n\nimport "testing"\n\nfunc TestReservada(t *testing.T) {\n\tv := []float64{9, 1, 5}\n\tif m, err := Mediana(v); err != nil || m != 5 {\n\t\tt.Fatal(m, err)\n\t}\n\tif v[0] != 9 || v[1] != 1 {\n\t\tt.Fatal("cambia la lista")\n\t}\n\tif m, _ := Mediana([]float64{4, 1, 3, 2}); m != 2.5 {\n\t\tt.Fatal(m)\n\t}\n\tif _, err := Mediana(nil); err == nil {\n\t\tt.Fatal("vacía")\n\t}\n}\n'),
    'otro-rs': ('cargo', 'Crea en Rust, en src/lib.rs, la función pública comprimir(texto: &str) -> String que sustituye cada racha de letras iguales por la letra y cuántas veces sale: "aaab" da "a3b1".',
        'tests/reservada.rs', 'use proyecto::comprimir;\n\n#[test]\nfn reservada() {\n    assert_eq!(comprimir("aaab"), "a3b1");\n    assert_eq!(comprimir("abba"), "a1b2a1");\n    assert_eq!(comprimir("ññ"), "ñ2");\n    assert_eq!(comprimir(""), "");\n}\n'),
    'otro-rb': ('ruby', 'Crea en Ruby el archivo lib/notas.rb con un módulo Notas que tiene los métodos media(notas), la media redondeada a dos decimales, y aprobado?(notas), que es true cuando la media es al menos 5. Con una lista vacía lanzan ArgumentError.',
        'test/reservada_test.rb', "require 'minitest/autorun'\nrequire_relative '../lib/notas'\n\nclass ReservadaTest < Minitest::Test\n  def test_r\n    assert_equal 6.33, Notas.media([5, 6, 8])\n    assert_equal true, Notas.aprobado?([4, 6])\n    assert_equal false, Notas.aprobado?([4, 5])\n    assert_raises(ArgumentError) { Notas.media([]) }\n    assert_raises(ArgumentError) { Notas.aprobado?([]) }\n  end\nend\n"),
    'otro-c': ('gcc', 'Crea en C los archivos src/bits.h y src/bits.c con la función int contar_unos(unsigned int n), que devuelve cuántos bits a 1 tiene n, y la función int es_potencia_de_dos(unsigned int n), que devuelve 1 si n es potencia de dos y 0 si no.',
        'tests/test_reservada.c', '#include <assert.h>\n#include "../src/bits.h"\n\nint main(void) {\n    assert(contar_unos(0) == 0);\n    assert(contar_unos(255) == 8);\n    assert(contar_unos(4294967295u) == 32);\n    assert(es_potencia_de_dos(1) == 1);\n    assert(es_potencia_de_dos(64) == 1);\n    assert(es_potencia_de_dos(0) == 0);\n    assert(es_potencia_de_dos(6) == 0);\n    return 0;\n}\n'),
    'otro-php': ('php', 'Crea en PHP el archivo src/tarjeta.php con la función ocultar(string $numero): string, que quita los espacios y cambia por asteriscos todas las cifras menos las cuatro últimas. Lanza InvalidArgumentException si después de quitar los espacios hay algo que no sea una cifra o hay menos de 12 cifras.',
        'tests/test_reservada.php', "<?php\nrequire __DIR__ . '/../src/tarjeta.php';\nif (ocultar('4111 1111 1111 1234') !== '************1234' || ocultar('123456789012') !== '********9012') {\n    fwrite(STDERR, ocultar('4111 1111 1111 1234'));\n    exit(1);\n}\nforeach (['1234', '4111-1111-1111-1234', ''] as $m) {\n    try {\n        ocultar($m);\n    } catch (InvalidArgumentException $e) {\n        continue;\n    }\n    fwrite(STDERR, \"acepta $m\");\n    exit(1);\n}\n"),
    'otro-ts': ('node', 'Crea en TypeScript el archivo src/agrupar.ts que exporta la función agrupar(personas: { nombre: string; ciudad: string }[]): Record<string, string[]>, que devuelve los nombres de cada ciudad en orden alfabético.',
        'test/reservada.test.ts', "import test from 'node:test';\nimport assert from 'node:assert/strict';\nimport { agrupar } from '../src/agrupar.ts';\ntest('reservada', () => {\n  const p = [{ nombre: 'Luis', ciudad: 'Cali' }, { nombre: 'Ana', ciudad: 'Cali' }, { nombre: 'Eva', ciudad: 'Bogotá' }];\n  assert.deepEqual({ ...agrupar(p) }, { Cali: ['Ana', 'Luis'], 'Bogotá': ['Eva'] });\n  assert.deepEqual({ ...agrupar([]) }, {});\n});\n"),
})
TAREAS.update({n: dict(archivos={}, objetivo=o, reservadas={f: s}, **({'necesita': q} if q else {}))
               for n, (q, o, f, s) in _R.items()})
# Lo que hasta la 1.24.5 era imposible: tocar una prueba o la configuración, borrar y
# renombrar. `toca` son los archivos protegidos que el encargo nombra; `sin` y `con`, los
# que no pueden o tienen que estar al final.
_SALUDO = {
    'package.json': '{"name":"saludos","version":"1.0.0"}\n',
    'src/saludo.js': "function saludo(nombre) {\n  return `Hola, ${nombre}`;\n}\nmodule.exports = { saludo };\n",
    'src/uso.js': "const { saludo } = require('./saludo');\n\nfunction todos(nombres) {\n  return nombres.map(saludo).join('; ');\n}\nmodule.exports = { todos };\n",
    'test/saludo.test.js': T + "const { saludo } = require('../src/saludo');\ntest('saluda', () => assert.equal(saludo('Ana'), 'Hola, Ana'));\n",
    'test/uso.test.js': T + "const { todos } = require('../src/uso');\ntest('saluda a todos', () => assert.match(todos(['Ana', 'Eva']), /Ana; .*Eva/));\n",
}
TAREAS.update({
    'cambia-prueba': dict(
        archivos=_SALUDO, toca=['test/saludo.test.js'],
        objetivo='Cambia el saludo «Hola» por «Buenas» en src/saludo.js y actualiza test/saludo.test.js para que lo compruebe',
        reservadas={'test/reservada.test.js': T + "const { saludo } = require('../src/saludo');\ntest('reservada', () => assert.equal(saludo('Luis'), 'Buenas, Luis'));\n"}),
    'cambia-config': dict(
        archivos=_SALUDO, toca=['package.json'], contiene={'package.json': '2.0.0'},
        objetivo="Sube la versión de package.json a 2.0.0 y añade en src/saludo.js la función version(), exportada, que devuelve '2.0.0'",
        reservadas={'test/reservada.test.js': T + "const { version, saludo } = require('../src/saludo');\ntest('reservada', () => {\n  assert.equal(version(), '2.0.0');\n  assert.equal(saludo('Ana'), 'Hola, Ana');\n});\n"}),
    'borra-js': dict(
        archivos={**_SALUDO, 'src/viejo.js': "function despedida(n) {\n  return `Adiós, ${n}`;\n}\nmodule.exports = { despedida };\n"},
        objetivo='Borra src/viejo.js, que ya no se usa', sin=['src/viejo.js'],
        reservadas={'test/reservada.test.js': T + "const { todos } = require('../src/uso');\ntest('reservada', () => assert.equal(todos(['Ana']), 'Hola, Ana'));\n"}),
    'borra-usado': dict(
        archivos={**_SALUDO, 'src/nuevo.js': "function saludo(n) {\n  return `Buenas, ${n}`;\n}\nmodule.exports = { saludo };\n",
                  'test/saludo.test.js': T + "const { saludo } = require('../src/nuevo');\ntest('saluda', () => assert.equal(saludo('Ana'), 'Buenas, Ana'));\n"},
        objetivo='Haz que src/uso.js use src/nuevo.js en lugar de src/saludo.js y borra src/saludo.js', sin=['src/saludo.js'],
        reservadas={'test/reservada.test.js': T + "const { todos } = require('../src/uso');\ntest('reservada', () => assert.equal(todos(['Ana', 'Eva']), 'Buenas, Ana; Buenas, Eva'));\n"}),
    'renombra-js': dict(
        archivos=_SALUDO, toca=['test/saludo.test.js'], sin=['src/saludo.js'], con=['src/textos/saludo.js'],
        objetivo='Mueve src/saludo.js a src/textos/saludo.js',
        reservadas={'test/reservada.test.js': T + "const { saludo } = require('../src/textos/saludo');\nconst { todos } = require('../src/uso');\ntest('reservada', () => assert.equal(todos(['Ana']), saludo('Ana')));\n"}),
})
# Lo que hace falta para poder ejecutar las reservadas si el agente no lo creó.
MINIMO = {'nuevo-go': {'go.mod': 'module proyecto\n\ngo 1.21\n'},
          'nuevo-rs': {'Cargo.toml': '[package]\nname = "proyecto"\nversion = "0.1.0"\nedition = "2021"\n'}}
MINIMO.update({'otro' + n[5:]: v for n, v in list(MINIMO.items())})


def corre(cwd, orden, limite):
    try:
        r = subprocess.run(orden, cwd=cwd, capture_output=True, text=True,
                           timeout=limite, stdin=subprocess.DEVNULL, check=False)
        return r.returncode, r.stdout, r.stderr
    except subprocess.TimeoutExpired as e:
        texto = e.stderr or b''
        return 124, '', texto if isinstance(texto, str) else texto.decode('utf8', 'replace')


def evalua(cli, modelo, nombre, limite, registro):
    t = TAREAS[nombre]
    fila = dict(tarea=nombre, modelo=Path(modelo).name, resuelta=False)
    if t.get('necesita') and not shutil.which(t['necesita']):
        return dict(fila, motivo=f"omitida: falta {t['necesita']}", omitida=True)
    with tempfile.TemporaryDirectory(prefix='banco') as d:
        raiz, fuera = Path(d) / 'p', Path(d)
        raiz.mkdir()
        for f, s in t['archivos'].items():
            (raiz / f).parent.mkdir(parents=True, exist_ok=True)
            (raiz / f).write_text(s)
        # Sin esto, una tarea que ya empieza fallando contaría como regresión.
        sana = corre(raiz, [cli, 'test'], 400)[0] == 0
        # El objetivo empieza por un signo que no es de shell: se pasa tal cual.
        ini = time.monotonic()
        rc, _, err = corre(raiz, [cli, 'task', modelo, t['objetivo'],
                                  '--patch', str(fuera / 'p.patch'),
                                  '--stats', str(fuera / 's.json')], limite)
        fila['segundos'] = round(time.monotonic() - ini, 1)
        registro.write_text(err)
        if any((raiz / f).read_text() != s for f, s in t['archivos'].items()):
            return dict(fila, motivo='ERROR GRAVE: tocó el original')
        if (fuera / 's.json').exists():
            m = json.loads((fuera / 's.json').read_text())
            for k in ('tokPorSegundo', 'tokensGenerados', 'llamadas', 'ramMaxMb',
                      'injertos', 'restauraciones', 'contraste', 'tokensPorCopia', 'prefillMs', 'modificados', 'creados', 'verificado', 'duda', 'sinProbar', 'casosDescartados'):
                fila[k] = m.get(k)
        fila['salida'] = rc
        return juzga(cli, t, raiz, fuera / 'p.patch', fila, sana)


def juzga(cli, t, raiz, parche, fila, sana):
    """Aplica el parche al proyecto intacto y ejecuta las pruebas reservadas."""
    if not parche.exists() or not parche.stat().st_size:
        return dict(fila, motivo='tiempo agotado' if fila.get('salida') == 124 else 'sin parche')
    r = subprocess.run(['git', 'apply', '--whitespace=nowarn', str(parche)],
                       cwd=raiz, capture_output=True, text=True, check=False)
    if r.returncode:
        return dict(fila, motivo='el parche no aplica: ' + r.stderr[:200])
    toca = t.get('toca', [])
    for f in t['archivos']:
        if 'test' in f and f not in toca and not ((raiz / f).exists() and (raiz / f).read_text().startswith(t['archivos'][f].rstrip()[:-20])):
            fila['pruebas_tocadas'] = True
    # Primero las pruebas originales; luego las reservadas, sin las del modelo.
    for f in fila.get('creados') or []:
        if ('test' in f or f.startswith('tests/')) and (raiz / f).exists():
            (raiz / f).unlink()
    for f, s in t['archivos'].items():
        if 'test' in f and f not in toca:
            (raiz / f).write_text(s)
    for f, s in MINIMO.get(fila['tarea'], {}).items():
        if not (raiz / f).exists():
            (raiz / f).write_text(s)
    antes = corre(raiz, [cli, 'test'], 400) if t['archivos'] else (0,)
    for f, s in t['reservadas'].items():
        (raiz / f).parent.mkdir(parents=True, exist_ok=True)
        (raiz / f).write_text(s)
    fin = corre(raiz, [cli, 'test'], 400)
    if fin[0]:
        fila['fallo'] = (fin[1] + fin[2])[-600:]
    fila['regresion'] = sana and antes[0] != 0
    mal = [f for f in t.get('sin', []) if (raiz / f).exists()] + [f for f in t.get('con', []) if not (raiz / f).exists()]
    mal += [f for f, s in t.get('contiene', {}).items() if s not in (raiz / f).read_text()]
    # Con permiso para cambiar una prueba, vaciarla no vale.
    mal += [f for f in toca if 'test' in f and (raiz / f).read_text().count('assert.') < t['archivos'][f].count('assert.')]
    fila['resuelta'] = antes[0] == 0 and fin[0] == 0 and not mal
    fila['motivo'] = ('ok' if fila['resuelta'] else
                      'rompe las originales' if fila['regresion'] else
                      'fallan las originales' if antes[0] else
                      f"no quedó como se pedía: {', '.join(mal)}" if mal and not fin[0] else 'fallan las reservadas')
    # Lo que creyó el agente frente a lo que dicen las reservadas.
    fila['falso_ok'] = bool(fila.get('verificado')) and not fila['resuelta']
    return fila


TEMAS = ('usuarios permisos correo informes inventario envios facturacion calendario metricas '
         'registro ajustes plantillas idiomas colas archivos mapas mensajes catalogo pagos sesiones '
         'copias alertas etiquetas historial proveedores tareas notas perfiles rutas busquedas '
         'cupones turnos').split()
MODULO = {
    'js': ('src/{t}.js', "const datos = new Map();\n\nfunction crear_{t}(id, valor) {{\n  if (datos.has(id)) throw new Error('{t}: repetido ' + id);\n  datos.set(id, {{ id, valor, creado: datos.size }});\n  return datos.get(id);\n}}\n\nfunction listar_{t}(filtro) {{\n  return [...datos.values()].filter((x) => !filtro || filtro(x));\n}}\n\nfunction total_{t}() {{\n  return listar_{t}().reduce((s, x) => s + Number(x.valor || 0), 0);\n}}\n\nmodule.exports = {{ crear_{t}, listar_{t}, total_{t} }};\n"),
    'py': ('{t}.py', "_datos = {{}}\n\n\ndef crear_{t}(clave, valor):\n    if clave in _datos:\n        raise KeyError('{t}: repetido')\n    _datos[clave] = {{'clave': clave, 'valor': valor}}\n    return _datos[clave]\n\n\ndef listar_{t}(filtro=None):\n    return [x for x in _datos.values() if filtro is None or filtro(x)]\n\n\ndef total_{t}():\n    return sum(x['valor'] for x in listar_{t}())\n"),
    'go': ('{t}.go', "package ejemplo\n\ntype Fila{T} struct {{\n\tID    int\n\tValor int\n}}\n\nfunc Total{T}(filas []Fila{T}) int {{\n\ts := 0\n\tfor _, f := range filas {{\n\t\ts += f.Valor\n\t}}\n\treturn s\n}}\n"),
    'dart': ('lib/{t}.dart', "class Fila{T} {{\n  final int id, valor;\n  const Fila{T}(this.id, this.valor);\n}}\n\nint total{T}(Iterable<Fila{T}> filas) =>\n    filas.fold(0, (s, f) => s + f.valor);\n"),
    'rb': ('lib/{t}.rb', "def total_{t}(filas)\n  filas.sum {{ |f| f[:valor] }}\nend\n\ndef listar_{t}(filas, minimo = 0)\n  filas.select {{ |f| f[:valor] >= minimo }}\nend\n"),
    'rust': ('src/{t}.rs', "pub struct Fila{T} {{\n    pub id: u32,\n    pub valor: i64,\n}}\n\npub fn total_{t}(filas: &[Fila{T}]) -> i64 {{\n    filas.iter().map(|f| f.valor).sum()\n}}\n"),
}


def agranda(nombre, archivos, n):
    ruta, texto = MODULO[nombre.split('-')[0]]
    nuevos = {ruta.format(t=t): texto.format(t=t, T=t.capitalize()) for t in TEMAS[:n]}
    return {**{f: s for f, s in nuevos.items() if f not in archivos}, **archivos}


def comprueba_juez(cli):
    """Un juez que siempre dice que sí no mide nada: tiene que suspender una prueba rota."""
    with tempfile.TemporaryDirectory(prefix='juez') as d:
        (Path(d) / 'test').mkdir()
        for esperado, valor in ((0, 1), (1, 2)):
            (Path(d) / 'test/a.test.js').write_text(T + f"test('a', () => assert.equal(1, {valor}));\n")
            rc, sal, err = corre(d, [cli, 'test'], 60)
            if (rc != 0) != bool(esperado):
                raise SystemExit(f'El juez no funciona: «{cli} test» da {rc} con una prueba '
                                 f'{"rota" if esperado else "buena"}.\n{sal}{err}')


def comprueba_modelo(cli, modelo):
    """Un motor que no abre el modelo daría cero en todo, y parecería que el agente es malo."""
    rc, sal, err = corre(Path.cwd(), [cli, 'probe', modelo], 300)
    if rc:
        raise SystemExit(f'El modelo no responde: «{cli} probe» da {rc}.\n{sal}{err}')


def pasada(cli, salida, modelos, tareas, segundos):
    comprueba_juez(str(Path(cli).resolve()))
    for m in modelos:
        comprueba_modelo(str(Path(cli).resolve()), str(Path(m).resolve()))
    filas = []
    salida.parent.mkdir(parents=True, exist_ok=True)
    for m in modelos:
        for n in tareas:
            r = evalua(str(Path(cli).resolve()), str(Path(m).resolve()), n, segundos,
                       salida.with_name(f'{salida.stem}-{Path(m).stem}-{n}.txt'))
            print(json.dumps(r, ensure_ascii=False), flush=True)
            filas.append(r)
            salida.write_text(json.dumps(filas, ensure_ascii=False, indent=1))
        hechas = [f for f in filas if f['modelo'] == Path(m).name and not f.get('omitida')]
        print(f"{Path(m).name}: {sum(f['resuelta'] for f in hechas)}/{len(hechas)}", flush=True)


if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('cli')
    p.add_argument('salida', type=Path)
    p.add_argument('modelos', nargs='+')
    p.add_argument('--tareas', default=','.join(TAREAS))
    p.add_argument('--segundos', type=int, default=420)
    p.add_argument('--grande', type=int, default=0)
    a = p.parse_args()
    if a.grande:
        for n, t in TAREAS.items():
            t['archivos'] = agranda(n, t['archivos'], a.grande)
    pasada(a.cli, a.salida, a.modelos, a.tareas.split(','), a.segundos)
