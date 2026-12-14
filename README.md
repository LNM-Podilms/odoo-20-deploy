# Odoo 20 Community con Docker Compose

Entorno de Odoo 20 Community autocontenido: un solo `compose.yaml` levanta PostgreSQL, crea la base de datos, instala los módulos definidos en `init/modules.txt` y arranca Odoo. No depende de otros archivos compose ni de un Makefile.

Las contraseñas no se guardan en el repositorio, en `compose.yaml`, en `.env` ni en variables de entorno de los contenedores (ver [Contraseñas y seguridad](#contraseñas-y-seguridad)).

## Requisitos

- Docker Engine con el plugin `docker compose` (v2.20 o superior).
- `openssl` en el equipo (lo usa `secrets.sh` para generar contraseñas).
- Puerto 8020 libre, o el que se configure en `ODOO_PORT`.

## Puesta en marcha

Todos los comandos se ejecutan desde este directorio.

1. **Generar contraseñas y configuración** (una sola vez):

   ```bash
   ./secrets.sh
   ```

   Crea `config/odoo.conf` a partir de `config/odoo.conf.example`, genera contraseñas aleatorias en `secrets/` y pide la contraseña maestra de Odoo. Si se deja vacía, se genera una aleatoria y se muestra **una sola vez**: debe guardarse en ese momento (por ejemplo, en un gestor de contraseñas), porque solo queda escrito su hash.

2. **Opcional: agregar `mcp_server`.** Ver [La carpeta addons](#la-carpeta-addons). Sin el módulo, la instalación sigue igual y lo omite con un aviso.

3. **Opcional: ajustar variables.** Copiar `.env.example` a `.env` y modificar puerto, nombre de base, idioma, país o datos de demostración. Sin `.env` se usan los valores por defecto.

4. **Levantar:**

   ```bash
   docker compose up -d --build
   ```

   La primera vez tarda varios minutos (construcción de la imagen, creación de la base e instalación de unos 77 módulos). El progreso se sigue con `docker compose logs -f init`.

5. **Ingresar** en `http://localhost:8020` con el usuario `admin` y la contraseña de `secrets/admin_password`:

   ```bash
   cat secrets/admin_password
   ```

## Cómo funciona

`compose.yaml` define tres servicios:

| Servicio | Función |
|---|---|
| `db` | PostgreSQL 16. Expone un *healthcheck*; los demás servicios esperan a que esté listo. |
| `init` | Ejecuta `init/init.sh` y termina. Crea la base si no existe e instala los módulos de `init/modules.txt`. Si algún módulo no queda instalado, termina con error y `web` no arranca. |
| `web` | Odoo. Arranca solo cuando `init` terminó correctamente. Publica el puerto `ODOO_PORT` (por defecto 8020). |

`init` se ejecuta en **cada** arranque:

- Si la base ya existe, no se vuelve a crear.
- Los módulos ya instalados se omiten; los agregados a `init/modules.txt` desde el último arranque se instalan.
- Al final verifica que todos los módulos de la lista estén en estado instalado.

La base se crea con `odoo db init`, con el idioma (`ODOO_LANG`), el país de la compañía (`COUNTRY_CODE`, que determina la localización contable, por ejemplo `l10n_ar`), el usuario admin y la opción de datos de demostración (`DEMO`).

La imagen se construye con `Dockerfile` a partir de `odoo:20.0` y agrega las dependencias Python de `mcp_server` (`authlib`, `packaging`). El código de los módulos no forma parte de la imagen: se monta desde `addons/`.

### Estructura

```
.
├── compose.yaml            Servicios db, init y web
├── Dockerfile              Imagen de Odoo 20 + dependencias de mcp_server
├── secrets.sh              Genera contraseñas, odoo.conf y hash de la contraseña maestra
├── .env.example            Variables configurables (sin contraseñas)
├── addons/                 Módulos adicionales (ver más abajo)
├── config/
│   ├── odoo.conf.example   Plantilla versionada de la configuración de Odoo
│   └── odoo.conf           Configuración real (generada, no versionada)
├── init/
│   ├── init.sh             Crea la base e instala los módulos
│   └── modules.txt         Lista de módulos a instalar
└── secrets/                Contraseñas (generadas, no versionadas)
```

## La carpeta addons

`addons/` se monta en los contenedores como `/mnt/extra-addons` y es la ruta de módulos adicionales de Odoo (`addons_path` en `odoo.conf`). Todo módulo cuya carpeta esté ahí (con su `__manifest__.py`) queda disponible para instalar, además de los módulos estándar de Odoo que trae la imagen.

En el repositorio la carpeta está vacía (solo contiene `.gitkeep` para que exista al clonar). Con la carpeta vacía, Odoo registra la advertencia `invalid addons directory '/mnt/extra-addons'`, que no afecta el funcionamiento.

Usos previstos:

- **`mcp_server`** (much. Consulting, licencia OPL-1). Expone un servidor MCP en `/mcp`. Su licencia no permite redistribuirlo, por eso está excluido en `.gitignore` y debe descargarse por separado:
  1. Descargar el zip desde <https://apps.odoo.com/apps/modules/20.0/mcp_server> (gratuito, requiere iniciar sesión en odoo.com).
  2. Descomprimirlo en `addons/` de forma que exista `addons/mcp_server/__manifest__.py`.
  3. Levantar o reiniciar: `init` lo instala automáticamente porque figura en `init/modules.txt`.
  4. Activarlo en *Ajustes > MCP Server*, habilitar modelos en *Ajustes > Técnico > MCP* y agregar usuarios al grupo *MCP User*.
- **Módulos propios o de terceros.** Se copian en `addons/<nombre_modulo>/`. Para que se instalen automáticamente, se agrega su nombre a `init/modules.txt`; si no, se instalan a mano desde *Aplicaciones* (actualizando antes la lista de aplicaciones).

Los cambios de código Python o de vistas en un módulo ya instalado requieren actualizarlo (ver [Operaciones habituales](#operaciones-habituales)).

## Módulos que se instalan

`init/modules.txt` contiene un módulo por línea; las líneas que empiezan con `#` son comentarios. La lista corresponde a los módulos de producción en Odoo 18, sin los que en Odoo 20 se fusionaron en otros:

| Módulo en 18 | En 20 forma parte de |
|---|---|
| `base_vat` | `base` |
| `l10n_latam_base` | `account` |
| `hr_contract` | `hr` |
| `pos_epson_printer`, `pos_self_order_epson_printer` | `point_of_sale` |

Las dependencias de cada módulo se instalan solas, por eso la base termina con más módulos instalados que los de la lista.

## Configuración (.env)

| Variable | Por defecto | Uso |
|---|---|---|
| `ODOO_TAG` | `20.0` | Tag de la imagen base `odoo`. Para reproducibilidad, puede fijarse a un tag con fecha (por ejemplo `20.0-20261203`). |
| `ODOO_PORT` | `8020` | Puerto del equipo donde se publica Odoo. |
| `POSTGRES_USER` | `odoo` | Usuario de PostgreSQL. |
| `ODOO_DB` | `odoo` | Nombre de la base que crea `init`. |
| `ADMIN_LOGIN` | `admin` | Usuario administrador de la base. |
| `ODOO_LANG` | `es_AR` | Idioma de la base. |
| `COUNTRY_CODE` | `ar` | País de la compañía principal. |
| `DEMO` | `false` | `true` para cargar datos de demostración. |

`ODOO_DB`, `ADMIN_LOGIN`, `ODOO_LANG`, `COUNTRY_CODE` y `DEMO` solo tienen efecto al crear la base. Cambiarlos después no modifica una base existente.

## Contraseñas y seguridad

| Contraseña | Dónde está | Cómo llega a Odoo |
|---|---|---|
| PostgreSQL | `secrets/db_password` | *Secret* de Docker montado en `/run/secrets/db_password`. PostgreSQL lo lee con `POSTGRES_PASSWORD_FILE`; Odoo y `init` lo cargan en `PGPASSWORD` al iniciar el proceso. |
| Admin de Odoo | `secrets/admin_password` | *Secret* de Docker; `init` lo usa solo al crear la base. Dentro de la base, Odoo la guarda hasheada. |
| Maestra (gestor de bases) | Solo su hash en `config/odoo.conf` | Hash `pbkdf2-sha512` con 600 000 iteraciones, el mismo esquema que usa Odoo. La contraseña no se guarda en ningún archivo. |

Medidas aplicadas:

- `secrets/` tiene permisos `700`: solo el usuario propietario accede. Los archivos internos quedan en `644` porque Docker Compose (sin Swarm) los monta tal cual y el usuario de Odoo en el contenedor (uid 100) necesita leerlos; la protección la da la carpeta.
- Ninguna contraseña aparece en `docker inspect` ni en los argumentos de los procesos de `web`.
- `secrets/`, `config/odoo.conf` y `.env` están en `.gitignore`.

Limitaciones conocidas:

- Las contraseñas de PostgreSQL y del admin están en texto plano dentro de `secrets/`. En una sola máquina con Docker Compose no hay alternativa sin un gestor de secretos externo (Docker Swarm, Vault, etc.).
- Durante la creación de la base (una sola vez), la contraseña del admin se pasa como argumento a `odoo db init` dentro del contenedor `init`.
- Si `./secrets.sh` se ejecuta sin terminal (por ejemplo, en un pipeline de CI) y genera la contraseña maestra, la imprime en la salida estándar, que puede quedar guardada en los logs.
- Este entorno está pensado para desarrollo y pruebas. Para usarlo en producción, ver [Antes de usarlo en producción](#antes-de-usarlo-en-producción).

### Antes de usarlo en producción

La configuración actual no está preparada para exponerse a Internet ni para uso real. Falta lo siguiente:

**Red y acceso**

- **Puerto publicado en todas las interfaces.** `ports: "8020:8069"` acepta conexiones desde cualquier red y por HTTP sin cifrar. Hay que publicarlo solo en `127.0.0.1:${ODOO_PORT}:8069` y ponerle adelante un proxy inverso con HTTPS (nginx, Caddy, Traefik).
- **Proxy.** Con el proxy hay que agregar `proxy_mode = True` en `odoo.conf` y enrutar `/websocket` al puerto 8072 (*gevent*) cuando se usan workers.
- **Gestor de bases expuesto.** Sin `list_db = False` ni `dbfilter`, `/web/database/manager` es accesible desde afuera. Lo protege la contraseña maestra, pero desde ahí se pueden descargar o borrar bases, y la contraseña puede atacarse por fuerza bruta.

**Usuarios y contraseñas**

- **Nombres predecibles.** El usuario `admin` y la base `odoo` son los valores por defecto. Conviene cambiar `ADMIN_LOGIN` (y, opcionalmente, `ODOO_DB`) en `.env` antes de crear la base.
- **Contraseña del admin en texto plano.** Después del primer ingreso, cambiarla desde Odoo, activar la verificación en dos pasos (`auth_totp`) y borrar `secrets/admin_password` o moverlo a un gestor de contraseñas.

**Rendimiento y disponibilidad**

- **Sin workers.** Odoo corre en modo multihilo (`workers = 0`), que no sirve para varios usuarios simultáneos. Hay que configurar `workers`, `max_cron_threads`, `limit_memory_soft`, `limit_memory_hard`, `limit_time_cpu` y `limit_time_real` en `odoo.conf`.
- **`init` en cada arranque.** Si un módulo falla al instalarse, `web` no arranca, y un reinicio del servidor deja el servicio caído. En producción conviene ejecutar `init` solo al desplegar cambios.
- **Imagen sin versión fija.** `ODOO_TAG=20.0` es un tag móvil: un `--build` puede traer otra versión de Odoo sin aviso. Conviene fijarlo a un tag con fecha (por ejemplo `20.0-20261203`).

**Datos**

- **Sin copias de seguridad.** Hay que respaldar la base (`pg_dump`) y el filestore (volumen `odoo-web-data`) con regularidad, y verificar que las copias se puedan restaurar.

**Módulos con acceso público**

- `website`, `website_sale`, `im_livechat` y `auth_signup` publican páginas y formularios. Hay que revisar que el registro de usuarios esté en *Solo por invitación* (*Ajustes > Permisos*) y configurar reCAPTCHA (`google_recaptcha`).
- `mcp_server` expone `/mcp`. Hay que habilitar solo los modelos necesarios y asignar el grupo *MCP User* solo a quien lo necesite.

**Configuración funcional (no es de seguridad)**

- La base se crea con `odoo db init`, que no pasa por el asistente de configuración inicial: solo define el país y el idioma. La compañía queda como *My Company*, sin CUIT, dirección, condición frente al IVA ni puntos de venta. Hay que completar esos datos (*Ajustes > Compañías* y *Contabilidad > Configuración*) antes de facturar.

### Cambiar contraseñas

- **Maestra:** `./secrets.sh --master` y luego `docker compose restart web`.
- **PostgreSQL o admin en una base existente:** editar el archivo en `secrets/` no alcanza, porque la base guarda su propia copia. Hay que cambiarla también en la base:

  ```bash
  # PostgreSQL (después de escribir la nueva en secrets/db_password)
  docker compose exec -T db bash -c \
    'psql -U odoo -d postgres -v pw="$(< /run/secrets/db_password)" <<< "ALTER USER odoo PASSWORD :'"'"'pw'"'"';"'
  docker compose restart web
  ```

  La contraseña del admin se cambia desde Odoo (*Ajustes > Usuarios*) y conviene actualizar `secrets/admin_password` para que coincidan.

## Operaciones habituales

```bash
docker compose logs -f web          # logs de Odoo
docker compose logs init            # resultado de la última instalación
docker compose stop                 # detener (conserva los datos)
docker compose up -d                # volver a levantar
docker compose up -d --build        # reconstruir la imagen (por ejemplo, tras cambiar ODOO_TAG)
```

Comandos de Odoo sobre la base. Como la contraseña de PostgreSQL se carga desde el *secret*, se ejecutan a través de `bash`:

```bash
# Actualizar un módulo tras cambiar su código
docker compose run --rm --no-deps --entrypoint bash web -c \
  'export PGPASSWORD="$(< /run/secrets/db_password)"; odoo module upgrade -c /etc/odoo/odoo.conf -d odoo mi_modulo'
docker compose restart web

# Listar módulos y su estado
docker compose run --rm --no-deps --entrypoint bash web -c \
  'export PGPASSWORD="$(< /run/secrets/db_password)"; odoo module list -c /etc/odoo/odoo.conf -d odoo'
```

### Empezar de cero

> **Atención:** borra la base de datos y el filestore (adjuntos) de forma irreversible.

```bash
docker compose down -v
docker compose up -d --build
```

Las contraseñas de `secrets/` se reutilizan para la base nueva.

## Qué se sube al repositorio

Se versiona: `compose.yaml`, `Dockerfile`, `secrets.sh`, `.env.example`, `config/odoo.conf.example`, `init/`, `addons/.gitkeep`, los módulos propios en `addons/` y este README.

No se versiona (`.gitignore`): `secrets/`, `config/odoo.conf`, `.env`, `addons/mcp_server/` y archivos `.zip` en `addons/`.

Antes del primer *push* conviene revisar lo que se va a subir:

```bash
git status --ignored
```
