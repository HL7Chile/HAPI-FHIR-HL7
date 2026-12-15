#!/bin/sh
# Administra usuarios (consumers) de basic auth en Kong.
#
#   ./kong/kong-users.sh add <usuario> <password>
#   ./kong/kong-users.sh passwd <usuario> <password>
#   ./kong/kong-users.sh list
#   ./kong/kong-users.sh delete <usuario>
#
# Por defecto habla con la Admin API publicada en http://127.0.0.1:8001
# (solo accesible desde el propio host). Cambiar con KONG_ADMIN_URL.
set -eu

ADMIN="${KONG_ADMIN_URL:-http://127.0.0.1:8001}"

uso() { sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

cmd="${1:-}"
case "$cmd" in
  add)
    [ $# -eq 3 ] || uso
    curl -fsS -o /dev/null -X PUT "${ADMIN}/consumers/$2"
    curl -fsS -o /dev/null -X POST "${ADMIN}/consumers/$2/basic-auth" \
      --data-urlencode "username=$2" --data-urlencode "password=$3"
    echo "Usuario '$2' creado."
    ;;
  passwd)
    [ $# -eq 3 ] || uso
    curl -fsS -o /dev/null -X PUT "${ADMIN}/consumers/$2/basic-auth/$2" \
      --data-urlencode "username=$2" --data-urlencode "password=$3"
    echo "Contraseña de '$2' actualizada."
    ;;
  list)
    curl -fsS "${ADMIN}/consumers?size=1000" \
      | grep -o '"username":"[^"]*"' | cut -d'"' -f4
    ;;
  delete)
    [ $# -eq 2 ] || uso
    curl -fsS -o /dev/null -X DELETE "${ADMIN}/consumers/$2"
    echo "Usuario '$2' eliminado."
    ;;
  *) uso ;;
esac
