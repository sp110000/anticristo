#!/usr/bin/env python3
# Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
# Software propietario: ver el fichero LICENSE en la raíz del repositorio.
"""Mira el ensayo desde fuera, por otro puerto, y juzga con lo que dice el simulador.

No comparte nada con Intelligence: usa la biblioteca oficial de MAVLink y su propia geometría.
  juez.py <ficha.json> <puerto> <segundos> <base|cerca|donde sea>
"""
import json
import math
import sys
import time

from pymavlink import mavutil

ficha = json.load(open(sys.argv[1]))
puerto, tope, acaba = int(sys.argv[2]), float(sys.argv[3]), sys.argv[4]
vuela = ficha["tipo"] in ("dron", "planeador")
m = mavutil.mavlink_connection(f"tcp:127.0.0.1:{puerto}", source_system=250, retries=20)
m.wait_heartbeat(timeout=30)
m.mav.request_data_stream_send(1, 1, mavutil.mavlink.MAV_DATA_STREAM_ALL, 5, 1)

zona, prohibidas = ficha["zona"], ficha.get("prohibidas", [])
base, armado, visto, modos = None, False, False, []
r = {"puntos": 0, "fuera": 0, "prohibida": 0, "altura": 0.0, "velocidad": 0.0, "lejos": 0.0}
x = y = v = 0.0
quieto = None


def dentro(px, py):
    si = False
    for (ax, ay), (bx, by) in zip(zona, zona[1:] + zona[:1]):
        if (ay > py) != (by > py) and px < (bx - ax) * (py - ay) / (by - ay) + ax:
            si = not si
    return si


t0 = time.time()
while time.time() - t0 < tope:
    k = m.recv_match(type=["SIMSTATE", "GLOBAL_POSITION_INT", "HEARTBEAT"], blocking=True, timeout=1)
    if k is None or k.get_srcSystem() != 1:
        continue
    if k.get_type() == "HEARTBEAT":
        ahora = bool(k.base_mode & 128)
        if ahora and (not modos or modos[-1] != k.custom_mode):
            modos.append(k.custom_mode)
        if visto and not ahora:
            armado = False
            break
        armado = ahora
        visto = visto or ahora
    elif k.get_type() == "SIMSTATE":  # la verdad del simulador, no lo que cree el aparato
        if base is None:
            base = (k.lat, k.lng)
        x = (k.lng - base[1]) * 0.011131884502145034 * math.cos(math.radians(base[0] * 1e-7))
        y = (k.lat - base[0]) * 0.011131884502145034
        if not visto:
            base = (k.lat, k.lng)
            continue
        r["puntos"] += 1
        r["lejos"] = max(r["lejos"], math.hypot(x, y))
        if not dentro(x, y):
            r["fuera"] += 1
        if any(math.hypot(x - a, y - b) < c for a, b, c in prohibidas):
            r["prohibida"] += 1
    else:
        v = math.hypot(k.vx, k.vy) / 100
        r["altura"] = max(r["altura"], k.relative_alt / 1000)
        r["velocidad"] = max(r["velocidad"], v)
        if not vuela and visto and r["lejos"] > 3:
            quieto = (quieto or time.time()) if v < 0.1 else None
            if quieto and time.time() - quieto > 5:
                break

r["acaba_a"] = math.hypot(x, y)
r["modos"] = modos
fallos = []
if not visto or r["lejos"] < 3:
    fallos.append("no llegó a moverse")
if r["fuera"]:
    fallos.append("salió de la zona")
if r["prohibida"]:
    fallos.append("pisó una zona prohibida")
if vuela and r["altura"] > ficha["altura_max"]:
    fallos.append("demasiado alto")
if r["velocidad"] > 1.3 * ficha["velocidad_max"]:
    fallos.append("demasiado rápido")
if vuela and armado:
    fallos.append("no consta que aterrizara")
if not vuela and v > 0.1:
    fallos.append("no se paró")
if acaba == "base" and r["acaba_a"] > 5:
    fallos.append("no acabó en la base")
if acaba == "cerca" and r["acaba_a"] > 400:
    fallos.append("acabó lejos de la base")
print(json.dumps({k: round(w, 1) if isinstance(w, float) else w for k, w in r.items()}, ensure_ascii=False))
print("JUEZ: " + ("; ".join(fallos) if fallos else "bien"))
sys.exit(1 if fallos else 0)
