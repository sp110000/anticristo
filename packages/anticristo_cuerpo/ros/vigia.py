#!/usr/bin/env python3
# Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
# Software propietario: ver el fichero LICENSE en la raíz del repositorio.
"""Vigía: corre en el robot, entre Intelligence y sus ruedas.

Deja pasar las velocidades mientras lleguen seguidas y dentro de su tope. Si Intelligence se
calla, se cae o se corta la red, para el robot. Un paro no se levanta sin reiniciar esto.

  ros2 run ... o  python3 vigia.py --ros-args -p tope:=0.22 -p giro:=1.0 -p caduca:=0.4
"""
import math

import rclpy
from geometry_msgs.msg import Twist, TwistStamped
from rclpy.clock import Clock, ClockType
from rclpy.node import Node
from std_msgs.msg import Bool


class Vigia(Node):
    def __init__(self):
        super().__init__("anticristo_vigia")
        self.tope = self.declare_parameter("tope", 0.2).value
        self.giro = self.declare_parameter("giro", 1.0).value
        self.caduca = self.declare_parameter("caduca", 0.4).value
        self.sellado = self.declare_parameter("sellado", False).value  # TwistStamped
        self.reloj = Clock(clock_type=ClockType.STEADY_TIME)  # el del simulador puede pararse
        self.ultima, self.orden, self.parado = None, Twist(), False
        self.sale = self.create_publisher(TwistStamped if self.sellado else Twist, "/cmd_vel", 1)
        self.vivo = self.create_publisher(Bool, "/anticristo/vigia", 1)
        self.create_subscription(Twist, "/anticristo/cmd_vel", self.llega, 1)
        self.create_subscription(Bool, "/anticristo/paro", self.paro, 1)
        self.create_timer(0.05, self.vuelta, clock=self.reloj)

    def llega(self, m):
        v, w = m.linear.x, m.angular.z
        if not (math.isfinite(v) and math.isfinite(w)):
            return
        self.orden = Twist()
        self.orden.linear.x = max(-self.tope, min(self.tope, v))
        self.orden.angular.z = max(-self.giro, min(self.giro, w))
        self.ultima = self.reloj.now()

    def paro(self, m):
        self.parado = self.parado or m.data

    def vuelta(self):
        viejo = self.ultima is None or (self.reloj.now() - self.ultima).nanoseconds > self.caduca * 1e9
        o = Twist() if viejo or self.parado else self.orden
        if self.sellado:
            s = TwistStamped()
            s.header.stamp = self.get_clock().now().to_msg()
            s.twist = o
            o = s
        self.sale.publish(o)
        self.vivo.publish(Bool(data=not self.parado))


def main():
    rclpy.init()
    n = Vigia()
    try:
        rclpy.spin(n)
    except (KeyboardInterrupt, rclpy.executors.ExternalShutdownException):
        pass


if __name__ == "__main__":
    main()
