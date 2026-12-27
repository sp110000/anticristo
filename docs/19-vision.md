# 19 · Visión: Intelligence como sustrato de la inteligencia electrónica

> Dirección del proyecto fijada por el director científico (Dr. Santiago Polo),
> 21/12/2026. Es la guía para las decisiones de arquitectura: ante dos caminos,
> se elige el que acerque a Intelligence a esta visión.

## Objetivo

**Que Intelligence sea un referente en la inteligencia electrónica.** No otra
app de chat, sino la base sobre la que corre la inteligencia en el equipo de
cada persona: local, privada, sin depender de nadie.

## Los tres principios

### 1. Independencia del sustrato (el principio central)

La inteligencia no está atada al material que la ejecuta. Lo que importa es la
organización funcional del modelo, no el chip ni el sistema operativo ni el
proveedor que lo hizo. Para Intelligence esto significa:

- **El mismo modelo debe correr igual en cualquier sustrato:** navegador
  (WebAssembly), Android, iOS, Windows, macOS y Linux, en CPU o GPU (Vulkan,
  Metal, WebGPU), en un móvil o en un servidor.
- **El formato abierto (GGUF) es la frontera.** Intelligence no depende de un
  modelo ni de un fabricante: cualquiera que respete el formato funciona.
- **Nada sale del dispositivo.** La inteligencia vive donde vive la persona.

### 2. Intelligence es la infraestructura, no el modelo

Como la electricidad o la red: una capa básica que otras herramientas usan.
- Los modelos **se presentan como fueron concebidos** (Qwen, Llama, Gemma…):
  Intelligence no les impone nombre ni personaje (hecho en la v1.3.11: el prompt
  de sistema solo lleva reglas de uso). La experiencia de referencia es LM
  Studio.
- Lo que aporta Intelligence es el **motor** (llama.cpp / wllama), el **catálogo**
  y la descarga de modelos, la **memoria**, el **RAG** sobre los documentos de
  la persona y una **API local** compatible con OpenAI
  (`lib/services/server/`) para que otras apps usen el modelo cargado.
- historiasclinicas.net es el primer consumidor: su historia clínica, agenda y
  documentos deben poder apoyarse en Intelligence como su capa de inteligencia,
  sin enviar datos de salud fuera del equipo.

### 3. Modelos fundacionales sobre una base común

Intelligence ejecuta modelos de base generales; las aplicaciones concretas (un
dominio clínico, por ejemplo) van **encima**, como paquetes opcionales, nunca
acopladas al núcleo (ver `CLAUDE.md`).

## Máquinas que se mueven

Intelligence también está pensado para los robots, autos, drones y planeadores de la empresa. La
base está construida, apagada y solo en simulador: `docs/27-cuerpo.md`. El modelo propone, un
programa que no es IA comprueba y una persona aprueba.

## Próximos pasos propuestos (por decidir)

1. **Prompt de sistema editable** por la persona (vacío por defecto), como en
   LM Studio, y elección por modelo de temperatura y longitud de respuesta.
2. **Varios modelos cargados** y un `ModelRouter` que elija cuál atiende cada
   petición (`docs/17-plan-dropgguf.md` §5.4).
3. **API local estable y documentada** para que historiasclinicas.net y otras
   apps usen Intelligence como infraestructura.
4. **Medir y publicar** el rendimiento por sustrato (tokens/s en navegador,
   móvil y escritorio) para demostrar la independencia del sustrato con datos.
