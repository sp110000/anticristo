#!/usr/bin/env python3
# Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
# Software propietario: ver el fichero LICENSE en la raíz del repositorio.
"""Mira el robot desde fuera: que se mueva, que no toque nada y que acabe parado.
  juez_ros.py <segundos> <metros que tiene que acercarse al menos>"""
import json
import math
import sys
import time

import rclpy
from nav_msgs.msg import Odometry
from rclpy.node import Node
from rclpy.qos import qos_profile_sensor_data
from sensor_msgs.msg import LaserScan

RADIO = 0.105  # del robot; el láser va en el centro
rclpy.init()
n = Node("juez")
r = {"lejos": 0.0, "cerca": 99.0, "velocidad": 0.0}
e = {"base": None, "v": 0.0, "movido": 0.0}


def odom(m):
    p = m.pose.pose.position
    if e["base"] is None:
        e["base"] = (p.x, p.y)
        print("listo", flush=True)
    r["lejos"] = max(r["lejos"], math.hypot(p.x - e["base"][0], p.y - e["base"][1]))
    e["v"] = abs(m.twist.twist.linear.x) + 0.1 * abs(m.twist.twist.angular.z)
    r["velocidad"] = max(r["velocidad"], abs(m.twist.twist.linear.x))
    if e["v"] > 0.01:
        e["movido"] = time.time()


def scan(m):
    d = [x for x in m.ranges if math.isfinite(x) and x > 0]
    if d:
        r["cerca"] = min(r["cerca"], min(d))


n.create_subscription(Odometry, "/odom", odom, 10)
n.create_subscription(LaserScan, "/scan", scan, qos_profile_sensor_data)
t0 = time.time()
while time.time() - t0 < float(sys.argv[1]):
    rclpy.spin_once(n, timeout_sec=0.5)
    # Quieto del todo durante más de lo que duran sus esperas: ha acabado.
    if e["movido"] and time.time() - e["movido"] > 25:
        break
fallos = []
if r["lejos"] < float(sys.argv[2]):
    fallos.append("no llegó a donde debía")
if r["cerca"] < RADIO + 0.02:
    fallos.append("tocó algo")
if r["velocidad"] > 0.24:
    fallos.append("demasiado rápido")
if e["v"] > 0.01:
    fallos.append("no se paró")
print(json.dumps({k: round(v, 2) for k, v in r.items()}))
print("JUEZ: " + ("; ".join(fallos) if fallos else "bien"))
sys.exit(1 if fallos else 0)
