#!/usr/bin/env bash
#
# Prueba de punta a punta del despliegue contra un VPS falso (Debian 13 en Docker).
#
#   tests/vps/run.sh           levanta, prueba y lo desmonta todo
#   tests/vps/run.sh --keep    deja el VPS en marcha (https://localhost:8444)
#
# Requisitos: Docker, rsync, ssh y curl. El build usa NODE_IMAGE si no hay Node
# 22.23+. Se prueba lo commiteado: las releases extra se crean con git
# commit-tree, sin tocar ramas ni la copia de trabajo.

# shellcheck disable=SC2016 # los comandos entre comillas simples se expanden en el VPS
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "${HERE}/../.." && pwd)"
KEEP=false
[[ "${1:-}" != "--keep" ]] || KEEP=true

export FAKE_VPS_SSH_PORT="${FAKE_VPS_SSH_PORT:-2223}" FAKE_VPS_HTTPS_PORT="${FAKE_VPS_HTTPS_PORT:-8444}"
SITE_URL="https://localhost:${FAKE_VPS_HTTPS_PORT}"
DEPLOY_PATH=/srv/www/mi_sitio

# Para git commit-tree: en CI no hay identidad de git.
export GIT_AUTHOR_NAME="Prueba" GIT_AUTHOR_EMAIL="prueba@example.com"
export GIT_COMMITTER_NAME="${GIT_AUTHOR_NAME}" GIT_COMMITTER_EMAIL="${GIT_AUTHOR_EMAIL}"

WORK="$(mktemp -d)"
export FAKE_VPS_KEY="${WORK}/id_ed25519"
ssh-keygen -q -t ed25519 -N "" -C fake-vps -f "${FAKE_VPS_KEY}"
export FAKE_VPS_REPO="${WORK}/repo"
mkdir "${FAKE_VPS_REPO}"
git -C "${ROOT}" archive HEAD | tar -x -C "${FAKE_VPS_REPO}"
CONF="${WORK}/staging.conf"
cat >"${CONF}" <<CONF
DEPLOY_HOST="127.0.0.1"
DEPLOY_USER="deploy"
DEPLOY_PORT="${FAKE_VPS_SSH_PORT}"
DEPLOY_PATH="${DEPLOY_PATH}"
SITE_URL="${SITE_URL}"
KEEP_RELEASES="2"
SSH_OPTS="-i ${FAKE_VPS_KEY} -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"
CONF

failures=0
pass() { printf '  \033[32m✓\033[0m %s\n' "$1"; }
fail() {
  printf '  \033[31m✗\033[0m %s\n' "$1"
  failures=$((failures + 1))
}
expect() { # expect <descripción> <comando…>
  local desc="$1"
  shift
  if "$@"; then pass "${desc}"; else fail "${desc}"; fi
}
step() { printf '\n\033[1m%s\033[0m\n' "$*"; }
quiet() { # quiet <log> <comando…>: guarda la salida y la muestra solo si falla
  local out="${WORK}/$1.log"
  shift
  "$@" >"${out}" 2>&1
  local rc=$?
  ((rc == 0)) || { sed 's/^/    | /' "${out}" | tail -n 25; }
  return "${rc}"
}
compose() { docker compose -f "${HERE}/compose.yml" "$@"; }
remote() {
  ssh -p "${FAKE_VPS_SSH_PORT}" -i "${FAKE_VPS_KEY}" -o BatchMode=yes -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR deploy@127.0.0.1 "$1"
}
current_rev() { remote "cat ${DEPLOY_PATH}/current/REVISION"; }
releases() { remote "ls -1 ${DEPLOY_PATH}/releases | wc -l"; }
http_code() { curl -sk -4 -o /dev/null -w '%{http_code}' "$@"; }
page() { curl -sk -4 "${SITE_URL}$1"; }
headers() { curl -skI -4 "${SITE_URL}$1"; }

# make_commit <texto> <mensaje> [padre]: commit suelto con otro lema en src/content.mjs
make_commit() {
  local idx="${WORK}/index" blob tree
  GIT_INDEX_FILE="${idx}" git -C "${ROOT}" read-tree "${3:-HEAD}"
  blob="$(git -C "${ROOT}" show "${3:-HEAD}:src/content.mjs" | sed "s|^  tagline: '.*',$|  tagline: '$1',|" |
    git -C "${ROOT}" hash-object -w --stdin)"
  GIT_INDEX_FILE="${idx}" git -C "${ROOT}" update-index --add --cacheinfo "100644,${blob},src/content.mjs"
  tree="$(GIT_INDEX_FILE="${idx}" git -C "${ROOT}" write-tree)"
  git -C "${ROOT}" commit-tree "${tree}" -p "${3:-HEAD}" -m "$2"
}

teardown() {
  compose down -v --remove-orphans >/dev/null 2>&1
  rm -rf "${WORK:?}"
}
if [[ "${KEEP}" == true ]]; then trap 'rm -rf "${WORK:?}"' EXIT; else trap teardown EXIT; fi
git_status_before="$(git -C "${ROOT}" status --porcelain)"

step "Arrancando el VPS falso"
compose down -v --remove-orphans >/dev/null 2>&1
quiet up compose up -d --build || exit 1
for _ in $(seq 1 60); do
  grep -q '\[fake-vps\] Listo' < <(compose logs vps 2>/dev/null) && break
  sleep 1
done
grep -q '\[fake-vps\] Listo' < <(compose logs vps) || { compose logs vps | tail -n 30; exit 1; }
for _ in $(seq 1 20); do remote true 2>/dev/null && break; sleep 1; done
expect "provisionado con deploy/server/provision-site.sh" remote true

step "Primer despliegue"
expect "bin/server-init" quiet init "${ROOT}/bin/server-init" "${CONF}"
expect "bin/deploy HEAD" quiet deploy1 "${ROOT}/bin/deploy" "${CONF}" HEAD
rev1="$(git -C "${ROOT}" rev-parse HEAD)"
expect "current/REVISION es HEAD" test "$(current_rev)" == "${rev1}"
expect "la portada responde 200" test "$(http_code "${SITE_URL}/")" == 200
expect "fuera de producción lleva noindex" grep -q 'noindex' < <(page /)
expect "robots.txt cerrado" grep -qx 'Disallow: /' < <(page /robots.txt)
expect "CSP estricta en la página" grep -q "script-src 'self'" < <(page /)
expect "REVISION no se sirve" test "$(http_code "${SITE_URL}/REVISION")" == 404
expect "páginas legales" test "$(http_code "${SITE_URL}/aviso-legal/")" == 200
expect "404 propia" grep -q 'Página no encontrada' < <(page /no-existe)
expect "X-Frame-Options DENY" grep -qi '^x-frame-options: DENY' < <(headers /)
expect "frame-ancestors 'none'" grep -qi "frame-ancestors 'none'" < <(headers /)
expect "HSTS también en /_astro/" grep -qi '^strict-transport-security' < <(headers "$(page / | grep -o '/_astro/[^"]*\.css' | head -n 1)")
css="$(page / | grep -o '/_astro/[^"]*\.css' | head -n 1)"
expect "el CSS viaja comprimido" grep -qi '^content-encoding: gzip' < <(curl -sk -4 -o /dev/null -D - -H 'Accept-Encoding: gzip' "${SITE_URL}${css}")
expect "y se guarda un año" grep -qi '^cache-control: max-age=31536000' < <(headers "${css}")
expect "el color de marca también, con huella" grep -qi '^cache-control: max-age=31536000' < <(headers "$(page / | grep -o '/brand.css?v=[0-9a-f]*' | head -n 1)")
expect "los iconos, una semana y con las cabeceras de seguridad" test "$(headers /favicon.svg | grep -ciE '^(cache-control: max-age=604800|x-frame-options)')" == 2
expect "la página se comprueba en cada visita" grep -qi '^cache-control: no-cache' < <(headers /)
expect "POST rechazado también en los ficheros" test "$(http_code -X POST "${SITE_URL}/favicon.svg")" == 403
expect "POST rechazado" test "$(http_code -X POST "${SITE_URL}/")" == 403
expect "ficheros ocultos denegados" test "$(http_code "${SITE_URL}/.env")" == 403

step "Nueva versión, limpieza y vuelta atrás"
rev2="$(make_commit 'Segunda versión de prueba' 'prueba 2')"
rev3="$(make_commit 'Tercera versión de prueba' 'prueba 3' "${rev2}")"
expect "bin/deploy versión 2" quiet deploy2 "${ROOT}/bin/deploy" "${CONF}" "${rev2}"
expect "bin/deploy versión 3" quiet deploy3 "${ROOT}/bin/deploy" "${CONF}" "${rev3}"
expect "se sirve la versión 3" grep -q 'Tercera versión de prueba' < <(page /)
expect "KEEP_RELEASES=2 conserva 2 releases" test "$(releases)" == 2
expect "bin/rollback" quiet rollback "${ROOT}/bin/rollback" "${CONF}"
expect "vuelve a la versión 2" test "$(current_rev)" == "${rev2}"
expect "y la sirve" grep -q 'Segunda versión de prueba' < <(page /)

step "Vistas previas"
# Las direcciones de una vista previa no llevan puerto: curl las lleva al VPS falso.
echo "connect-to = \":443:127.0.0.1:${FAKE_VPS_HTTPS_PORT}\"" >"${WORK}/.curlrc"
name_long="sitio-con-el-nombre-mas-largo-ab-0123456789"
in_preview() { # in_preview <nombre> <comando…>
  env CURL_HOME="${WORK}" PREVIEW_NAME="$1" PREVIEW_HOST=127.0.0.1 PREVIEW_PORT="${FAKE_VPS_SSH_PORT}" PREVIEW_DOMAIN=vistas.localhost \
    PREVIEW_SSH_OPTS="-i ${FAKE_VPS_KEY} -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR" "${@:2}"
}
pcurl() { CURL_HOME="${WORK}" curl -sk -4 "$@"; }
pcode() { pcurl -o /dev/null -w '%{http_code}' "$@"; }
sudo_preview() { remote "sudo -n /usr/local/sbin/foundry-preview-astro $1"; }
denied() { ! "$@" >/dev/null 2>&1; }
name1="$("${ROOT}/bin/preview" name)"
expect "el nombre lleva un sufijo al azar" grep -qE '^[a-z0-9-]+-[a-z0-9]{10}$' <<<"${name1}"
expect "y cambia cada vez" test "$("${ROOT}/bin/preview" name)" != "${name1}"
expect "sin crearla no se puede desplegar" denied in_preview "${name1}" "${ROOT}/bin/deploy" preview HEAD
expect "bin/preview create" quiet preview1 in_preview "${name1}" "${ROOT}/bin/preview" create
expect "repetirlo no falla" quiet preview1b in_preview "${name1}" "${ROOT}/bin/preview" create
expect "bin/deploy preview" quiet preview2 in_preview "${name1}" "${ROOT}/bin/deploy" preview HEAD
expect "la vista previa responde 200" test "$(pcode "https://${name1}.vistas.localhost/")" == 200
expect "con noindex en la página" grep -q 'content="noindex' < <(pcurl "https://${name1}.vistas.localhost/")
expect "y en la cabecera" grep -qi '^x-robots-tag: noindex' < <(pcurl -I "https://${name1}.vistas.localhost/")
expect "también en los ficheros" grep -qi '^x-robots-tag: noindex' < <(pcurl -I "https://${name1}.vistas.localhost/robots.txt")
expect "la web de producción no lleva esa cabecera" denied grep -qi '^x-robots-tag' < <(headers /)
expect "otra más, con el nombre más largo" quiet preview3 in_preview "${name_long}" "${ROOT}/bin/preview" create
expect "repetir create no toca la primera" test "$(pcode "https://${name1}.vistas.localhost/")" == 200
expect "un subdominio desconocido no enseña ninguna" test "$(pcode https://otra.vistas.localhost/)" == 404
expect "list da las dos" test "$(sudo_preview list | wc -l)" == 2

step "Vistas previas: lo que no se permite"
for bad in mi_sitio mi-sitio ../../etc '../../../etc-0123456789' 'a-0123456789' 'Sitio-0123456789' 'sitio-0123456789 otro'; do
  expect "create rechaza «${bad}»" denied sudo_preview "create '${bad}'"
  expect "delete rechaza «${bad}»" denied sudo_preview "delete '${bad}'"
done
expect "ni el sufijo de una web con otro nombre" denied sudo_preview "delete intruso-${name1##*-}"
expect "deploy no puede reinstalar" denied sudo_preview "install otro.localhost"
expect "ni usar sudo para otra cosa" denied remote "sudo -n id"
expect "ni cambiar lo que ejecuta root" denied remote "echo >> /opt/foundry-preview/astro/preview.sh"
root_preview() { compose exec -T vps "$@"; }
root_preview sed -i 's/^MAX_PREVIEWS=.*/MAX_PREVIEWS=2/' /etc/foundry-preview.conf
expect "no se pasa del máximo" denied sudo_preview "create sitio-abcdefghij"
expect "borrar pide confirmación" denied in_preview "${name1}" "${ROOT}/bin/preview" delete </dev/null
expect "y sin ella sigue en pie" test "$(pcode "https://${name1}.vistas.localhost/")" == 200

step "Vistas previas: borrado"
expect "bin/preview delete --yes" quiet preview4 in_preview "${name1}" "${ROOT}/bin/preview" delete --yes
expect "ya no responde" test "$(pcode "https://${name1}.vistas.localhost/")" == 404
expect "repetirlo no falla" quiet preview5 in_preview "${name1}" "${ROOT}/bin/preview" delete --yes
expect "no deja nada en el servidor" test -z "$(root_preview bash -c "find / -xdev \( -path /proc -o -path /sys -o -path /repo \) -prune -o \( -name '*${name1##*-}*' -print \)")"
expect "la otra vista previa sigue" test "$(sudo_preview list | wc -l)" == 1
expect "y la web de producción también" test "$(http_code "${SITE_URL}/")" == 200

step "Bloqueos"
expect "una ref vacía no despliega main" bash -c '! "$1" "$2" "" >/dev/null 2>&1' _ "${ROOT}/bin/deploy" "${CONF}"
remote "mkdir ${DEPLOY_PATH}/.deploy.lock"
expect "un despliegue en curso bloquea otro" bash -c '! "$1" "$2" HEAD >/dev/null 2>&1' _ "${ROOT}/bin/deploy" "${CONF}"
expect "y no cambia la web" test "$(current_rev)" == "${rev2}"
remote "rmdir ${DEPLOY_PATH}/.deploy.lock"
# En el repo de un cliente ya no queda relleno: entonces no hay nada que probar.
if git -C "${ROOT}" show HEAD:src/content.mjs | grep -q "['\"]CAMBIAR"; then
  expect "producción con textos CAMBIAR no compila" bash -c '! "$1" >"$2" 2>&1 && grep -q "textos «CAMBIAR»" "$2"' _ "${HERE}/build-production.sh" "${WORK}/prod.log"
fi

expect "la copia de trabajo no ha cambiado" test "$(git -C "${ROOT}" status --porcelain)" == "${git_status_before}"

echo
if ((failures)); then
  printf '\033[1;31m%d comprobaciones fallidas\033[0m\n' "${failures}"
  exit 1
fi
printf '\033[1;32mTodo correcto\033[0m\n'
