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

Cada entorno es un `deploy/<entorno>.conf` (ver `deploy/production.conf`).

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
certbot certonly --webroot -w /var/www/html -d cliente.com -d www.cliente.com --deploy-hook 'systemctl reload nginx'
```

```bash
deploy/server/provision-site.sh SITIO cliente.com
```

Después, desde tu máquina: `bin/server-init production` y `bin/deploy production`.

### Vistas previas

Opcional: producción no necesita nada de esto. Son webs temporales para enseñar el trabajo
al cliente, en `https://<sitio>-<azar>.<dominio>`.
Van en **un servidor solo para ellas**, nunca en el de producción, que también
puede alojar las de wordpress-foundry. Llevan `noindex` y el nombre no se puede adivinar, pero no
piden contraseña: no pongas en ellas datos reales de clientes.

Una vez por servidor, como root y con lo de «Preparar el VPS» hecho:

1. Apunta en el DNS `*.vistas.ejemplo.com` al servidor. Mejor un dominio distinto del de tu negocio.
2. Saca el certificado comodín. Necesita el complemento de certbot de tu proveedor de DNS
   (`python3-certbot-dns-…`), que es lo que permite renovarlo solo:

   ```bash
   certbot certonly --dns-PROVEEDOR -d '*.vistas.ejemplo.com' --cert-name vistas.ejemplo.com --deploy-hook 'systemctl reload nginx'
   ```

3. Desde una copia de **esta plantilla** (no del repositorio de un cliente):

   ```bash
   apt install -y sudo && deploy/server/preview.sh install vistas.ejemplo.com
   ```

   Repítelo para actualizarlo. Copia `deploy/server/` a `/opt/foundry-preview/astro` y
   deja a `deploy` pedir a root solo tres cosas: crear, borrar y listar vistas previas.
   También cambia el sitio por defecto de nginx por un 404, para que un subdominio
   desconocido no enseñe la web de otro cliente.

Por cada web, desde tu máquina:

```bash
export PREVIEW_HOST=<servidor> PREVIEW_DOMAIN=vistas.ejemplo.com PREVIEW_NAME="$(bin/preview name)"
```

Guarda ese nombre: hace falta para actualizarla y borrarla.

```bash
bin/preview create && bin/deploy preview
```

```bash
bin/preview delete
```


Límites: 40 vistas previas por servidor (`MAX_PREVIEWS` en `/etc/foundry-preview.conf`).
En el servidor, `foundry-preview-astro list` dice cuáles hay y desde cuándo.

## Pruebas

```bash
make test
```

```bash
make test-vps
```

`make test` prueba el lector del manifiesto. `make test-vps` despliega en un VPS falso
(Debian 13 en Docker) y comprueba cabeceras, noindex, nuevas versiones, limpieza de
releases, vuelta atrás, las vistas previas (alta, límites, permisos y borrado), el bloqueo de despliegues simultáneos y que producción no
compila con relleno.

## Dependencias

Solo `astro` (MIT). `npm audit` avisa de `css-what` (moderada, vía `svgo`): solo
procesa los SVG propios durante el build, no entradas de terceros, así que aquí no es
explotable. Se revisará cuando Astro actualice `svgo`.
