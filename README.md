<div align="center">
  <img src="public/favicon.svg" width="88" height="88" alt="" />
  <h1>Astro Foundry</h1>
  <p><strong>Webs corporativas ligeras, listas para servir como archivos estáticos</strong></p>

<img alt="Astro" src="https://img.shields.io/badge/Astro-54289f?style=flat-square" />
<img alt="Node 22.23+" src="https://img.shields.io/badge/Node%2022.23+-286341?style=flat-square" />
<img alt="HTML" src="https://img.shields.io/badge/HTML-a4421e?style=flat-square" />
<img alt="CSS" src="https://img.shields.io/badge/CSS-205798?style=flat-square" />

[Crear un sitio](#crear-un-sitio-independiente) · [Personalizar](#personalizar-la-copia) · [Pruebas](#pruebas) · [Despliegue](#despliegue)

</div>

Para negocios que quieren presentar sus servicios y recibir consultas. Astro genera HTML y CSS sin JavaScript en el navegador. Puedes usar la plantilla por separado o integrarla con Wivero mediante `foundry.conf`, el mismo contrato que utiliza WordPress Foundry.

| Para cambiar… | Edita… |
| --- | --- |
| Nombre, servicios y textos | [Contenido del negocio](src/content.mjs) |
| Dominio y color | `foundry.conf` · El [manifiesto web](src/pages/site.webmanifest.ts) toma el nombre y el color al compilar. |
| Símbolo de cabecera y accesos directos | [Recursos públicos](public) · Sustituye `favicon.svg`, `favicon.ico`, `apple-touch-icon.png` y los PNG de 32, 192 y 512 px. |

Si el cliente necesita editar contenidos desde un panel o gestionar ventas, valora WordPress Foundry.

## Crear un sitio independiente

Desde un clon de la plantilla, con Git, Bash, tar y Python 3.9+ con zonas horarias.
El directorio padre debe existir. El nombre de la carpeta admite de 2 a 32 letras
minúsculas, dígitos y guiones, debe empezar por letra y terminar en letra o número.

```bash
bin/new-site ../cafe-sur --title "Café del Sur" --set TIMEZONE=Atlantic/Canary --set BRAND_COLOR=#165346
cd ../cafe-sur
make install
make dev
```

Abre http://localhost:4321. Edita `src/content.mjs` y configura `DOMAIN` antes de producción. Sin `FORM_ENDPOINT` se muestran los datos de contacto. Usa `make build` para comprobar la vista previa.

La copia sale del último commit local de la plantilla. No arrastra el historial,
los remotos ni archivos locales sin versionar. Usa siempre un clon base sin datos
de clientes. El nuevo repositorio queda en `main` sin commits. Revisa
`foundry.conf` y los cambios antes del primer commit. La creación no instala
dependencias ni publica el sitio. Añade `--dry-run` para validar sin escribir el destino.

### Automatizar con Wivero

El mismo comando acepta el `foundry.conf` de Wivero, sin acceso a su API ni claves.
Elige una de estas alternativas desde el clon base.

```bash
bin/new-site ../otro-sitio --manifest /ruta/al/foundry.conf
bin/new-site ../otro-sitio --manifest - < /ruta/al/foundry.conf
```

La importación conserva `SITE_NAME` aunque la carpeta se llame de otra forma.
Usa el formato de Wivero con valores entrecomillados, `CONTRACT='1'`, `STACK`,
`SITE_NAME` y `SITE_TITLE`. La salida JSON indica pila, nombre, ruta, revisión
y si se creó el proyecto. Un fallo devuelve un código distinto de cero. No se
sobrescriben carpetas existentes. El runner de Wivero puede seguir escribiendo
directamente el manifiesto en su copia como hasta ahora.

## Personalizar la copia

1. Revisa el nombre, título y dominio en `foundry.conf`.
2. Escribe los textos y datos del negocio en `src/content.mjs`. Lo que empieza por
   `CAMBIAR:` es relleno: **el build de producción falla mientras quede alguno**.
3. El color del cliente es `BRAND_COLOR`, en `foundry.conf`. Si es claro, los enlaces usan un tono más oscuro para que se lean. El resto de estilos está en `src/styles/global.css`.

Los comandos de Make usan Docker. Con Node 22.23.4+ puedes usar `npm ci` y `npm run dev`.

## Rendimiento

La plantilla pesa menos de 10 KB por página, sin JavaScript ni fuentes externas.

- **Imágenes:** ponlas en `src/` y úsalas con `<Image>` de `astro:assets`, que las reduce y las pasa a WebP con huella en el nombre. Las que van bajo el primer pantallazo, con `loading="lazy"`; la principal, con `loading="eager"` y `fetchpriority="high"`. `npm run verify` falla si una imagen no lleva `alt`, `width` y `height`, o pasa de 500 KB.
- **Caché:** nginx comprime los textos y guarda un año lo que lleva huella (`/_astro/` y `brand.css`) y una semana el resto de ficheros. Las páginas se comprueban en cada visita: un despliegue se ve al momento.
- **Sin conexión:** no hay página propia, a propósito. Exigiría añadir JavaScript a una web que solo se lee.

Los servidores ya preparados conservan su vhost: `provision-site.sh` no toca lo que existe. Para aplicarles una mejora de `deploy/server/nginx-site.conf`, copia los cambios a `/etc/nginx/sites-available/<sitio>` y ejecuta `nginx -t && systemctl reload nginx`.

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
