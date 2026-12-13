# Astro Foundry

Plantilla corporativa estática sin JavaScript en el navegador. Mantén el contenido editable en `src/content.mjs` y los datos del manifiesto en `foundry.conf`.

## Dónde empezar

- Creación independiente · `bin/new-site` exporta HEAD. Prueba en una copia temporal con la revisión actual y ejecuta `python3 tests/new-site.py`. Mantén la interfaz compatible entre ambas plantillas y con el manifiesto de Wivero.

- Manifiesto · Sigue `contract.json` → `lib/manifest.mjs` → `lib/site.mjs`. Si cambia el contrato, compara los casos de `tests/manifest.test.mjs` y señala el impacto en la copia de Wivero.
- Marca · Sigue `BRAND_COLOR` hacia `lib/color.mjs`, `src/pages/brand.css.ts` y `src/styles/global.css`. Comprueba el contraste con colores claros.
- Pantallas · Abre la página de `src/pages`, su componente en `src/components` o el marco compartido en `src/layouts/Base.astro`.
- Indexación · Revisa `lib/site.mjs`, `robots.txt.ts` y `sitemap.xml.ts` en sus carpetas respectivas. Solo producción se indexa. Exige DOMAIN y conserva el rechazo de textos CAMBIAR: en producción.

- Vistas previas · `bin/preview` pide a root, con sudo, `deploy/server/preview.sh`. Es opcional: producción no depende de ello. Valida todo dato que llegue de fuera y prueba el caso que debe fallar.

## Verificación

Con Node 22.23+ y dependencias instaladas usa `npm test` para el manifiesto y `npm run build && npm run verify` para el HTML generado. En Docker usa `make test` y `make build` desde una terminal interactiva. Revisa `tests/build.mjs` ante fallos. Para cambios en `bin/deploy` o rollback usa `make test-vps` con Docker. Evita editar `dist` o publicar para probar.

## Contexto mínimo

Desde la raíz, revisa `git status -sb` y `git diff --stat`. Conserva cambios ajenos. Sustituye TÉRMINO por un símbolo o texto concreto y localiza archivos con:

```sh
git grep -IlF -e 'TÉRMINO' -- lib src tests
```

Usa `git grep -nF -e 'TÉRMINO' -- ruta` en los candidatos y lee solo el bloque relevante y su prueba. Para archivos nuevos consulta también el estado de Git. Evita volcar secretos, dependencias, binarios o registros completos. Revisa `git diff --check` y resume en español los cambios, las pruebas ejecutadas y lo pendiente.

## Seguridad

- Nunca muestres secretos, datos personales ni volcados en respuestas, registros, pruebas o commits. Usa datos ficticios. Mantén las credenciales privadas en el servidor y separa desarrollo y producción.
- Revisa las rutas con `git diff --cached --name-only`. Solo se admiten los archivos y variables de entorno autorizados en `.github/check-env.py`. Usa valores de ejemplo o claves expresamente publicables.
- Antes de publicar, ejecuta `python3 .github/check-env.py` y revisa los cambios con Gitleaks en modo `--redact=100`. No desactives controles ni amplíes excepciones para resolver alertas.
- Si detectas un secreto real, detén la publicación, comunica solo la ubicación y solicita su revocación y rotación. No reescribas el historial sin autorización.
