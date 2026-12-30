# Documentación técnica · Intelligence

Índice de la documentación de **Intelligence** (IA de propósito general, offline y local, en Flutter; antes Vierordt).

> Toda la documentación está basada exclusivamente en el código fuente del repositorio. Los hallazgos distinguen entre *confirmado por lectura*, *muy probable (requiere ejecución)*, *hipótesis* y *falso positivo*.

## Índice

| # | Documento | Contenido |
|---|-----------|-----------|
| 00 | [Visión general](00-project-overview.md) | Objetivo, estado actual, tecnologías, flujo general, dependencias principales |
| 01 | [Arquitectura](01-architecture.md) | Capas, responsabilidad de cada módulo, flujo de datos, patrones, diagramas |
| 02 | [Estructura de carpetas](02-folder-structure.md) | Mapa comentado de carpetas y archivos importantes |
| 03 | [Base de datos](03-database.md) | Drift, SQLite, tablas, relaciones, índices, FTS5, migraciones, persistencia |
| 04 | [Pipeline RAG](04-rag-pipeline.md) | Lectura de archivos e imágenes, troceado, búsqueda por palabras y por significado, citas |
| 05 | [Sistema LLM](05-llm-system.md) | ModelManager, LLMEngine, GGUF, descarga, streaming, gestión de modelos |
| 06 | [Servicios](06-services.md) | Inventario, responsabilidades, dependencias y flujos entre servicios |
| 07 | [Gestión de estado](07-state-management.md) | Provider, AppState, flujo de eventos, `notifyListeners`, estado global |
| 08 | [Navegación](08-navigation.md) | Pantallas, mapa de navegación, flujo de usuario |
| 09 | [Problemas conocidos](09-known-issues.md) | Hallazgos F1–F16 clasificados por prioridad, categoría y confianza |
| 10 | [Roadmap](10-roadmap.md) | Quick Wins, mejoras pequeñas/medianas, refactor grande, mejoras futuras |
| 11 | [Reglas de desarrollo](11-development-rules.md) | Convenciones, SOLID, buenas prácticas y plantillas para servicios/pantallas |
| 12 | [Análisis SMHEA](12-analisis-smhea.md) | Análisis/comparativa de la propuesta SMHEA y hoja de ruta por gamas |
| 13 | [Protocolo de validación RAG](13-protocolo-validacion-rag1.md) | Procedimiento de validación de la recuperación |
| 14 | [Informe: timeout de generación](14-informe-timeout-generacion.md) | Causas T1–T4 con evidencia, instrumentación `[GEN]`, protocolo de reproducción |
| 16 | [Motor web (wllama)](16-motor-web-wllama.md) | Contrapartida web de `FllamaEngine`; supuestos a verificar |
| 17 | [Plan Vierordt](17-plan-dropgguf.md) | Acoplamiento, defectos verificados de la ruta web, diseño e itinerario por fases |
| 18 | [Despliegue web](18-despliegue-web.md) | Build, assets obligatorios, COOP/COEP, Cloudflare Pages y GitHub Pages |
| 21 | [Evaluación del RAG](21-evaluacion-rag.md) | Medidas de la búsqueda en documentos y cómo repetirlas |
| 24 | [API local](24-api-local.md) | Prestar el modelo a otros programas del mismo equipo |
| 26 | [Usar el modelo de otro equipo](26-enlace-y-servidor.md) | Teléfono con PC y servidor propio: apagado, cómo probarlo y qué falta |
| 27 | [Cuerpo](27-cuerpo.md) | Robots, autos, drones y planeadores: arquitectura, medidas y cómo encenderlo. Apagado |
| 28 | [Seguridad](28-seguridad.md) | Revisión de seguridad: buscar, demostrar y arreglar fallos del código propio |
| 30 | [Plan de Code](30-plan-code.md) | Intelligence Code frente a Codex y OpenCode: problemas, orden y cómo se cierra cada uno |
| 31 | [Imágenes](31-imagenes.md) | Crear y retocar imágenes en el equipo: modelo elegido, motor, medidas y lo que falta |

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
git lfs pull                                              # materializar modelos .onnx y librerías .so
```
