# shellcheck shell=bash
# shellcheck disable=SC2034 # SITE_* las usan los scripts que cargan este fichero
# Manifiesto del sitio (foundry.conf) para los scripts de bash. El build lo lee
# con lib/manifest.mjs; las reglas son las mismas.

FOUNDRY_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FOUNDRY_CONF="${FOUNDRY_ROOT}/foundry.conf"

foundry_die() {
  printf '\033[1;31mxx %s\033[0m\n' "$*" >&2
  exit 1
}

# load_foundry: carga y valida foundry.conf. Deja STACK, SITE_NAME, SITE_SLUG
# (carpeta en el servidor), SITE_TITLE, DOMAIN y FORM_ENDPOINT.
load_foundry() {
  [[ -f "${FOUNDRY_CONF}" ]] || foundry_die "No existe ${FOUNDRY_CONF}"
  STACK="" SITE_NAME="" SITE_TITLE="" DOMAIN="" TIMEZONE="Europe/Madrid" LANGUAGES="1" FORM_ENDPOINT=""
  # shellcheck source=/dev/null
  source "${FOUNDRY_CONF}"

  [[ "${STACK}" == "astro" ]] || foundry_die "foundry.conf: STACK es '${STACK}': este repositorio es la plantilla Astro"
  [[ "${SITE_NAME}" =~ ^[a-z][a-z0-9-]{0,30}[a-z0-9]$ ]] ||
    foundry_die "foundry.conf: SITE_NAME '${SITE_NAME}' no válido (minúsculas, números y guiones, empezando por letra, máx. 32)"
  SITE_SLUG="${SITE_NAME//-/_}"
  [[ -z "${DOMAIN}" || "${DOMAIN}" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?\.[a-z]{2,}$ ]] ||
    foundry_die "foundry.conf: DOMAIN '${DOMAIN}' no válido (p. ej. cliente.com, sin https://)"
  [[ -z "${FORM_ENDPOINT}" || "${FORM_ENDPOINT}" =~ ^https://[^[:space:]@]+$ ]] ||
    foundry_die "foundry.conf: FORM_ENDPOINT debe empezar por https://"
}
