#!/usr/bin/env bash
#
# Prepara un sitio estático en el VPS. Como root, desde la copia del repo en el servidor:
#
#   deploy/server/provision-site.sh <sitio> <dominio>
#
# Crea /srv/www/<sitio> (de DEPLOY_USER) y el vhost de nginx. Sin usuario de
# sistema ni base de datos: nginx solo lee ficheros. Lo que ya existe no se
# toca, así que se puede repetir. Variables opcionales: DEPLOY_PATH, DEPLOY_USER y, para
# las vistas previas (preview.sh), CERT_NAME y PREVIEW=1.

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
log() { printf '\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m!! %s\033[0m\n' "$*" >&2; }
die() {
  printf '\033[1;31mxx %s\033[0m\n' "$*" >&2
  exit 1
}
usage() { die "Uso: $0 <sitio> <dominio>"; }

SITIO="${1:-}"
DOMINIO="${2:-}"
[[ "${SITIO}" =~ ^[a-z][a-z0-9_]{0,31}$ ]] || usage
[[ "${DOMINIO}" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] || usage
DEPLOY_PATH="${DEPLOY_PATH:-/srv/www/${SITIO}}"
DEPLOY_USER="${DEPLOY_USER:-deploy}"
[[ "${DEPLOY_PATH}" =~ ^/srv/www/[A-Za-z0-9._-]+$ ]] || die "DEPLOY_PATH debe ser /srv/www/<carpeta>: ${DEPLOY_PATH}"
((EUID == 0)) || die "Ejecútalo como root"
id -u "${DEPLOY_USER}" >/dev/null 2>&1 || die "No existe el usuario ${DEPLOY_USER} (ver README, «Servidor (una vez)»)"
CERT_NAME="${CERT_NAME:-${DOMINIO}}"
[[ "${CERT_NAME}" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] || die "CERT_NAME inválido: ${CERT_NAME}"
cert="/etc/letsencrypt/live/${CERT_NAME}/fullchain.pem"
[[ -f "${cert}" ]] || die "Falta ${cert}. Primero:
  certbot certonly --webroot -w /var/www/html -d ${DOMINIO} -d www.${DOMINIO}"

log "1. ${DEPLOY_PATH}"
install -d -m 755 /srv/www
if [[ -d "${DEPLOY_PATH}" ]]; then
  warn "${DEPLOY_PATH} ya existe: no se toca"
else
  install -d -o "${DEPLOY_USER}" -g "${DEPLOY_USER}" -m 755 "${DEPLOY_PATH}"
fi

log "2. nginx"
vhost="/etc/nginx/sites-available/${SITIO}"
if [[ -e "${vhost}" ]]; then
  warn "${vhost} ya existe: no se toca"
else
  noindex=""
  [[ "${PREVIEW:-}" != 1 ]] || noindex='add_header X-Robots-Tag "noindex, nofollow, noarchive" always;'
  sed -e "s|__DOMAIN__|${DOMINIO}|g" -e "s|__CERT_NAME__|${CERT_NAME}|g" -e "s|__NOINDEX__|${noindex}|g" \
    -e "s|__DEPLOY_PATH__|${DEPLOY_PATH}|g" "${HERE}/nginx-site.conf" >"${vhost}"
fi
ln -sfn "${vhost}" "/etc/nginx/sites-enabled/${SITIO}"
nginx -t 2>&1 | tail -n 1
if [[ -d /run/systemd/system ]]; then systemctl reload nginx; elif [[ -s /run/nginx.pid ]]; then nginx -s reload; else warn "Sin systemd: recarga nginx a mano"; fi

log "Listo. Ahora, desde tu máquina: bin/server-init <entorno> y bin/deploy <entorno>"
