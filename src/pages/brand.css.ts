// Color del cliente (BRAND_COLOR). Va en un fichero porque la CSP no admite estilos
// en línea. El manifiesto ya ha validado que es #rrggbb.
import type { APIRoute } from 'astro';
import { manifest } from '../../lib/site.mjs';
import { asText, textOn } from '../../lib/color.mjs';

export const GET: APIRoute = () => new Response(
  `:root{--brand:${manifest.BRAND_COLOR};--on-brand:${textOn(manifest.BRAND_COLOR)};--brand-text:${asText(manifest.BRAND_COLOR)}}\n`,
  { headers: { 'Content-Type': 'text/css; charset=utf-8' } },
);
