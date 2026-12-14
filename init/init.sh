#!/bin/bash
# Lo corre el servicio `init` de compose.yaml antes de levantar `web`:
#   1. crea la base ODOO_DB si no existe (idioma, país y usuario admin);
#   2. instala los módulos de modules.txt (los ya instalados se saltean).
# La conexión a PostgreSQL sale de las variables PG* (PGHOST, PGUSER, ...);
# las contraseñas, de los secrets montados en /run/secrets/.
set -euo pipefail

CONF=/etc/odoo/odoo.conf
if [ ! -f "$CONF" ]; then
    echo "ERROR: falta config/odoo.conf. Correr antes ./secrets.sh (ver README.md)." >&2
    exit 1
fi
if ! grep -qE '^admin_passwd = \$pbkdf2-sha512\$' "$CONF"; then
    echo "AVISO: config/odoo.conf no tiene contraseña maestra; el gestor de bases queda bloqueado. Ver ./secrets.sh --master."
fi

PGPASSWORD="$(< /run/secrets/db_password)"
export PGPASSWORD
DB="${ODOO_DB:-odoo}"
MODULES_FILE=/opt/init/modules.txt

if psql -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname = '${DB}'" | grep -q 1; then
    echo "La base '${DB}' ya existe, no se crea de nuevo."
else
    echo "Creando base '${DB}' (${ODOO_LANG}, país ${COUNTRY_CODE}, demo=${DEMO})..."
    demo_flag=()
    [ "${DEMO}" = "true" ] && demo_flag=(--with-demo)
    odoo db -c "$CONF" init "$DB" \
        --language "$ODOO_LANG" \
        --country "$COUNTRY_CODE" \
        --username "$ADMIN_LOGIN" \
        --password "$(< /run/secrets/admin_password)" \
        "${demo_flag[@]}"
fi

# Módulos: sin comentarios ni líneas vacías. mcp_server solo si está en addons/.
mapfile -t modules < <(sed -e 's/#.*//' -e 's/[[:space:]]//g' "$MODULES_FILE" | grep -v '^$')
if [ ! -f /mnt/extra-addons/mcp_server/__manifest__.py ]; then
    echo "AVISO: no está addons/mcp_server; se sigue sin el módulo MCP."
    mapfile -t modules < <(printf '%s\n' "${modules[@]}" | grep -vx mcp_server)
fi

echo "Instalando ${#modules[@]} módulos en '${DB}'... la primera vez tarda varios minutos."
odoo module install -c "$CONF" -d "$DB" "${modules[@]}"

# Verificación: los que no quedaron instalados (nombre mal escrito, dependencia rota...).
list=$(printf "'%s'," "${modules[@]}")
missing=$(psql -d "$DB" -tAc "SELECT string_agg(m, ', ') FROM unnest(ARRAY[${list%,}]) AS m
    WHERE m NOT IN (SELECT name FROM ir_module_module WHERE state = 'installed')")
if [ -n "$missing" ]; then
    echo "ERROR: no quedaron instalados: ${missing}" >&2
    exit 1
fi
echo "Listo: ${#modules[@]} módulos instalados en '${DB}'."
