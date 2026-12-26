// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/guiones_prueba.dart
//
// Órdenes fijas para lenguajes que hay que compilar antes de probar. Los
// nombres de archivo llegan como argumentos o por `find`: nunca se pegan en el
// texto de la orden. Se ejecutan dentro del aislamiento.

class GuionesPrueba {
  /// Java sin Maven ni Gradle: compila todo y ejecuta el `main` de cada prueba
  /// con los `assert` activos. $1 = java, $2 = javac, el resto son clases.
  static const java = r'''
java=$1; javac=$2; shift 2
mkdir -p /tmp/clases
find . -name '*.java' | sed 's/["\\]/\\&/g; s/.*/"&"/' > /tmp/fuentes
"$javac" -encoding UTF-8 -proc:none -cp '/tmp/clases:lib/*' -d /tmp/clases @/tmp/fuentes || exit 1
n=0
for t in "$@"; do
  echo "== $t"
  "$java" -ea -cp '/tmp/clases:lib/*' "$t" || exit 1
  n=$((n+1))
done
echo "$n pruebas de Java pasan"
''';

  /// Java con JUnit pero sin Maven ni Gradle. $3 = consola de JUnit.
  static const junit = r'''
mkdir -p /tmp/clases
find . -name '*.java' | sed 's/["\\]/\\&/g; s/.*/"&"/' > /tmp/fuentes
"$2" -encoding UTF-8 -proc:none -cp "$3:lib/*" -d /tmp/clases @/tmp/fuentes || exit 1
exec "$1" -ea -jar "$3" execute -cp "/tmp/clases:$(ls lib/*.jar 2>/dev/null | tr '\n' ':')" --scan-classpath /tmp/clases --details=tree --disable-banner --disable-ansi-colors
''';

  /// C y C++ sin CMake ni make: cada archivo de prueba es un programa que se
  /// enlaza con lo que no tiene `main`. Con AddressSanitizer y UBSan si el
  /// equipo los tiene: en C, una prueba que pasa leyendo fuera de un vector no
  /// demuestra nada.
  static const c = r'''
IFS='
'
inc='-I.
-Iinclude
-Isrc'
san='-fsanitize=address,undefined
-fno-sanitize-recover=all'
mkdir -p /tmp/o
echo 'int main(void){return 0;}' > /tmp/o/san.c
gcc $san /tmp/o/san.c -o /tmp/o/san 2>/dev/null && /tmp/o/san || san=''
compila() {
  case "$1" in
    *.c) gcc -g -fno-omit-frame-pointer $san $inc -c "$1" -o "$2" ;;
    *) g++ -std=c++17 -g -fno-omit-frame-pointer $san $inc -c "$1" -o "$2" ;;
  esac
}
enlaza=gcc
i=0; objetos=''
for f in $(find . -type f \( -name '*.c' -o -name '*.cc' -o -name '*.cpp' -o -name '*.cxx' \) | sort); do
  case "$f" in *.c) ;; *) enlaza=g++ ;; esac
  case "${f##*/}" in test_*|*_test.*) continue ;; esac
  grep -qE '(^|[^A-Za-z0-9_])main[[:space:]]*\(' "$f" && continue
  i=$((i+1)); compila "$f" "/tmp/o/$i.o" || exit 1
  objetos="$objetos
/tmp/o/$i.o"
done
n=0
for t in "$@"; do
  echo "== $t"
  compila "$t" /tmp/o/prueba.o || exit 1
  $enlaza $san /tmp/o/prueba.o $objetos -o /tmp/o/prueba -lm -lpthread || exit 1
  /tmp/o/prueba || { echo "$t: código $?"; exit 1; }
  n=$((n+1))
done
echo "$n pruebas de C pasan"
''';

  static const cmake = r'''
cmake -S . -B /cache/cmake -DCMAKE_BUILD_TYPE=Debug > /tmp/conf 2>&1 || { cat /tmp/conf; exit 1; }
cmake --build /cache/cmake --parallel 4 > /tmp/comp 2>&1 || { grep -v '^\[' /tmp/comp; exit 1; }
exec ctest --test-dir /cache/cmake --output-on-failure --no-tests=error
''';
}
