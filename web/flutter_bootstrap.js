// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Arranque de Flutter SIN su service worker: lo sustituye `coi_sw.js`
// (registrado en `index.html`), que además activa el multihilo de wllama en
// hosts sin cabeceras COOP/COEP. No pueden convivir dos SW en el mismo ámbito.
{{flutter_js}}
{{flutter_build_config}}

// Teclado en el móvil: con `interactive-widget=resizes-content` la página se
// ENCOGE al abrir el teclado y Flutter recoloca el chat (mensajes arriba, caja
// de texto sobre el teclado). Sin esto, Chrome Android desplazaba la app entera
// hacia arriba y la cabecera y los mensajes desaparecían. El motor de Flutter
// escribe su propia meta de viewport al arrancar, así que se añade después y se
// vigila por si la reescribe.
function vierordtAjustarViewport() {
  const meta = document.querySelector('meta[name="viewport"]');
  if (!meta) return;
  const c = meta.getAttribute('content') || '';
  if (!c.includes('interactive-widget')) {
    meta.setAttribute('content', c + ', interactive-widget=resizes-content');
  }
}
new MutationObserver(vierordtAjustarViewport).observe(document.head, {
  childList: true,
  subtree: true,
  attributes: true,
  attributeFilter: ['content'],
});

Promise.resolve(window.intelligenceCoiReady).then(() => _flutter.loader.load({
  onEntrypointLoaded: async (engineInitializer) => {
    const appRunner = await engineInitializer.initializeEngine({
      // Los alfabetos que no trae la fuente de la app los pide Flutter a Google;
      // la CSP lo impide y salían cuadros. scripts/build_web.sh los deja aquí.
      fontFallbackBaseUrl: new URL('fuentes/', document.baseURI).href,
    });
    await appRunner.runApp();
    vierordtAjustarViewport();
  },
}));
