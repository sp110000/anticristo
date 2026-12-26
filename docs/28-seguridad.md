# 28 · Plataforma de ciberseguridad

Módulo `lib/services/seguridad/`: detectar vulnerabilidades y **generar el
arreglo demostrado**, 100 % offline y local, sobre el código y los sistemas que
el usuario **posee o está autorizado a probar**. Se apoya en la misma disciplina
de Anticristo Code: no dar nada por bueno sin prueba.

> Estado: en construcción. Este documento distingue
> lo **hecho y probado** de lo **pendiente**, con el mismo criterio que
> `docs/09-known-issues.md`.

## Principio: probar, no adivinar

Lo que ahoga a los analizadores de la competencia es el ruido: falsos positivos
y arreglos que no cierran el hueco o rompen cosas. Aquí cada hallazgo lleva
**estado** (`lib/services/seguridad/hallazgo.dart`):

- **sinProbar** — detectado por patrón estático; aún no demostrado.
- **duda** — indicios, pero no se pudo disparar (posible falso positivo), o una
  dependencia vulnerable que no se ve usada.
- **confirmada** — demostrada con una prueba que la dispara, o de formato
  inequívoco (p. ej. una clave privada en claro).

Una coincidencia estática **nunca** sale «confirmada» sola.

## Qué hay hecho (probado, offline, sin modelo)

| Fase | Archivo | Qué hace | Pruebas |
|---|---|---|---|
| 1 · SAST | `auditor.dart`, `reglas.dart`, `secretos.dart` | Reglas deterministas por CWE (inyección, SQL, `eval`, `pickle`, `yaml.load`, cripto débil) y secretos (formato exacto → confirmada; entropía → duda). | `auditor_test.dart`, `secretos_test.dart` |
| — · Verja | `verja.dart` | Demuestra el fallo con un PoC y exige que el arreglo lo cierre **y** no rompa las pruebas del proyecto. Motor inyectado. | `verja_test.dart` |
| 2 · SCA | `cve.dart`, `dependencias.dart` | Lee `package.json`/`requirements.txt`/`pubspec.lock`, coteja contra un paquete de CVE **offline con fecha**, y mide alcance (lo que no se usa baja a duda). | `dependencias_test.dart` |
| 3 · Hardening | `hardening.dart` | Docker (`curl\|sh`, `ADD url`, `:latest`, root), CI de GitHub (inyección por `github.event`, `pull_request_target`), CORS `*`, `chmod 777`. | `hardening_test.dart` |
| 4 · Defensa | `deteccion.dart` | Reglas de detección estilo Sigma que se **autoprueban**: solo valen si disparan con todos los ataques y con ningún benigno. | `deteccion_test.dart` |
| — · Medida | `banco_seguridad.dart` | Recall y precisión del detector sobre un corpus etiquetado. Prueba de regresión: hoy acierta el corpus al 100 %. | `banco_seguridad_test.dart` |
| — · Fachada | `auditoria.dart` | Une SAST + SCA + hardening en un informe agregado (por estado y gravedad). Entrada para app y CLI. | `auditoria_test.dart` |

## En la app

En Code, con un proyecto abierto, el escudo de la barra abre `SeguridadScreen`
(`lib/screens/seguridad_screen.dart`). Agrupa lo encontrado por problema, abre el
sitio en el editor y, con «Arreglar», deja escrito el encargo para Anticristo Code,
que lo hace con sus pruebas y su revisión. No usa todavía la verja: que Code dé el
cambio por verificado no demuestra que el hueco exista ni que quede cerrado.

Medido con Qwen2.5-Coder 3B Q4_K_M y tres proyectos de un archivo con una prueba:
arregla `eval` (CWE-95) e inyección SQL (CWE-89); con la inyección de comandos
(CWE-78, `wc -l < ruta`) no acierta y Code dice que las pruebas no pasan. En los dos
buenos avisa de que el encargo queda sin demostrar: en ninguno dijo «verificado».
Son tres casos, no una estadística.

Solo ve lo que Code abre: quedan fuera los archivos con credenciales y lo que
empieza por punto (`.env`, `.github`), así que en la app las reglas de CI no
llegan a aplicarse. Las dependencias tampoco, hasta que haya paquete de CVE.

El motor de inferencia (`generate` del `LLMEngine`) se usará solo para **triar,
explicar y proponer el arreglo**; la detección base es determinista y funciona
con cualquier GGUF, por pequeño que sea.

## Qué falta (no presentar como hecho)

- **Motor real de la verja**: hoy la lógica se prueba con un motor simulado; falta
  conectarla al modelo y a la ejecución aislada de Code (`lanzador`, `repository`)
  para generar PoC y arreglos de verdad y medirlos con modelos reales.
- **Paquete de CVE**: formato definido; falta el paquete descargable firmado y su
  workflow de generación (como el de modelos).
- **Fase 5 — pruebas sobre activos propios/autorizados**: asistente que *sugiere y
  explica* reconocimiento mientras el usuario ejecuta. Necesita red (excepción
  consciente al diseño offline) y **requiere confirmación expresa del usuario**.

## Límites (lo que NO se construye)

Anticristo es una app que descarga cualquiera. Por eso **no** lleva ataque
autónomo, ni pruebas contra sistemas de terceros sin permiso, ni evasión de
detección, C2 o DoS. Eso es lo que convirtió a marcos como ARTEX en
infraestructura de ataque señalada por el FBI. La autorización la pone la
conducta del usuario sobre sus propios activos; la herramienta se queda en lo que
es legítimo tenga quien lo tenga: analizar, explicar y arreglar.
