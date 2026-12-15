#!/bin/sh
# Configura Kong (servicio, rutas y plugins) vía Admin API.
# Es idempotente: usa PUT por nombre, se puede ejecutar todas las veces que se quiera.
set -eu

ADMIN="${KONG_ADMIN_URL:-http://kong:8001}"
UPSTREAM="${HAPI_UPSTREAM_URL:-http://repo_ips_hl7:8080}"

echo "Esperando Admin API de Kong en ${ADMIN}..."
until curl -fsS "${ADMIN}/status" >/dev/null 2>&1; do sleep 2; done

put() { # put <ruta> <datos...>
  path="$1"; shift
  curl -fsS -o /dev/null -X PUT "${ADMIN}${path}" "$@"
  echo "OK  PUT ${path}"
}

# Todas las rutas usan preserve_host=true: sin eso Kong manda Host: repo_ips_hl7:8080
# y Tomcat (HAPI) responde 400 porque no acepta '_' en el nombre de host.

# 1) Servicio que apunta a HAPI FHIR
put /services/hapi-fhir \
  --data "url=${UPSTREAM}" \
  --data "read_timeout=600000" \
  --data "write_timeout=600000"

# 2) Ruta protegida: todo el servidor (requiere basic auth)
put /services/hapi-fhir/routes/hapi-protegido \
  --data "paths[]=/" \
  --data "strip_path=false" \
  --data "preserve_host=true"

put /routes/hapi-protegido/plugins/00000000-0000-4000-8000-000000000001 \
  --data "name=basic-auth" \
  --data "config.hide_credentials=true" \
  --data "config.realm=HAPI-FHIR"

# 3) Ruta pública: /actuator/_health -> /actuator/health de HAPI (sin auth)
put /services/hapi-fhir/routes/hapi-health \
  --data "paths[]=~/actuator/_health$" \
  --data "strip_path=false" \
  --data "preserve_host=true"

put /routes/hapi-health/plugins/00000000-0000-4000-8000-000000000002 \
  --data "name=request-transformer" \
  --data "config.replace.uri=/actuator/health"

# 4) Ruta pública: /actuator/health (y /liveness, /readiness) tal cual (sin auth)
put /services/hapi-fhir/routes/hapi-health-nativo \
  --data "paths[]=~/actuator/health(/(liveness|readiness))?$" \
  --data "strip_path=false" \
  --data "preserve_host=true"

echo "Kong configurado."
