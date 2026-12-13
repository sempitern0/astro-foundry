#!/usr/bin/env bash
#
# Provisiona el VPS falso como dice el README, con deploy/server/provision-site.sh.
# Lo propio de la prueba (marcado «PRUEBA»): certificado autofirmado y sin systemd.

set -euo pipefail
log() { printf '[fake-vps] %s\n' "$*"; }

log "Usuario deploy"
useradd --create-home --shell /bin/bash deploy
install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
install -m 600 -o deploy -g deploy /run/fake-vps/id.pub /home/deploy/.ssh/authorized_keys
ssh-keygen -A >/dev/null
mkdir -p /run/sshd
echo "PasswordAuthentication no" >/etc/ssh/sshd_config.d/foundry.conf

log "Certificado (PRUEBA: autofirmado en lugar de certbot)"
install -d /etc/letsencrypt/live/localhost
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj "/CN=localhost" \
  -keyout /etc/letsencrypt/live/localhost/privkey.pem \
  -out /etc/letsencrypt/live/localhost/fullchain.pem 2>/dev/null

/repo/deploy/server/provision-site.sh mi_sitio localhost

log "Vistas previas (PRUEBA: el comodín también es autofirmado)"
install -d /etc/letsencrypt/live/vistas.localhost
cp /etc/letsencrypt/live/localhost/*.pem /etc/letsencrypt/live/vistas.localhost/
/repo/deploy/server/preview.sh install vistas.localhost

log "nginx (PRUEBA: sin systemd, se arranca a mano)"
nginx
log "Listo"
exec /usr/sbin/sshd -D -e
