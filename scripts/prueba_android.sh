#!/usr/bin/env bash
# Comprueba en un Android conectado o emulado que una tarea sigue con la app fuera de la
# vista y la pantalla apagada. Pasa: el modelo responde, hay un servicio en primer plano
# mientras trabaja y ninguno al acabar, y queda el aviso de que ha terminado.
#
#   bash scripts/prueba_android.sh app-release.apk modelo.gguf
#
# El APK es el de tool/prueba_android.dart. Instala la app y la quita al final.
set -euo pipefail
apk=$1 modelo=$2
id=com.example.vierordt_software_1
registro=$(mktemp)
trap 'cp "$registro" prueba-android.log; adb uninstall $id > /dev/null 2>&1 || true' EXIT

falla() { echo "FALLA: $1"; grep -E "PRUEBA|CRASH|AndroidRuntime|DEBUG  " "$registro" | tail -60; exit 1; }
espera() { # texto, segundos
  for _ in $(seq "$2"); do
    grep -q "PRUEBA ERROR\|FATAL EXCEPTION\|Fatal signal" "$registro" && falla "la app se ha cerrado o ha dado un error"
    grep -q "$1" "$registro" && return 0
    sleep 1
  done
  falla "no llega «$1» en $2 s"
}
servicio() { adb shell dumpsys activity services $id | grep -q "isForeground=true"; }

adb install -r "$apk"
adb push "$modelo" /data/local/tmp/m.gguf > /dev/null
adb shell chmod 644 /data/local/tmp/m.gguf
adb shell pm grant $id android.permission.POST_NOTIFICATIONS 2> /dev/null || true # Android 13+
adb logcat -c
adb logcat > "$registro" & lector=$!
adb shell am start -W -n $id/.MainActivity
espera "PRUEBA empieza" 240
espera "PRUEBA va " 180
adb shell input keyevent KEYCODE_HOME
adb shell input keyevent KEYCODE_SLEEP
sleep 5
servicio || falla "no hay servicio en primer plano con la app fuera de la vista"
espera "PRUEBA fin" 900
sleep 2
servicio && falla "el servicio sigue después de terminar"
adb shell dumpsys notification --noredact | grep -q "Ha terminado" || falla "falta el aviso de que ha terminado"
kill $lector
grep "PRUEBA" "$registro" | sed 's/.*PRUEBA/PRUEBA/'
fin=$(grep "PRUEBA fin" "$registro")
[[ $fin == *modelo=ready* ]] || falla "se soltó el modelo a mitad"
[[ $fin =~ fuera=([0-9]+) && ${BASH_REMATCH[1]} -gt 50 ]] || falla "casi todo se generó con la app a la vista"
[[ $fin == *Par[ií]s* ]] || falla "respuesta inesperada"
echo "BIEN"
