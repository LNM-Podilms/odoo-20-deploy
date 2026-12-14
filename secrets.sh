#!/bin/bash
# Genera las contraseñas de este Odoo 20. Correr desde la consola del sistema
# (necesita docker), antes del primer `docker compose up`.
#
#   ./secrets.sh            crea lo que falte; no toca lo que ya existe
#   ./secrets.sh --master   cambia la contraseña maestra (aunque ya exista)
#
# Qué genera:
#   secrets/db_password     contraseña de PostgreSQL (aleatoria)
#   secrets/admin_password  contraseña del usuario admin de Odoo (aleatoria)
#   config/odoo.conf        copia de config/odoo.conf.example (si no existe) con
#                           admin_passwd = hash pbkdf2-sha512 de la contraseña
#                           maestra. La contraseña maestra en sí NO se guarda:
#                           se muestra una sola vez al generarla.
#
# Permisos: secrets/ queda 700 (solo tu usuario entra). Los archivos quedan 644
# porque compose (sin Swarm) los monta tal cual y el usuario de los contenedores
# (odoo, uid 100) tiene que poder leerlos; la carpeta 700 es la que los protege
# en el host.
#
# Importante: la contraseña de PostgreSQL y la del admin se aplican solo al
# crear los volúmenes y la base. Cambiar los archivos después no cambia las
# contraseñas ya guardadas en una base existente.
set -euo pipefail
cd "$(dirname "$0")"

CONF=config/odoo.conf
rotate_master=false
[ "${1:-}" = "--master" ] && rotate_master=true

random_password() {
    openssl rand -base64 32 | tr -d '/+=\n' | cut -c1-24
}

if [ ! -f "$CONF" ]; then
    cp config/odoo.conf.example "$CONF"
    chmod 644 "$CONF"
    echo "$CONF creado desde config/odoo.conf.example."
fi

mkdir -p secrets
chmod 700 secrets
for name in db_password admin_password; do
    file="secrets/$name"
    if [ -s "$file" ]; then
        echo "secrets/$name ya existe, no se cambia."
    else
        random_password > "$file"
        echo "secrets/$name generado."
    fi
    chmod 644 "$file"
done

if grep -qE '^admin_passwd = \$pbkdf2-sha512\$' "$CONF" && ! $rotate_master; then
    echo "La contraseña maestra ya está hasheada en $CONF (para cambiarla: ./secrets.sh --master)."
else
    if [ -t 0 ]; then
        read -rsp "Contraseña maestra nueva (vacío = generar una aleatoria): " master; echo
    else
        master=""
    fi
    generated=false
    if [ -z "$master" ]; then
        master="$(random_password)"
        generated=true
    fi
    # El hash lo calcula passlib dentro de la imagen de Odoo, con el mismo
    # algoritmo y rondas que odoo/tools/config.py (pbkdf2_sha512, 600.000).
    # La contraseña viaja por stdin, no por argumentos (no aparece en `ps`).
    hash="$(printf '%s' "$master" | docker compose run --rm --no-deps -T --entrypoint python3 web -c \
        'import sys; from passlib.context import CryptContext; print(CryptContext(["pbkdf2_sha512"], pbkdf2_sha512__rounds=600_000).hash(sys.stdin.read()))')"
    case "$hash" in
        '$pbkdf2-sha512$'*) ;;
        *) echo "No se pudo calcular el hash de la contraseña maestra." >&2; exit 1 ;;
    esac
    tmp="$(mktemp "$CONF.XXXXXX")"
    awk -v h="$hash" '/^admin_passwd[[:space:]]*=/ { print "admin_passwd = " h; next } { print }' "$CONF" > "$tmp"
    chmod 644 "$tmp"
    mv "$tmp" "$CONF"
    echo "Hash de la contraseña maestra guardado en $CONF."
    if $generated; then
        echo ""
        echo "  Contraseña maestra: $master"
        echo "  Guardala ahora (gestor de contraseñas): no queda escrita en ningún lado."
        echo ""
    fi
    echo "Si Odoo ya está corriendo, reinicialo para que tome el cambio: docker compose restart web"
fi

echo "Contraseña del admin de Odoo: secrets/admin_password (válida solo para bases nuevas)."
