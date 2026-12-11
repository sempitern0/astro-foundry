import { test } from 'node:test';
import assert from 'node:assert/strict';
import { parseManifest, validateManifest } from '../lib/manifest.mjs';

const valid = "STACK='astro'\nSITE_NAME='pepe-bar'\nSITE_TITLE='Pepe'\\''s \"Bar\" $(id)'\nDOMAIN='pepe.es'\n";

test('lee los valores tal y como los escribe WordPress Factory, sin ejecutar nada', () => {
  const m = validateManifest(parseManifest(valid));
  assert.equal(m.SITE_TITLE, 'Pepe\'s "Bar" $(id)');
  assert.equal(m.DOMAIN, 'pepe.es');
  assert.equal(m.TIMEZONE, 'Europe/Madrid');
  assert.equal(m.FORM_ORIGIN, '');
});

test('acepta comentarios y valores simples', () => {
  const m = parseManifest("# hola\nTIMEZONE=Atlantic/Canary # isla\nLANGUAGES=\"2\"\n");
  assert.equal(m.TIMEZONE, 'Atlantic/Canary');
  assert.equal(m.LANGUAGES, '2');
});

test('rechaza todo lo que bash interpretaría', () => {
  for (const line of ['SITE_TITLE=$(id)', 'SITE_TITLE=`id`', 'SITE_TITLE="$HOME"', 'SITE_TITLE=a;b', 'SITE_TITLE=a b', "SITE_TITLE='abc", 'rm -rf /']) {
    assert.throws(() => parseManifest(line), /foundry\.conf/, line);
  }
});

test('valida el nombre, el dominio, la pila y el formulario', () => {
  const bad = (extra) => () => validateManifest(parseManifest(valid + extra));
  assert.throws(bad("STACK='wordpress'"), /plantilla Astro/);
  assert.throws(bad("SITE_NAME='Mal Nombre'"), /SITE_NAME/);
  assert.throws(bad("DOMAIN='https://pepe.es'"), /DOMAIN/);
  assert.throws(bad("FORM_ENDPOINT='http://formularios.example/x'"), /FORM_ENDPOINT/);
  assert.throws(bad("FORM_ENDPOINT='https://u:p@formularios.example/x'"), /FORM_ENDPOINT/);
  const m = validateManifest(parseManifest(valid + "FORM_ENDPOINT='https://formularios.example/f/abc'"));
  assert.equal(m.FORM_ORIGIN, 'https://formularios.example');
});
