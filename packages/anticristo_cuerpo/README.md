# anticristo_cuerpo

Une Intelligence con máquinas que se mueven: robots, autos, drones y planeadores.

**Apagado y solo en simulador.** La app no lo incluye y ninguna máquina real se ha movido con él.

Arquitectura, medidas, límites y cómo encenderlo: [`docs/27-cuerpo.md`](../../docs/27-cuerpo.md).

```bash
bash guardian/compila.sh && dart pub get
dart test                          # sin simulador
bash ensayo/ensayo.sh dron mision  # con ArduPilot
```
