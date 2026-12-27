# Usar el modelo de otro equipo

El teléfono responde con el modelo del PC de casa, o con el de un servidor propio.
**Está hecho y apagado.** Las versiones publicadas no lo llevan: no hay opción en Ajustes,
no se abre ningún puerto a la red y el código ni siquiera va dentro del programa (lo
comprueban `enlace.yml` y `release.yml` buscándolo en el binario de Linux).

Encenderlo en una versión publicada cambia una promesa de la app («nada sale de tu
equipo»). Solo con permiso expreso del propietario.

## Cómo se enciende para probar

Con `--dart-define=ANTICRISTO_ENLACE=true` al compilar. Sin instalar nada:

1. En GitHub: Actions → **Enlace (prueba)** → Run workflow. (El botón aparece cuando el
   archivo está en `main`.)
2. Al acabar, descarga de esa misma página `anticristo-enlace-android` y
   `anticristo-enlace-windows` (o `-linux`).

El de Android se llama «Intelligence (enlace)» y se instala al lado de la app normal, sin
tocar sus datos. El de Windows y Linux comparte los modelos y las conversaciones con la app
instalada: cierra una antes de abrir la otra.

## Prueba 1: teléfono con PC

Los dos en el mismo wifi.

1. PC: carga un modelo. Ajustes → OTRO EQUIPO → **Compartir el modelo de este PC**. Si
   Windows pregunta, permite solo redes privadas.
2. PC: **Emparejar un teléfono**. Salen una dirección y un código.
3. Teléfono: Ajustes → OTRO EQUIPO → **Conectar con mi PC**, y escribe los dos.
4. Pregunta algo en el chat. Arriba debe poner el nombre del modelo y «· PC».

| Además | Debe pasar |
| --- | --- |
| Detener una respuesta | Se para en los dos |
| Apagar el wifi a mitad | Un aviso de que se cortó; nunca una respuesta corta dada por buena |
| **Quitar** el teléfono en el PC | «Este equipo no tiene permiso» |
| Cambiar de modelo en el PC | «El PC ha cambiado de modelo»; al tocar el PC en la lista, sigue |
| Una tarea de Code en el teléfono | Funciona con el modelo y la ventana del PC |

Fuera de casa, con una red privada virtual como Tailscale en los dos equipos. No hay que
abrir puertos en el router: las direcciones de internet se rechazan.

## Pruebas privadas de Code (1.23)

Solo en la edición Enlace, con la misma versión en ambos extremos.

1. En el PC activa Compartir. En el teléfono elige **Vincular solo para pruebas de Code** para mantener el modelo actual. Si el teléfono ya está
   emparejado, no hace falta repetir el proceso.
2. Compara el ID de seis caracteres en ambos equipos. Bajo el dispositivo en Ajustes → Otro equipo, activa **Autorizar una prueba
   de Code**. Caduca a los cinco minutos, al usarlo o al dejar de compartir.
3. En el teléfono abre Code → Terminal → **Probar en mi PC**. Revisa los nombres,
   el tamaño y el destino. Pulsa **Enviar y probar** solo si quieres transferir
   todos los archivos enumerados. El filtro de credenciales es parcial.
4. El resultado aparece en la consola. Detener corta la espera del cliente.
   La VM del PC tiene un límite de cinco segundos y 64 MiB. Quitar el dispositivo
   o dejar de compartir cancela la ejecución en el PC.

Solo se envían las fuentes .js y .cjs y los .json de la copia abierta
(hasta 100 archivos y 1 MiB en JSON UTF-8). Se necesita al menos una prueba
.test.js o .test.cjs. Se usa el entorno QuickJS CommonJS integrado, sin
instalación de paquetes, terminal de sistema ni escritura de archivos en el PC.
No incluye compilación remota de Flutter, Python ni acceso a otros repositorios.
El permiso no sirve para un servidor genérico compatible con OpenAI.
El informe de la consola no se guarda en la sesión ni sustituye las pruebas
locales. Si lo copias al borrador, ese texto sí pasa a la conversación.

## Prueba 2: servidor propio

Hace falta una máquina con un dominio. En ella, el `llama-server` oficial de llama.cpp:

```bash
llama-server -m modelo.gguf --host 127.0.0.1 --port 8080 --api-key-file clave.txt -c 32768
```

y delante un servidor web que ponga el certificado, por ejemplo Caddy:

```
ia.midominio.com {
    reverse_proxy 127.0.0.1:8080
}
```

En la app: Ajustes → OTRO EQUIPO → **Añadir servidor propio**, `https://ia.midominio.com` y
la clave. Solo se acepta `https` con un certificado válido.

`intelligence-code serve` no vale para esto: es para programas del mismo equipo.

## Pruebas sin aparatos

```bash
dart test test/enlace_test.dart
```
```bash
flutter test --dart-define=ANTICRISTO_ENLACE=true test/enlace_app_test.dart
```
```bash
VIERORDT_LLM_LIB=/ruta/lib/libvierordt_llm.so dart run tool/enlace.dart prueba modelo.gguf
```

`tool/enlace.dart` también hace de PC (`pc`), de teléfono (`telefono`) o de cliente de un
servidor propio (`servidor`) desde la terminal: sirve para saber si falla la red o la app.
`scripts/prueba_enlace.sh` hace la prueba 1 con un Android conectado o emulado.

## Cómo protege

- **Cifrado siempre.** El PC crea su propio certificado y el teléfono guarda su huella al
  emparejarse. Otro certificado se rechaza antes de enviar la clave.
- **Código de un solo uso**: 60 bits, cinco minutos, cinco intentos. No viaja: cada lado
  demuestra que lo sabe, atado al certificado que ve. Alguien en medio no puede hacerse
  pasar por ninguno.
- **Una clave por teléfono**, que se puede quitar. El PC solo guarda su huella.
- El PC solo atiende direcciones de casa, y rechaza páginas web (`Origin`) y dominios.
- Compartir se apaga al cerrar la app: nunca se abre solo.
- La API local (`docs/24-api-local.md`) no cambia: sigue en `127.0.0.1`.

Al otro equipo va el texto completo que recibe el modelo: la conversación, los fragmentos
de documentos y el código de la tarea. Los documentos, la búsqueda y las pruebas de Code se
quedan en el teléfono.

## Qué está comprobado

| Qué | Estado |
| --- | --- |
| Emparejar, generar, detener, cortes, intrusos (`enlace_test.dart`) | Pasa |
| La app usa el modelo remoto como uno propio (`enlace_app_test.dart`) | Pasa |
| Mismo texto con y sin enlace, con un modelo real en un equipo | Pasa |
| `llama-server` b13602 real, sin https, en el mismo equipo | Pasa |
| Android 14 emulado contra un PC con Linux | Pasa en CI con Qwen2.5 0.5B: rechaza un código falso, se empareja, responde en 1,9 s, se detiene a los 5 trozos y vuelve a responder |
| Windows: pruebas del enlace y app compilada con el interruptor | Pasa en CI |
| Teléfono y wifi reales, Windows como PC con un teléfono | Sin verificar |
| Servidor con dominio y Caddy | Sin verificar |
| vLLM | Sin verificar. No dice el formato ni la ventana: habría que pedirlos en la pantalla (`DestinoRemoto.plantilla` y `.ventana` ya existen) |

El enlace añadió entre 12 y 20 ms a cada trozo de texto, medido en un equipo muy cargado.

## Qué falta para habilitarlo

1. Hacer las pruebas 1 y 2 con aparatos reales.
2. Cambiar los textos que prometen que todo se queda en el equipo (aviso legal, README, web).
3. Guardar la clave en el almacén seguro del sistema. Hoy va en un archivo privado de la app.
4. Recordar el equipo elegido al volver a abrir la app. Hoy se toca otra vez en la lista.
5. iPhone: `NSLocalNetworkUsageDescription` en `Info.plist`. Mac: el permiso
   `com.apple.security.network.server`, si la app va en su caja de arena.
6. Android: al subir `targetSdkVersion` de 36, revisar el permiso de red local.
7. Quitar la compuerta, el paso de `release.yml` que la vigila y las palabras «En pruebas».

En la web no se puede: un navegador no deja comprobar el certificado del PC.

## Código

| Archivo | Qué hace |
| --- | --- |
| `lib/services/enlace/enlace.dart` | La compuerta y los datos de un destino |
| `lib/services/enlace/certificado.dart` | Crea el certificado del PC |
| `lib/services/enlace/emparejamiento.dart` | Código, pruebas y permisos |
| `lib/services/enlace/servidor_enlace.dart` | La puerta del PC |
| `lib/services/enlace/cliente_enlace.dart` | La parte del teléfono |
| `lib/services/enlace/motor_con_remotos.dart` | Un motor más para `ModelManager` |
| `lib/services/enlace/enlace_app.dart`, `lib/screens/enlace_section*.dart` | La unión con la app |
