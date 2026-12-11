// @ts-check
import { defineConfig } from 'astro/config';
import { manifest } from './lib/site.mjs';

export default defineConfig({
  site: manifest.DOMAIN ? `https://${manifest.DOMAIN}` : undefined,
  trailingSlash: 'ignore',
  build: {
    format: 'directory',
    // Todo el CSS en ficheros: la CSP de src/layouts/Base.astro no admite estilos en línea.
    inlineStylesheets: 'never',
  },
  devToolbar: { enabled: false },
});
