// Color del cliente (BRAND_COLOR). Va en un fichero porque la CSP no admite estilos
// en línea. El manifiesto ya ha validado que es #rrggbb.
import type { APIRoute } from 'astro';
import { manifest } from '../../lib/site.mjs';
import { brandCss } from '../../lib/color.mjs';

export const GET: APIRoute = () => new Response(
  brandCss(manifest.BRAND_COLOR),
  { headers: { 'Content-Type': 'text/css; charset=utf-8' } },
);
