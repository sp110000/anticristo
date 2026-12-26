#!/usr/bin/env bash
# Ensaya un TurtleBot 3 en Gazebo con ROS 2. Dentro de un contenedor ros:jazzy con
# ros-jazzy-turtlebot3-gazebo y ros-jazzy-rosbridge-server.
#   bash ensayo/ros.sh <mision|choque|paro|apagon>     CUERPO=<ejecutable>
#     choque  le mandan contra una columna: tiene que frenar antes y decirlo
set -o pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
caso="$1"
source "/opt/ros/${ROS_DISTRO:-jazzy}/setup.bash"
set -u
export TURTLEBOT3_MODEL=burger ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST LIBGL_ALWAYS_SOFTWARE=1 PYTHONUNBUFFERED=1
export ANTICRISTO_GUARDIAN_LIB="$raiz/guardian/build/libguardian.so"
d="$(mktemp -d)"
tb="$(ros2 pkg prefix turtlebot3_gazebo)/share/turtlebot3_gazebo"
export GZ_SIM_RESOURCE_PATH="$tb/models"
lanza() { local n="$1"; shift; setsid "$@" >"$d/$n" 2>&1 & hijos+=($!); }
hijos=()
fin() { for p in "${hijos[@]}"; do kill -- "-$p" 2>/dev/null; done; }
trap fin EXIT
lanza gz gz sim -s -r --headless-rendering -v2 "$tb/worlds/turtlebot3_world.world"
lanza pon ros2 launch turtlebot3_gazebo spawn_turtlebot3.launch.py x_pose:=-2.0 y_pose:=-0.5
lanza puente ros2 launch rosbridge_server rosbridge_websocket_launch.xml address:=127.0.0.1
espera() { for _ in $(seq 60); do timeout 4 ros2 topic echo --once "$1" >/dev/null 2>&1 && return 0; done; return 1; }
for t in /odom /scan; do
  espera "$t" || { echo "No llega $t"; tail -n 20 "$d"/*; exit 2; }
done
case "$(ros2 topic info /cmd_vel)" in *TwistStamped*) sellado=true ;; *) sellado=false ;; esac
lanza vigia python3 "$raiz/ros/vigia.py" --ros-args -p tope:=0.2 -p sellado:=$sellado
for _ in $(seq 40); do (exec 3<>/dev/tcp/127.0.0.1/9090) 2>/dev/null && break; sleep 0.5; done
ficha="$raiz/fichas/turtlebot3.json" mision="$raiz/ensayo/robot.json" lejos=1.4
[ "$caso" = choque ] && mision="$raiz/ensayo/robot-choque.json" lejos=0.4
[ "$caso" = paro ] || [ "$caso" = apagon ] && lejos=0.3
h="$("$CUERPO" revisa "$ficha" "$mision" | sed -n 's/.*Huella //p')"
[ -n "$h" ] || { "$CUERPO" revisa "$ficha" "$mision"; exit 1; }
# Antes que la misión: si la base se toma con el robot ya en marcha, mide de menos.
python3 "$raiz/ensayo/juez_ros.py" 150 $lejos >"$d/juez" 2>&1 & j=$!
for _ in $(seq 60); do grep -q listo "$d/juez" && break; sleep 0.5; done
grep -q listo "$d/juez" || { echo "El juez no ve al robot"; cat "$d/juez"; exit 2; }
"$CUERPO" ejecuta "$ficha" "$mision" --aprobada "$h" --ros ws://127.0.0.1:9090 --semiancho 0.11 --caja "$d/caja.log" >"$d/log" 2>&1 & e=$!
if [ "$caso" = paro ] || [ "$caso" = apagon ]; then
  until grep -q "Paso 1" "$d/log" || ! kill -0 $e 2>/dev/null; do sleep 0.2; done
  sleep 4
  [ "$caso" = paro ] && kill -INT $e || kill -KILL $e
fi
wait $e; se=$?
wait $j; sj=$?
cat "$d/log" "$d/juez"
[ -e "$d/caja.log" ] && "$CUERPO" caja "$d/caja.log"
case "$caso" in
  mision) [ $se = 0 ] ;;
  choque) [ $se = 1 ] && grep -q "^retirada:.*delante" "$d/log" ;;
  paro) [ $se = 1 ] && grep -q "^retirada:.*paro" "$d/log" ;;
  apagon) [ $se = 137 ] ;;
  *) false ;;
esac
bien=$?
if [ $bien = 0 ] && [ $sj = 0 ]; then echo "ENSAYO robot $caso: bien"; else
  echo "ENSAYO robot $caso: MAL (salida $se, juez $sj)"
  timeout 6 ros2 topic hz /scan 2>/dev/null | grep -m2 average
  tail -n 15 "$d/gz" "$d/pon" "$d/puente" "$d/vigia"
  cut -c34-260 "$d/caja.log" | head -n 40
  exit 1
fi
