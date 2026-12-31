# LILI en producción

La dirección oficial es https://lili.historiasclinicas.net/ desde el 31 de diciembre de 2026. Las anteriores (`intelligence.` y `anticristo.`)
ya no existen en el DNS. GitHub Pages despliega desde `main` en sp110000/lili. El repositorio se llamaba `intelligence`: los enlaces de GitHub redirigen, los de `sp110000.github.io/intelligence/` no.

## Datos del navegador

El navegador separa chats, documentos y modelos por origen. Si todavía tienes acceso al dominio anterior, exporta las conversaciones que quieras conservar antes de borrar datos. Los modelos pueden requerir otra descarga. Las instalaciones nativas mantienen sus carpetas.

## Catálogo y actualizaciones

La app pide el catálogo a `lili.` y, si falla, a `sp110000.github.io/intelligence/`, que GitHub redirige al dominio que
esté puesto. Las versiones instaladas de la 1.3.4 a la 1.26.0 lo piden a direcciones que ya no existen: se quedan con el catálogo que
traen y todo lo demás funciona. Para que vuelvan a actualizarlo basta un CNAME `intelligence` hacia un sitio que lo sirva. Los archivos de [descarga](https://github.com/sp110000/lili/releases/latest) conservan sus nombres.

## Comprobación tras publicar

Verifica la ejecución de Pages, abre la web en una sesión limpia y comprueba la identidad de LILI, el menú de Code y la versión en Ajustes. Comprueba los instaladores con SHA256SUMS.txt de la misma versión.
