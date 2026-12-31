# LILI

IA que funciona en tu propio dispositivo, para programar, preguntar, investigar y crear.
Usa modelos abiertos en formato GGUF. Una vez descargado el modelo, no necesita
internet y nada sale de tu equipo.

**[Abrir en el navegador](https://intelligence.historiasclinicas.net/)** · **[Descargar la última versión](https://github.com/sp110000/intelligence/releases/latest)**

## Empezar

1. Abre la web o descarga la app:

   | Sistema | Descarga | Requisitos |
   |---|---|---|
   | Android | [APK](https://github.com/sp110000/intelligence/releases/latest/download/vierordt-android-arm64.apk) | Android 7 o posterior, 64 bits |
   | Windows | [ZIP](https://github.com/sp110000/intelligence/releases/latest/download/vierordt-windows-x64.zip): descomprime y abre `vierordt.exe` | 64 bits |
   | Linux | [tar.gz](https://github.com/sp110000/intelligence/releases/latest/download/vierordt-linux-x64.tar.gz): descomprime y abre `vierordt` | 64 bits, glibc 2.39 (Ubuntu 24.04 o posterior) |
   | iPhone, iPad, Mac y otros | [Web](https://intelligence.historiasclinicas.net/), que se puede instalar desde el navegador | Navegador actualizado |

2. Pulsa **Descargar IA**. La app elige un modelo adecuado para la memoria de tu
   equipo; también puedes usar tu propio archivo `.gguf`.
3. Elige **Programar**, **Preguntar** o **Investigar**.

Los archivos conservan el nombre anterior del proyecto, `vierordt`.

## Qué hace

### Programar: LILI Code

- Un agente lee tu proyecto, propone cambios y ejecuta tus pruebas. Trabaja sobre
  una copia: tu proyecto no cambia hasta que aceptas.
- Escribes a la vez que él. Lo que tocas tú, no lo cambia.
- Ves la aplicación funcionando mientras se edita.
- Abre y edita cualquier lenguaje de texto, en cualquier alfabeto. Lo que se puede
  **ejecutar** depende del equipo:

  | | Linux | Windows | Web y Android |
  |---|---|---|---|
  | Ver páginas web | sí | sí | sí |
  | Ver programas, servidores y ventanas | sí, unos 45 lenguajes si están instalados | no | solo JavaScript |
  | Ejecutar pruebas | JavaScript, Python, Dart, Go, Rust, Ruby, PHP… | JavaScript y Python | JavaScript |

  En Linux hace falta Bubblewrap (`sudo apt install bubblewrap`).
- En el paquete de Linux está también `lili-code`, para trabajar con un proyecto
  desde la terminal.

Guía completa: [LILI Code](docs/anticristo-code.md).

### Preguntar

Conversa con el modelo. Las conversaciones se guardan en tu dispositivo.

### Investigar

- **En tus documentos:** importa PDF, Office, libros, páginas web o fotos. La respuesta
  cita de dónde sale y la cita abre esa página.
- **En internet:** Wikipedia, artículos científicos (OpenAlex) y Stack Overflow. Está
  apagado por defecto y apruebas cada búsqueda viendo el texto exacto que sale.

### Crear

- **Documentos** y **Hojas:** nuestro procesador de textos y nuestra hoja de cálculo. LILI los
  escribe o empiezas en blanco, los editas tú, y abren y guardan Word y Excel.
- **Diapositivas:** láminas con las notas de lo que dirás. Se presentan ahí mismo y se guardan en PowerPoint.
- **3D Make:** objetos sencillos hechos con piezas, para Blender o para imprimir.

Qué hacen y qué no: [Crear](docs/32-crear.md).

### Dibujar

Crea una imagen a partir de un texto o retoca una foto, en tu equipo. En Windows y Linux,
con un modelo aparte de 5,1 GB. Sin tarjeta gráfica, cada imagen tarda minutos.

## Privacidad

Sin cuentas ni telemetría. La app solo usa internet para descargar modelos, para
consultar el catálogo cuando lo pides y para las búsquedas que apruebas.

## Lo que conviene saber

- Los modelos se equivocan, sobre todo los pequeños. Revisa el código aunque sus
  pruebas pasen, y comprueba los enlaces de lo que investigues.
- La velocidad depende de tu equipo. Más memoria permite modelos mejores.
- El uso de la GPU es experimental y viene desactivado.
- No hay app para iOS ni macOS, solo la web. Safari y Firefox no se han probado a fondo.

Problemas abiertos: [docs/09-known-issues.md](docs/09-known-issues.md). Cambios de
cada versión: [CHANGELOG.md](CHANGELOG.md).

## Desarrollo

App en Flutter 3.38.10, con un solo código para todas las plataformas. El motor es
llama.cpp en Android, Windows y Linux, y wllama (WebAssembly) en el navegador.

```bash
git clone --recursive https://github.com/sp110000/intelligence.git
cd intelligence
flutter pub get --enforce-lockfile
flutter analyze
flutter test
```

- Web: `bash scripts/build_web.sh`. No uses `flutter build web` directamente.
- Prueba del motor web: `bash scripts/e2e_web.sh`.
- Requisitos por plataforma y normas: [CLAUDE.md](CLAUDE.md). Documentación técnica:
  [docs/](docs/README.md).

El paquete de Dart, los identificadores internos y los archivos de descarga siguen
llamándose `vierordt` para no romper las instalaciones existentes.

## Licencia

Software propietario. © 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
Ver [LICENSE](LICENSE) y los componentes de terceros en [NOTICE](NOTICE). Que este repositorio sea visible no concede ningún permiso de uso.
