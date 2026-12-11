// Solo producción con dominio se deja rastrear (lib/site.mjs).
import type { APIRoute } from 'astro';
import { indexable } from '../../lib/site.mjs';

export const GET: APIRoute = ({ site }) => new Response(
  indexable ? `User-agent: *\nAllow: /\n${site ? `Sitemap: ${new URL('/sitemap.xml', site).href}\n` : ''}` : 'User-agent: *\nDisallow: /\n',
  { headers: { 'Content-Type': 'text/plain; charset=utf-8' } },
);
