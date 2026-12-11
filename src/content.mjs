// Textos y datos del negocio. Lo que empieza por «CAMBIAR:» es de ejemplo: el
// build de producción falla mientras quede alguno (nunca se publica relleno).
import { manifest } from '../lib/site.mjs';

export const business = {
  name: manifest.SITE_TITLE,
  tagline: 'CAMBIAR: una frase que diga qué hacéis y para quién.',
  intro: 'CAMBIAR: dos o tres líneas sobre el negocio, su experiencia y por qué elegirlo.',
};

export const services = [
  { title: 'CAMBIAR: servicio 1', text: 'CAMBIAR: qué incluye y a quién va dirigido.' },
  { title: 'CAMBIAR: servicio 2', text: 'CAMBIAR: qué incluye y a quién va dirigido.' },
  { title: 'CAMBIAR: servicio 3', text: 'CAMBIAR: qué incluye y a quién va dirigido.' },
];

export const contact = {
  email: 'CAMBIAR@ejemplo.es',
  phone: 'CAMBIAR: +34 600 000 000',
  address: 'CAMBIAR: calle, número, código postal y ciudad',
  hours: 'CAMBIAR: de lunes a viernes, de 9:00 a 18:00',
};

// Datos del titular para el aviso legal y la privacidad (LSSI y RGPD).
export const legal = {
  holder: 'CAMBIAR: nombre o razón social',
  taxId: 'CAMBIAR: NIF',
  address: 'CAMBIAR: domicilio social',
  email: 'CAMBIAR@ejemplo.es',
  registry: '', // Datos del Registro Mercantil, si es una sociedad.
};

const all = JSON.stringify({ business, services, contact, legal });
export const pending = (all.match(/CAMBIAR/g) || []).length;
