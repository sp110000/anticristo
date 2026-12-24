// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Limpieza que NO pierde información: solo quita lo que no es texto (caracteres
// de control, guiones blandos, espacios raros). Conserva todos los alfabetos,
// símbolos (%, €, =, /, °…), tildes y direcciones web.
//
// La anterior (`_cleanAndDetectStructure`) borraba todo lo que no fuese
// [\w\s.,-()áéíóúñ]: un PDF en ruso o en chino quedaba vacío.

const _ligaduras = {
  '\uFB00': 'ff',
  '\uFB01': 'fi',
  '\uFB02': 'fl',
  '\uFB03': 'ffi',
  '\uFB04': 'ffl',
  '\uFB05': 'st',
  '\uFB06': 'st',
};

final _invisibles = RegExp(
    '[\u0000-\u0008\u000B\u000E-\u001F\u007F-\u009F\u00AD\u200B\u2060\uFEFF\uFFFD\uFFFE\uFFFF]');
final _espacios = RegExp('[ \t\u00A0\u1680\u2000-\u200A\u202F\u205F\u3000]+');
final _ligadura = RegExp('[\uFB00-\uFB06]');

/// Texto de varias líneas sin caracteres invisibles. Respeta los saltos.
String limpiarTexto(String s) => s
    .replaceAll('\r\n', '\n')
    .replaceAll(RegExp('[\r\u000C\u2028\u2029]'), '\n')
    .replaceAllMapped(_ligadura, (m) => _ligaduras[m[0]]!)
    .replaceAll(_invisibles, '')
    .replaceAll(_espacios, ' ')
    // Puntos de guía de un índice: «Riego ........ 12».
    .replaceAll(RegExp(r' ?(?:\. ?){5,}'), ' … ')
    .replaceAll(RegExp(r' *\n *'), '\n')
    .replaceAll(RegExp(r'\n{3,}'), '\n\n')
    .trim();

/// Igual, en una sola línea.
String limpiarLinea(String s) =>
    limpiarTexto(s).replaceAll(RegExp(r'\s*\n\s*'), ' ');

/// ¿Es una letra de una escritura SIN espacios entre palabras? (chino,
/// japonés, tailandés, laosiano, jemer, birmano). El coreano sí los usa.
bool sinEspacios(int r) =>
    (r >= 0x4E00 && r <= 0x9FFF) ||
    (r >= 0x3400 && r <= 0x4DBF) ||
    (r >= 0x3040 && r <= 0x30FF) ||
    (r >= 0xF900 && r <= 0xFAFF) ||
    (r >= 0x20000 && r <= 0x3FFFF) ||
    (r >= 0x0E00 && r <= 0x0EFF) ||
    (r >= 0x1000 && r <= 0x109F) ||
    (r >= 0x1780 && r <= 0x17FF);

final _minuscula = RegExp(r'^\p{Ll}', unicode: true);
final _letraGuion = RegExp(r'\p{L}[-‐]$', unicode: true);

/// Une dos líneas de un mismo párrafo: sin espacio en chino o japonés, y
/// quitando el guion de una palabra partida («informa-/ción»).
String unirLineas(String a, String b) {
  if (a.isEmpty) return b;
  if (b.isEmpty) return a;
  if (_letraGuion.hasMatch(a) && _minuscula.hasMatch(b)) {
    return a.substring(0, a.length - 1) + b;
  }
  final fin = a.runes.last, ini = b.runes.first;
  final pegadas = (sinEspacios(fin) ||
          (fin >= 0x3000 && fin <= 0x303F) ||
          (fin >= 0xFF00 && fin <= 0xFFEF)) &&
      (sinEspacios(ini) || (ini >= 0x3000 && ini <= 0x303F));
  return pegadas ? a + b : '$a $b';
}
