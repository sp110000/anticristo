# 28 · Plataforma de ciberseguridad

Módulo `lib/services/seguridad/`: detectar vulnerabilidades y **generar el
arreglo demostrado**, 100 % offline y local, sobre el código y los sistemas que
el usuario **posee o está autorizado a probar**. Se apoya en la misma disciplina
de Intelligence Code: no dar nada por bueno sin prueba.

> Este documento distingue lo **hecho y probado** de lo **pendiente**, con el mismo
> criterio que `docs/09-known-issues.md`.

## Principio: probar, no adivinar

Lo que ahoga a los analizadores es el ruido: falsas alarmas y arreglos que no
cierran el hueco o rompen cosas. Aquí cada hallazgo lleva **estado**
(`lib/services/seguridad/hallazgo.dart`):

- **confirmada** — una prueba la dispara, o tiene un formato inequívoco (una clave
  privada en claro, una dependencia con versión exacta afectada que el código importa).
- **sinProbar** — encontrada por una regla; aquí no se ha podido ejecutar por separado.
- **duda** — la prueba llega a la línea y el dato va protegido, o es una dependencia
  que el código no importa.

## Cómo funciona

1. **Buscar** (sin modelo): reglas por CWE, credenciales, configuración y dependencias.
2. **Demostrar** (`demostrador.dart`): un *testigo* llama a la función con un dato
   trampa (`anticristo7f3a`) y mira si llega sin proteger a la shell, al SQL, a `eval`,
   a `innerHTML`, a `pickle` o a `yaml.load`. Esos puntos están sustituidos: la orden,
   la consulta o el código **no se ejecutan nunca**. Python corre en la copia aislada
   de Code; JavaScript, en QuickJS (también en el teléfono y en el navegador).
3. **Arreglar** (`cura.dart`): los arreglos que siempre son iguales los escribe el
   código (`shlex.quote`, parámetros de SQL, `JSON.parse`, `ast.literal_eval`,
   `yaml.safe_load`, escapar HTML). Si no hay uno, o no pasa el paso 4, lo intenta el
   modelo con el flujo normal de Code.
4. **Comprobar** (`tarea_code.dart`, sección Seguridad): se repite la **misma** prueba y
   se pasan las del proyecto. Solo dice «verificado» si el fallo se disparaba, ya no se
   dispara y alguna prueba del proyecto pasa por esa línea (se comprueba rompiéndola a
   propósito). Si el hueco está cerrado pero nadie prueba esa línea, lo dice y queda
   para que lo mire la persona.

| Archivo | Qué hace | Pruebas (`test/seguridad/`) |
|---|---|---|
| `auditor.dart`, `reglas.dart`, `secretos.dart` | Reglas por CWE y credenciales | `auditor_test`, `secretos_test`, `banco_seguridad_test` |
| `demostrador.dart`, `testigos/` | Demuestra el fallo y repite la prueba tras el arreglo | `demostrador_test` (Python y JavaScript reales) |
| `cura.dart` | Arreglos mecánicos | `cura_test`, `demostrador_test` |
| `cve.dart`, `dependencias.dart` | `package.json`, `package-lock.json`, `yarn.lock`, `requirements*.txt`, `poetry.lock`, `uv.lock` y `pubspec.lock` contra los avisos de OSV | `dependencias_test` |
| `hardening.dart` | Docker, flujos de GitHub, CORS, `chmod 777` | `hardening_test` |
| `deteccion.dart` | Reglas Sigma para detectar intentos en los registros del servidor. Se autoprueban: disparan con ataques y callan con tráfico normal | `deteccion_test` |
| `auditoria.dart`, `informe.dart` | Todo junto, para la app y la terminal | `auditoria_test`, `informe_test` |

## Dónde se usa

- **App:** en Code, el escudo de la barra abre `SeguridadScreen`
  (`lib/screens/seguridad_screen.dart`): agrupa por problema, enseña el dato que lo
  dispara, abre el sitio y con «Arreglar» deja escrito el encargo. Si el arreglo es
  mecánico no hace falta tener un modelo cargado.
- **Terminal:** `intelligence-code seguridad` (sale con 1 si confirma algún fallo).

Code no abre los archivos con credenciales, pero la revisión sí dice en qué línea
están: guarda el texto con la credencial tapada (`FiltroFuentes.sinSecretos`).

## Avisos de dependencias

`assets/seguridad/vulnerabilidades.json.gz` va **dentro de la app**: no hay red nueva.
Sale de OSV (GitHub Advisory Database y PyPA, CC BY 4.0; atribución en
`assets/licencias/osv.txt`). La pantalla dice de qué fecha es. **Antes de cada versión:**

```bash
python3 tool/paquete_cve.py
```

## Medidas

- **Muestras** (`demostrador_test.dart`): distingue lo vulnerable de lo protegido en
  todas, y el arreglo mecánico cierra todo lo que se demuestra menos `pickle.loads`, que
  no tiene uno. Son muestras escritas para esto, no una estadística de proyectos reales.
- **Tres proyectos de un archivo con una prueba**: inyección de comandos (`wc -l < ruta`),
  `eval` y SQL quedan verificados sin modelo, en 1-2 s cada uno. Con Qwen2.5-Coder 3B
  Q4_K_M y sin el arreglo mecánico, la de comandos no salía en ninguno de los tres
  intentos; las otras dos, sí.
- **Sobre el propio Intelligence** (383 archivos): 0 confirmados y 39 por mirar, casi
  todos muestras de las pruebas de este módulo.

## Qué falta (no presentar como hecho)

- Demostrar en otros lenguajes: el resto de reglas se quedan en «por comprobar».
- En Windows, Python se demuestra solo si Code puede ejecutar allí las pruebas; sin
  verificar en un equipo real. En el teléfono y en la web, Python no se demuestra.
- El arreglo mecánico de órdenes protege en la shell de Linux y macOS, no en el `cmd` de
  Windows. Se avisa en el resultado, y no se aplica si el archivo menciona Windows.
- Las reglas buscan línea a línea: un dato que da la vuelta por varios archivos antes de
  llegar al punto peligroso puede no verse.
- **Fase 5 — pruebas sobre activos propios/autorizados**: asistente que *sugiere y
  explica* reconocimiento mientras el usuario ejecuta. Necesita red (excepción
  consciente al diseño offline) y **requiere confirmación expresa del usuario**.

## Límites (lo que NO se construye)

Intelligence es una app que descarga cualquiera. Por eso **no** lleva ataque
autónomo, ni pruebas contra sistemas de terceros sin permiso, ni evasión de
detección, C2 o DoS. Eso es lo que convirtió a marcos como ARTEX en
infraestructura de ataque señalada por el FBI. La autorización la pone la
conducta del usuario sobre sus propios activos; la herramienta se queda en lo que
es legítimo tenga quien lo tenga: analizar, explicar y arreglar.
