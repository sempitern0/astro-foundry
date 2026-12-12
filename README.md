# astro-foundry

Plantilla para webs corporativas estáticas con [Astro](https://astro.build): sin
base de datos, sin panel y sin JavaScript en el navegador. Es la hermana de
[wordpress-foundry](https://github.com/sempitern0/wordpress-foundry): mismo manifiesto
(`foundry.conf`) y mismo despliegue atómico por rsync a un VPS. WordPress Factory
la elige cuando el cliente no necesita tienda, reservas, área privada, pagos ni blog.

## Empezar

1. Copia `foundry.conf` del proyecto en WordPress Factory («Más opciones → Descargar archivo para el técnico», solo el titular).
2. Escribe los textos y datos del negocio en `src/content.mjs`. Lo que empieza por
   `CAMBIAR:` es relleno: **el build de producción falla mientras quede alguno**.
3. El color del cliente es `BRAND_COLOR`, en `foundry.conf`. Si es claro, los enlaces usan un tono más oscuro para que se lean. El resto de estilos está en `src/styles/global.css`.

```bash
make install
```

```bash
make dev
```

La web de desarrollo queda en http://localhost:4321. Sin Node 22.23+ en el equipo,
los comandos usan Docker (`NODE_IMAGE`).

## Seguridad

- **Manifiesto sin ejecutar.** El build lee `foundry.conf` con `lib/manifest.mjs`,
  que solo admite `CLAVE='valor'` literales y lo valida con `contract.json`, el mismo
  fichero que usa la fábrica. `bin/*` lo cargan con bash tras comprobar que no trae código.
- **CSP estricta** en cada página (`<meta>` generada desde el manifiesto): sin scripts
  ni estilos en línea, formularios solo hacia el propio sitio o `FORM_ENDPOINT`.
  `npm run verify` falla si el build trae código en línea.
- **Sin indexar salvo producción.** Cualquier entorno que no se llame `production`
  lleva `noindex` y `robots.txt` cerrado. Producción exige `DOMAIN`.
- **nginx solo lee.** Sin PHP, sin usuario de sistema ni base de datos por sitio;
  `POST` y ficheros ocultos rechazados; `REVISION` queda fuera de la carpeta pública.
- **SSH por clave** con `BatchMode`: nunca pide contraseña ni acepta una huella nueva
  a ciegas (debe estar en `known_hosts`).
- **Formulario sin datos propios.** Con `FORM_ENDPOINT` vacío la web solo muestra
  correo y teléfono. Con él, un formulario HTML con campo trampa y aceptación de la
  privacidad envía a ese servicio, que pasa a ser encargado del tratamiento.

## Despliegue

```
/srv/www/<sitio>/
  releases/<fecha>-<sha>/   una release por despliegue (se conservan KEEP_RELEASES)
    REVISION                commit desplegado (no se sirve)
    public/                 el build (dist/)
  current -> releases/…     lo que sirve nginx
```

```bash
bin/deploy production
```

```bash
bin/rollback production
```

`bin/deploy` exporta el commit (por defecto `main`) con `git archive`, ejecuta `npm ci`,
el build con `SITE_ENV=<entorno>` y `npm run verify`, sube por rsync reutilizando lo que
no cambia, cambia `current` de forma atómica y comprueba la portada. Si falla, vuelve
sola a la release anterior. Solo puede haber un despliegue a la vez (`.deploy.lock`).

Cada entorno es un `deploy/<entorno>.conf` (ver `deploy/production.conf`). Una vista
previa es otro entorno con su `SITE_URL`.

### Preparar el VPS

Debian 13 o Ubuntu 24.04 con acceso root (un VPS de Hostinger sirve; el alojamiento
compartido no). Una vez por servidor, como root:

```bash
apt update && apt install -y nginx rsync curl certbot unattended-upgrades
```

```bash
useradd --create-home --shell /bin/bash deploy
```

Pega tu clave pública en `/home/deploy/.ssh/authorized_keys` (carpeta 700, fichero 600,
de `deploy`), cierra el acceso por contraseña (`PasswordAuthentication no`) y abre solo
22, 80 y 443. Si el servidor también aloja sitios de wordpress-foundry, `deploy` es el
mismo usuario.

Cada sitio, como root y desde una copia del repo en el servidor (`SITIO` es `SITE_NAME`
con `_`):

```bash
certbot certonly --webroot -w /var/www/html -d cliente.com -d www.cliente.com
```

```bash
deploy/server/provision-site.sh SITIO cliente.com
```

Después, desde tu máquina: `bin/server-init production` y `bin/deploy production`.

## Pruebas

```bash
make test
```

```bash
make test-vps
```

`make test` prueba el lector del manifiesto. `make test-vps` despliega en un VPS falso
(Debian 13 en Docker) y comprueba cabeceras, noindex, nuevas versiones, limpieza de
releases, vuelta atrás, el bloqueo de despliegues simultáneos y que producción no
compila con relleno.

## Dependencias

Solo `astro` (MIT). `npm audit` avisa de `css-what` (moderada, vía `svgo`): solo
procesa los SVG propios durante el build, no entradas de terceros, así que aquí no es
explotable. Se revisará cuando Astro actualice `svgo`.
