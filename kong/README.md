# Kong delante de HAPI FHIR (basic auth)

Todo el tráfico a HAPI FHIR entra por Kong en el puerto `8080` del host.
HAPI ya no se publica directo, así que no se puede saltar la autenticación.

| Ruta | Autenticación |
|------|---------------|
| `/actuator/_health` (se reenvía a `/actuator/health` de HAPI) | Ninguna |
| `/actuator/health`, `/actuator/health/liveness`, `/actuator/health/readiness` | Ninguna |
| Todo lo demás (`/fhir/...`, UI, etc.) | Basic auth |

## Levantar

```sh
docker compose up -d --build
```

Servicios nuevos:

- `kong-db`: Postgres propio de Kong (los usuarios quedan persistidos en el volumen `kong-postgres`).
- `kong-migrations`: prepara la base de Kong y termina.
- `kong`: el gateway. Proxy en `8080`, Admin API solo en `127.0.0.1:8001`.
- `kong-init`: crea/actualiza servicio, rutas y plugins (`kong/kong-init.sh`) y termina. Es idempotente.

La contraseña de la base de Kong se puede cambiar con la variable `KONG_PG_PASSWORD` (por ejemplo en un `.env`).

## Usuarios

Desde el host donde corre el compose:

```sh
./kong/kong-users.sh add <usuario> <password>      # crear
./kong/kong-users.sh passwd <usuario> <password>   # cambiar contraseña
./kong/kong-users.sh list                          # listar
./kong/kong-users.sh delete <usuario>              # eliminar
```

Los cambios aplican al instante, sin reiniciar nada.

## Probar

```sh
curl -i http://localhost:8080/actuator/_health                    # 200 sin credenciales
curl -i http://localhost:8080/fhir/metadata                       # 401
curl -i -u usuario:password http://localhost:8080/fhir/metadata   # 200
```
