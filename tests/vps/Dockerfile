# VPS falso para tests/vps/run.sh: Debian 13 con lo que pide el README
# (nginx, ssh y rsync). El provisionado lo hace entrypoint.sh desde /repo.
FROM debian:trixie-slim

RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      nginx rsync curl ca-certificates openssl openssh-server sudo \
    && rm -rf /var/lib/apt/lists/*

ENTRYPOINT ["/repo/tests/vps/entrypoint.sh"]
