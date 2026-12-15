#!/bin/sh
# Watchdog: reinicia contenedores colgados.
#
# 1) HAPI FHIR: su imagen (distroless) no trae curl/wget, así que no puede tener
#    healthcheck propio. Este script consulta /actuator/health desde afuera y, si
#    falla HAPI_MAX_FAILS veces seguidas, reinicia el contenedor.
# 2) Cualquier contenedor con la etiqueta autoheal=true cuyo healthcheck de
#    Docker quede "unhealthy" (nginx, Kong) se reinicia.
set -u

HAPI_CONTAINER="${HAPI_CONTAINER:-IPS-HL7Chile}"
HAPI_HEALTH_URL="${HAPI_HEALTH_URL:-http://repo_ips_hl7:8080/actuator/health}"
INTERVAL="${INTERVAL:-30}"               # segundos entre revisiones
HAPI_MAX_FAILS="${HAPI_MAX_FAILS:-3}"    # fallas seguidas antes de reiniciar
HAPI_START_PERIOD="${HAPI_START_PERIOD:-300}"  # gracia tras arrancar/reiniciar HAPI

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*"; }

hapi_ok() {
  # Host explícito: Tomcat rechaza (400) el nombre "repo_ips_hl7" por el "_".
  wget -q -T 10 -O /dev/null --header "Host: localhost" "$HAPI_HEALTH_URL"
}

# Segundos desde que arrancó el contenedor de HAPI (0 si no se puede saber)
hapi_uptime() {
  started=$(docker inspect -f '{{.State.StartedAt}}' "$HAPI_CONTAINER" 2>/dev/null) || { echo 0; return; }
  s=$(TZ=UTC date -d "$(echo "$started" | cut -c1-19 | tr T ' ')" +%s 2>/dev/null) || { echo 0; return; }
  echo $(( $(date -u +%s) - s ))
}

log "Watchdog iniciado (HAPI: $HAPI_HEALTH_URL, cada ${INTERVAL}s, ${HAPI_MAX_FAILS} fallas, gracia ${HAPI_START_PERIOD}s)"
fails=0
while true; do
  # --- HAPI ---
  running=$(docker inspect -f '{{.State.Running}}' "$HAPI_CONTAINER" 2>/dev/null || echo false)
  if [ "$running" = "true" ] && [ "$(hapi_uptime)" -ge "$HAPI_START_PERIOD" ]; then
    if hapi_ok; then
      [ "$fails" -gt 0 ] && log "HAPI responde de nuevo"
      fails=0
    else
      fails=$((fails + 1))
      log "HAPI no responde ($fails/$HAPI_MAX_FAILS)"
      if [ "$fails" -ge "$HAPI_MAX_FAILS" ]; then
        log "Reiniciando $HAPI_CONTAINER"
        docker restart -t 30 "$HAPI_CONTAINER" >/dev/null && fails=0
      fi
    fi
  else
    fails=0
  fi

  # --- Contenedores con autoheal=true en estado unhealthy ---
  for c in $(docker ps -q --filter label=autoheal=true --filter health=unhealthy); do
    name=$(docker inspect -f '{{.Name}}' "$c" | sed 's|^/||')
    log "$name está unhealthy, reiniciando"
    docker restart -t 10 "$c" >/dev/null
  done

  sleep "$INTERVAL"
done
