#!/usr/bin/env bash
# Ensaya una máquina en el simulador oficial de ArduPilot, con un juez independiente.
#   bash ensayo/ensayo.sh <dron|planeador|auto> <mision|paro|apagon> [ritmo] [número]
#     mision  la completa y acaba donde debe
#     paro    una persona pulsa el paro a mitad
#     apagon  Intelligence muere de golpe a mitad: la máquina tiene que salvarse sola
# Necesita: python3 con pymavlink (PYTHON=...), dart o CUERPO=<ejecutable>. Baja el simulador.
set -uo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
tipo="$1" caso="$2" ritmo="${3:-3}" n="${4:-0}"
version=4.7.3
case "$tipo" in
  dron) donde=Copter b=arducopter modelo=quad sha=37e8502e9dd7ed19f4e825c37e2992f4128d41f1cc92837c1dc07a172b62cb1e ;;
  planeador) donde=Plane b=arduplane modelo=plane sha=aac82da9b48daab10e72f46cd5d963f03ae8f488dd77a9fdc2efa41a18623785 ;;
  auto) donde=Rover b=ardurover modelo=rover sha=dd30abdc809bc37fcf4f7319afe44f7b1e4ccb6019193e1914fcf9bd72d19ebc ;;
  *) echo "No conozco «$tipo»"; exit 2 ;;
esac
sitl="${SITL_DIR:-$raiz/ensayo/build}"
mkdir -p "$sitl"
if ! echo "$sha  $sitl/$b" | sha256sum -c --quiet 2>/dev/null; then
  curl -sSfL --retry 3 -o "$sitl/$b" \
    "https://firmware.ardupilot.org/$donde/stable-$version/SITL_x86_64_linux_gnu/$b" || exit 2
  echo "$sha  $sitl/$b" | sha256sum -c --quiet || { echo "El simulador no es el esperado"; exit 2; }
fi
chmod +x "$sitl/$b"
export ANTICRISTO_GUARDIAN_LIB="${ANTICRISTO_GUARDIAN_LIB:-$raiz/guardian/build/libguardian.so}"
[ -e "$ANTICRISTO_GUARDIAN_LIB" ] || bash "$raiz/guardian/compila.sh" >/dev/null
cuerpo() { if [ -n "${CUERPO:-}" ]; then exec "$CUERPO" "$@"; else cd "$raiz" && exec dart run bin/cuerpo.dart "$@"; fi; }
ficha="$raiz/fichas/$tipo.json" mision="${MISION:-$raiz/ensayo/$tipo.json}"
d="$(mktemp -d)"; puerto=$((5760 + 10 * n))
(cd "$d" && exec "$sitl/$b" --model "$modelo" --speedup "$ritmo" --home 40.0,-3.0,600,0 --wipe -I "$n" \
  --defaults "$raiz/ensayo/$tipo.parm" >sitl.txt 2>&1) & s=$!
trap 'kill $s 2>/dev/null; rm -rf "$d"' EXIT
sleep 1
h="$( (cuerpo revisa "$ficha" "$mision") | sed -n 's/.*Huella //p')"
[ -n "$h" ] || { echo "La misión no vale"; exit 1; }
(cuerpo ejecuta "$ficha" "$mision" --aprobada "$h" --conecta "127.0.0.1:$puerto" --ritmo "$ritmo" --caja "$d/caja.log") >"$d/log" 2>&1 & e=$!
acaba=base; [ "$tipo" = planeador ] && acaba=cerca; [ "$caso" = paro ] && acaba=da-igual
[ "$caso$tipo" = apagonauto ] && acaba=da-igual # un auto sin Intelligence se para donde esté
"${PYTHON:-python3}" "$raiz/ensayo/juez.py" "$ficha" $((puerto + 2)) "${TOPE:-240}" "$acaba" >"$d/juez" 2>&1 & j=$!
if [ "$caso" != mision ]; then
  until grep -q "Paso 3" "$d/log" || ! kill -0 $e 2>/dev/null; do sleep 0.2; done
  [ "$caso" = paro ] && kill -INT $e || kill -KILL $e
fi
wait $e; se=$?
wait $j; sj=$?
grep -vE "IMU|Barometer|GPS|AHRS|RCInput|alibra|Ready|Field|Ground start" "$d/log" | cut -c1-160
cat "$d/juez"
[ -e "$d/caja.log" ] && (cuerpo caja "$d/caja.log")
case "$caso" in mision) [ $se = 0 ] ;; paro) [ $se = 1 ] && grep -q "^retirada:.*paro" "$d/log" ;; apagon) [ $se = 137 ] ;; *) false ;; esac
bien=$?
[ $bien = 0 ] && [ $sj = 0 ] && echo "ENSAYO $tipo $caso: bien" || { echo "ENSAYO $tipo $caso: MAL (salida $se, juez $sj)"; exit 1; }
