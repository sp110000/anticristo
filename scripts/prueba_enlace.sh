#!/usr/bin/env bash
# Un Android (conectado o emulado) usa el modelo de este PC por el enlace: se empareja,
# pregunta, detiene una respuesta a medias y vuelve a preguntar. Ver docs/26.
#
#   bash scripts/prueba_enlace.sh app.apk modelo.gguf [dirección del PC vista por el Android]
#
# El APK es el de tool/enlace_android.dart. Hace falta VIERORDT_LLM_LIB con la
# biblioteca del motor. En el emulador, el PC es 10.0.2.2.
set -euo pipefail
apk=$1 modelo=$2 pc=${3:-10.0.2.2}
espacio=com.example.vierordt_software_1 id=com.example.vierordt_software_1.enlace
registro=$(mktemp) salida=$(mktemp)
servidor=
termina() {
  cp "$registro" prueba-enlace.log
  [ -z "$servidor" ] || kill "$servidor" 2> /dev/null || true
  adb uninstall $id > /dev/null 2>&1 || true
}
trap termina EXIT
falla() { echo "FALLA: $1"; cat "$salida"; grep -E "ENLACE|AndroidRuntime|flutter" "$registro" | tail -40; exit 1; }

dart compile exe tool/enlace.dart -o /tmp/enlace-pc > /dev/null
/tmp/enlace-pc pc "$modelo" > "$salida" 2>&1 & servidor=$!
for _ in $(seq 60); do grep -q "^Código" "$salida" && break; sleep 1; done
codigo=$(sed -n 's/^Código: \([0-9A-Z-]*\).*/\1/p' "$salida")
[ -n "$codigo" ] || falla "el PC no enseña el código"

adb install -r "$apk"
printf '%s:8766\n%s\n' "$pc" "$codigo" > enlace.txt
adb push enlace.txt /data/local/tmp/enlace.txt > /dev/null; rm enlace.txt
adb shell chmod 644 /data/local/tmp/enlace.txt
adb logcat -c
adb logcat > "$registro" & lector=$!
adb shell am start -W -n $id/$espacio.MainActivity
for _ in $(seq 240); do
  grep -q "ENLACE ERROR\|FATAL EXCEPTION\|Fatal signal" "$registro" && falla "la app se ha cerrado o ha dado un error"
  grep -q "ENLACE fin" "$registro" && break
  sleep 1
done
kill $lector
grep "ENLACE" "$registro" | sed 's/.*ENLACE/ENLACE/'
fin=$(grep "ENLACE fin" "$registro") || falla "no termina"
[[ $fin == *respuesta=*Par[ií]s* ]] || falla "respuesta inesperada"
[[ $fin == *otra=*4* ]] || falla "tras detener no responde bien"
echo "BIEN"
