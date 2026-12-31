#!/usr/bin/env bash
# Pruebas del guardián: avisos como errores, detectores de memoria y vehículos al azar.
#   bash prueba.sh [vehículos]
set -euo pipefail
cd "$(dirname "$0")"
n="${1:-3000}"
d="$(mktemp -d)"
trap 'rm -rf "$d"' EXIT
estricto="-std=c99 -Wall -Wextra -Wpedantic -Wconversion -Wdouble-promotion -Wshadow -Wfloat-equal -Wundef -Werror"
for c in gcc clang; do
  command -v "$c" >/dev/null && "$c" $estricto -O2 -c guardian.c -o "$d/$c.o"
done
cc -std=c99 -Wall -Wextra -Werror -O1 -g -fsanitize=address,undefined -fno-sanitize-recover=all \
  guardian.c prueba.c -lm -o "$d/vigilada" &
cc -std=c99 -O2 guardian.c prueba.c -lm -o "$d/rapida" &
wait
"$d/vigilada" $((n / 10)) 1 >"$d/1" & a=$!
"$d/rapida" "$n" 2 >"$d/2" & b=$!
"$d/rapida" "$n" 3 >"$d/3" & c=$!
mal=0
wait $a || mal=1
wait $b || mal=1
wait $c || mal=1
cat "$d/1" "$d/2" "$d/3"
exit $mal
