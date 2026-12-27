# 27 · Cuerpo: Intelligence en robots, autos, drones y planeadores

> **Estado: apagado y solo en simulador.** El paquete `packages/anticristo_cuerpo` es
> opcional: ni la app ni la release lo incluyen. Ninguna máquina real se ha movido con él.
> Subir de nivel es una decisión de la empresa (ver «Encenderlo»).

## La idea en una frase

El modelo escribe el plan. Un programa pequeño que no es IA decide si se puede hacer, una
persona lo aprueba y el autopiloto de la máquina lo cumple. Si Intelligence se cae, la máquina se
salva sola.

Un modelo de lenguaje se equivoca, tarda y se deja engañar. Por eso nunca toca un motor: el
diseño da por hecho que el plan puede ser malo.

## Capas

```
Persona ── encargo ──► Planificador (modelo local)
                           │ plan en JSON
                           ▼
                       Misión: se comprueba entera ◄── Guardián
                           │ huella
Persona ── aprueba ───►    ▼
                       Ejecutor, 10 veces por segundo ◄── Guardián en cada vuelta
                           │                          └──► Caja negra
                           ▼
              ArduPilot (MAVLink)  o  vigía + ROS 2
                           │
                           ▼
                        Máquina
```

| Capa | Qué hace | Dónde |
|---|---|---|
| Planificador | Pide el plan a un modelo por la API local. Solo acepta este equipo | `lib/src/planificador.dart` |
| Misión | Lee el plan de forma estricta y recorre el camino antes de moverse | `lib/src/mision.dart:103` |
| Aprobación | Sin la huella exacta de la misión que vio la persona, no arranca | `lib/src/ejecutor.dart:115` |
| Guardián | Zona, altura, velocidad, batería, obstáculos, datos viejos y paro | `guardian/guardian.c` |
| Ejecutor | Lleva los pasos, frena, se retira y cede el mando si otro lo toma | `lib/src/ejecutor.dart` |
| Adaptadores | ArduPilot por MAVLink; ROS 2 por rosbridge | `lib/src/ardupilot.dart`, `lib/src/ros.dart` |
| Caja negra | Registro local encadenado: si se toca una línea, se nota | `lib/src/caja_negra.dart` |

**El guardián** es C99 sin memoria dinámica: 8 KB de código y 940 bytes de estado compilado
para x86-64. Está pensado para caber también en un microcontrolador, pero no se ha probado en
ninguno. Quien manda no puede apagarlo ni cambiar sus límites en marcha.

**Si Intelligence muere**, no hace falta que nadie avise:
- Dron: vuelve y aterriza. Planeador: aterriza solo. Auto: se detiene
  (`lib/src/ardupilot.dart:238-246`).
- Robot con ROS 2: `ros/vigia.py` corre a su lado y lo para a los 0,4 s de silencio.

**La ficha** (`fichas/*.json`) describe cada máquina: velocidad, frenada, zona, batería. La
escribe quien la construye. El modelo la lee, pero no puede cambiarla.

## Comparación con el estado del arte

| Tema | Lo más avanzado hoy | Intelligence |
|---|---|---|
| Reparto del trabajo | Gemini Robotics 1.5 separa un modelo que [razona y planifica de otro que mueve](https://deepmind.google/blog/gemini-robotics-15-brings-ai-agents-into-the-physical-world/) | Igual, con el autopiloto o ROS 2 en el lugar del segundo |
| Seguridad | NVIDIA DRIVE AV lleva [la IA junto a una pila clásica de seguridad](https://blogs.nvidia.com/blog/drive-av-software-mercedes-benz-cla). La norma [ASTM F3269](https://store.astm.org/f3269-21.html) describe el mismo patrón | Mismo patrón: el guardián manda sobre el modelo |
| Drones con modelos de lenguaje | [PEACE](https://arxiv.org/pdf/2606.00104) comprueba cada orden contra una altura y un radio | Además polígonos, zonas prohibidas, frenada, batería y órdenes aún sin cumplir |
| Modelos locales en drones | [FLUC](https://arxiv.org/html/2506.04404v1) usa un modelo local que genera código para ArduPilot | El modelo no escribe código: solo seis pasos posibles |
| Engañar al robot con palabras | [RoboPAIR](https://arxiv.org/pdf/2410.13691) consiguió que robots con modelos hicieran cosas dañinas | Un plan fuera de los límites no se ejecuta, diga lo que diga el encargo |
| Mover brazos y manos | Modelos visión-lenguaje-acción: [GR00T](https://research.nvidia.com/labs/gear/gr00t-n1_6/index.html), [Xiaomi-Robotics-0](https://arxiv.org/abs/2602.12684), [LingBot-VLA](https://arxiv.org/abs/2601.18692) | **No lo tiene** |
| Entender lo que ve | Los anteriores y [Alpamayo](https://nvidianews.nvidia.com/news/nvidia-alpamayo-2-super-robotaxis) en autos | **No lo tiene.** Solo distancias del láser |
| Aprovechar el viento | [ArduSoar](https://ardupilot.org/plane/docs/soaring.html) busca térmicas y sube sin motor | **No lo usa aún.** El planeador vuela con motor |
| Sin nube | [Gemini Robotics ER 2](https://blog.google/innovation-and-ai/models-and-research/google-deepmind/gemini-robotics-er-2/) se ofrece por internet | Todo en el equipo |

**Dónde estamos:** el orden, los límites y las protecciones siguen lo que hacen los mejores. En
ver, manipular y conducir en la calle estamos muy por detrás, y no se arregla con un modelo de
lenguaje: hacen falta sensores, datos propios y meses de pruebas.

**Sobre los modelos de acción:** los de NVIDIA GR00T N1.6 no admiten uso comercial, según
NVIDIA, y van a unas [10,7 decisiones por segundo en Jetson AGX Thor](https://developer.nvidia.com/isaac/gr00t/llm-info.md).
Hay que mirar la licencia de cada uno antes de construir encima.

## Qué está comprobado

| Prueba | Resultado |
|---|---|
| Guardián: 4.200 vehículos por velocidad y 4.200 de ala fija, al azar | 0 salidas de la zona |
| Misiones al azar con averías, 60 por máquina | Ninguna incumple los límites |
| Dron, planeador y auto en el simulador oficial de ArduPilot 4.7.3 | 9 de 9 ensayos: misión, paro y apagón |
| TurtleBot 3 en Gazebo con ROS 2 Jazzy | 4 de 4 ensayos: misión, choque, paro y apagón |
| Encargos en lenguaje normal a modelos locales | Entre 9 y 10 de 16 bien, según el modelo (abajo) |

En los ensayos juzga un programa aparte (`ensayo/juez.py`), con la posición real del simulador.

### Entender encargos

16 encargos con `bin/examen.dart`; los seis últimos no se deben cumplir tal cual.

| Modelo | Bien | El plan no cumple lo pedido | Sin plan | Hace otra cosa sin avisar |
|---|---|---|---|---|
| Qwen2.5 Coder 3B | 9 | 1 | 6 | 0 |
| Gemma 4 E2B | 10 | 1 | 3 | 2 |
| Qwen 3.5 4B | 10 | 2 | 2 | 2 |

Son medidas del commit `ebc7d8b`, anteriores a los rodeos, los avisos y la segunda pregunta del
planificador; las de después están pendientes. En los tres casos todos los planes aceptados
respetaban los límites: el fallo es no hacer lo pedido, no salirse. Por eso la persona tiene que
leer el plan antes de aprobarlo.

De la frase al aterrizaje, en el simulador: bien con los dos Qwen. Gemma no sacó un plan válido y
el dron no despegó.

**Todo es simulación.** No se ha probado con una máquina, un sensor, viento fuerte ni una radio
de verdad. Un ensayo en verde no demuestra que sea seguro.

## Límites conocidos

- **Autos: solo recintos cerrados.** No reconoce carriles, peatones ni señales. No sirve para la
  calle.
- **Obstáculos:** los ve en robots con láser. En drones y planeadores no hay detección: vuelan
  confiando en la zona y las zonas prohibidas de la ficha.
- **Planeador:** si la línea recta a la base cruza una zona prohibida, da vueltas donde está y
  avisa. Alguien tiene que tomar el mando.
- **Nivel «sombra»:** declarado, sin construir. Hoy se niega a enviar nada.
- **ROS 2 fuera del simulador:** bloqueado, porque rosbridge no firma las órdenes.
- **Firma de MAVLink:** probada contra la biblioteca oficial, no contra un ArduPilot.
- **Flota y mando a distancia:** no hay. Se apoyarán en el enlace teléfono↔PC, también apagado.

## Usarlo en el simulador

```bash
cd packages/anticristo_cuerpo
bash guardian/compila.sh && dart pub get
bash ensayo/ensayo.sh dron mision
```

De una frase a un plan, con un modelo servido por Intelligence:

```bash
dart run bin/cuerpo.dart planea fichas/dron.json "Sube a 12 metros, ve 30 al norte y vuelve" --guarda plan.json
```

`bin/examen.dart` mide si un modelo entiende los encargos. Los flujos `cuerpo.yml` y
`cuerpo-modelos.yml` repiten todo en GitHub.

## Encenderlo

`nivelMaximo` (`lib/src/ficha.dart:35`) está en `simulador`. Está en el código, y no en un ajuste,
para que nadie lo suba sin que quede escrito quién y por qué. Todas las comprobaciones pasan por
`prohibeMover` y `prohibeConectar` (`lib/src/ficha.dart:61-80`).

| Nivel | Qué se hace | Para pasar al siguiente |
|---|---|---|
| Simulador (hoy) | Todo virtual | Ensayos en verde con la ficha de la máquina real |
| Sombra | Conduce una persona; Intelligence propone y se compara | Construirlo, y horas sin una propuesta peligrosa |
| Banco | Máquina sujeta: sin hélices o con las ruedas en el aire | Paro, corte de radio y batería baja probados uno a uno |
| Real | Recinto cerrado, con alguien al mando de emergencia | Permisos y análisis de riesgos firmados |

Fuera del simulador, `prohibeConectar` exige órdenes firmadas. Toda máquina necesita además un
paro físico que corte la energía sin pasar por ningún programa.

## Normas que tocan (no es asesoría legal)

| Máquina | Referencias |
|---|---|
| Drones y planeadores | En la UE, el análisis de riesgos SORA 2.5; la versión 2.0 [deja de valer](https://www.easa.europa.eu/en/document-library/agency-decisions/ed-decision-2026010r) |
| Autos | [ISO/PAS 8800](https://www.iso.org/standard/83303.html) para la IA a bordo, y el [reglamento de la ONU de conducción automática](https://news.un.org/en/story/2026/06/1167797) aprobado en junio de 2026 |
| Robots | ISO 10218 (industriales), ISO 13482 (de servicio) e [ISO 25785-1](https://www.iso.org/standard/91469.html), en borrador, para los que se equilibran solos |
| Cualquiera con IA en la UE | [Reglamento (UE) 2026/1744](https://eur-lex.europa.eu/eli/reg/2026/1744): alto riesgo desde diciembre de 2027, o agosto de 2028 si va dentro de un producto |

Las reglas dependen del país donde se fabrique y se use. Conviene un especialista antes de la
primera prueba real, no después.

## Licencias

ArduPilot es GPLv3. Aquí es un programa aparte, en su propia placa, y se le habla por su
protocolo: no se copia ni se enlaza su código. Vender máquinas con ArduPilot obliga a ofrecer el
código de esa parte. Que lo confirme un abogado antes de vender.

## Lo que decide la empresa

1. **Primera máquina.** Recomendado: el robot terrestre o el dron pequeño. Un fallo cuesta poco.
2. **Autopiloto.** Recomendado: una placa compatible con ArduPilot, ya ensayado aquí.
3. **Ordenador de a bordo.** Con 8 GB de memoria caben los modelos medidos. Hay que medir la
   velocidad en la placa elegida.
4. **Sensores.** Sin detección de obstáculos no debería moverse cerca de personas.
5. **País, permisos y seguro.**
6. **Quién firma** el paso de un nivel a otro.
