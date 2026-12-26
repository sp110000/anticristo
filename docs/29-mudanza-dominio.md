# Mudanza a intelligence.historiasclinicas.net

Qué hay hoy (comprobado el 26-12-2026):

| Dirección | Quién la sirve |
|---|---|
| `anticristo.historiasclinicas.net` | GitHub Pages del repositorio `sp110000/anticristo` (`.github/workflows/pages.yml`) |
| `vierordt.historiasclinicas.net` | GitHub Pages de `sp110000/vierordt-redirect`: solo redirige a `anticristo.` |
| `historiasclinicas.net/vierordt/` | Aviso de mudanza, del repositorio `sp110000/historiasclinicas_net` |

Las dos primeras son un CNAME a `sp110000.github.io.` en Namecheap.

## Antes de empezar

- **Los datos no se mudan solos.** El navegador guarda chats, documentos y modelos por dirección.
  En la nueva se empieza de cero: exporta antes las conversaciones que quieras conservar. Las apps
  de Windows, Linux y Android no se ven afectadas.
- Las apps ≤ 1.13.0 piden el catálogo nuevo a `anticristo.`. Sin esa dirección, el botón
  «Actualizar catálogo» falla en ellas y siguen con el que traen. Las posteriores usan la nueva.

## 1. Crear la nueva

1. Namecheap → Domain List → `historiasclinicas.net` → **Manage** → **Advanced DNS** →
   **Add New Record**: tipo `CNAME Record`, host `intelligence`, valor `sp110000.github.io.`, TTL
   automático.
2. GitHub → repositorio `anticristo` → Settings → Pages → **Custom domain**: escribe
   `intelligence.historiasclinicas.net` y pulsa **Save**. Desde ese momento `anticristo.` deja de
   abrir la app.
3. Cuando termine la comprobación de DNS, marca **Enforce HTTPS**. El certificado puede tardar.
4. Abre la dirección nueva y comprueba que carga. Si no, en Actions lanza **Publicar web**.

## 2. Retirar las antiguas

Primero el DNS y después GitHub: un CNAME que apunta a GitHub Pages sin que nadie lo use lo puede
reclamar otra persona y publicar en tu dirección.

1. Namecheap → Advanced DNS → borra el CNAME con host `anticristo`.
2. Borra también el CNAME con host `vierordt`.
3. GitHub → repositorio `vierordt-redirect` → Settings → Pages → **Unpublish site**.

Para que los enlaces antiguos sigan llegando un tiempo, en lugar de borrarlas: cambia la dirección
de destino en `vierordt-redirect` y deja su CNAME. Cada repositorio admite un solo dominio, así que
`anticristo.` necesitaría su propio repositorio de redirección.

## 3. Lo que apunta a la dirección antigua

En `sp110000/historiasclinicas_net`: `.github/workflows/pages.yml`,
`lib/core/vierordt/abrir_vierordt_web.dart`, `tool/vierordt_mudanza.html` y `web/conoce.html`.
Conviene cambiarlo entre los pasos 1 y 2.
