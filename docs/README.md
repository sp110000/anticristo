# Documentación técnica · LILI

Índice de la documentación de **LILI** (IA de propósito general, offline y local, en Flutter).

> Toda la documentación está basada exclusivamente en el código fuente del repositorio. Los hallazgos distinguen entre *confirmado por lectura*, *muy probable (requiere ejecución)*, *hipótesis* y *falso positivo*.

## Índice

| # | Documento | Contenido |
|---|-----------|-----------|
| 00 | [Visión general](00-project-overview.md) | Qué hace y con qué está hecho |
| 01 | [Arquitectura](01-architecture.md) | Capas, recorrido de una respuesta y de un encargo de Code |
| 02 | [Estructura de carpetas](02-folder-structure.md) | Qué hay en cada carpeta |
| 03 | [Base de datos](03-database.md) | Drift, SQLite, tablas, relaciones, índices, FTS5, migraciones, persistencia |
| 04 | [Pipeline RAG](04-rag-pipeline.md) | Lectura de archivos e imágenes, troceado, búsqueda por palabras y por significado, citas |
| 05 | [Sistema LLM](05-llm-system.md) | Motores, modelos, ventana, tiempos y memoria |
| 06 | [Servicios](06-services.md) | Los que usa toda la app |
| 07 | [Gestión de estado](07-state-management.md) | Los tres estados y sus reglas |
| 08 | [Navegación](08-navigation.md) | Pantallas, mapa de navegación, flujo de usuario |
| 09 | [Problemas conocidos](09-known-issues.md) | Lo abierto, lo cerrado y su historial |
| 10 | [Lo que falta](10-roadmap.md) | Siguiente trabajo y lo que necesita al propietario |
| 11 | [Reglas de desarrollo](11-development-rules.md) | Convenciones, qué comprobar según lo que toques y pruebas |
| 12 | [Análisis SMHEA](12-analisis-smhea.md) | Análisis/comparativa de la propuesta SMHEA y hoja de ruta por gamas |
| 13 | [Protocolo de validación RAG](13-protocolo-validacion-rag1.md) | Procedimiento de validación de la recuperación |
| 14 | [Informe: timeout de generación](14-informe-timeout-generacion.md) | Causas T1–T4 con evidencia, instrumentación `[GEN]`, protocolo de reproducción |
| 16 | [Motor web (wllama)](16-motor-web-wllama.md) | Contrato, memoria y lo que no está verificado |
| 17 | [Plan LILI](17-plan-dropgguf.md) | Acoplamiento, defectos verificados de la ruta web, diseño e itinerario por fases |
| 18 | [Despliegue web](18-despliegue-web.md) | Build, assets obligatorios, COOP/COEP, Cloudflare Pages y GitHub Pages |
| 19 | [Visión](19-vision.md) | A dónde va el proyecto |
| 21 | [Evaluación del RAG](21-evaluacion-rag.md) | Medidas de la búsqueda en documentos y cómo repetirlas |
| 23 | [Continuar Code](23-continuar-code.md) | Mapa de LILI Code, medidas e ideas que no funcionaron |
| 24 | [API local](24-api-local.md) | Prestar el modelo a otros programas del mismo equipo |
| 25 | [Mejora recursiva](25-mejora-recursiva.md) | Cómo Code propone y mide cambios de su propio código |
| 26 | [Usar el modelo de otro equipo](26-enlace-y-servidor.md) | Teléfono con PC y servidor propio: apagado, cómo probarlo y qué falta |
| 27 | [Cuerpo](27-cuerpo.md) | Robots, autos, drones y planeadores: arquitectura, medidas y cómo encenderlo. Apagado |
| 28 | [Seguridad](28-seguridad.md) | Revisión de seguridad: buscar, demostrar y arreglar fallos del código propio |
| 29 | [Mudanza del dominio](29-mudanza-dominio.md) | De las direcciones anteriores a `lili.` |
| 30 | [Plan de Code](30-plan-code.md) | LILI Code frente a Codex y OpenCode: problemas, orden y cómo se cierra cada uno |
| 31 | [Imágenes](31-imagenes.md) | Crear y retocar imágenes en el equipo: modelo elegido, motor, medidas y lo que falta |
| 33 | [Rendimiento](33-rendimiento.md) | Qué va en Dart y qué en nativo, medidas y fases |

Ver también [`../CLAUDE.md`](../CLAUDE.md) para la guía de comportamiento de Claude Code en este repositorio.

## Rutas de lectura sugeridas

- **Para entender el proyecto rápido:** 00 → 01 → 02.
- **Para trabajar en el RAG / IA:** 04 → 05 → 06 → 03.
- **Para trabajar en la UI / estado:** 07 → 08 → 01.
- **Antes de tocar código:** 11 (convenciones) y 09 (problemas conocidos).

## Comandos habituales

```bash
flutter pub get                                           # dependencias
dart run build_runner build --delete-conflicting-outputs  # regenerar Drift (*.g.dart)
flutter analyze                                           # análisis estático
flutter test                                              # pruebas
git lfs pull                                              # materializar librerías .so
```
