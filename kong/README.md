# Kong delante de HAPI FHIR (basic auth)

Flujo: cliente → nginx (puerto `80`) → Kong (basic auth) → HAPI FHIR (`8080`, solo red interna).
Ni HAPI ni Kong se publican al host, así que no se puede saltar la autenticación.
Kong confía en los `X-Forwarded-*` que envía nginx y los pasa a HAPI, para que las URLs públicas sigan correctas.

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
- `kong`: el gateway. Proxy en `8000` (solo red interna, lo usa nginx), Admin API solo en `127.0.0.1:8001`.
- `kong-init`: crea/actualiza servicio, rutas y plugins (`kong/kong-init.sh`) y termina. Es idempotente.

La contraseña de la base de Kong se puede cambiar con la variable `KONG_PG_PASSWORD` (por ejemplo en un `.env`).

## Usuarios

Desde el host donde corre el compose. En Windows Server (PowerShell):

```powershell
.\kong\kong-users.ps1 add <usuario> <password>      # crear
.\kong\kong-users.ps1 passwd <usuario> <password>   # cambiar contraseña
.\kong\kong-users.ps1 list                          # listar
.\kong\kong-users.ps1 delete <usuario>              # eliminar
```

Si la política de ejecución bloquea el script: `powershell -ExecutionPolicy Bypass -File .\kong\kong-users.ps1 list`.

En Linux/macOS (o Git Bash):

```sh
./kong/kong-users.sh add <usuario> <password>      # crear
./kong/kong-users.sh passwd <usuario> <password>   # cambiar contraseña
./kong/kong-users.sh list                          # listar
./kong/kong-users.sh delete <usuario>              # eliminar
```

Los cambios aplican al instante, sin reiniciar nada.

## Probar

En PowerShell usar `curl.exe` (no el alias `curl`).

```sh
curl -i http://localhost/actuator/_health                    # 200 sin credenciales
curl -i http://localhost/fhir/metadata                       # 401
curl -i -u usuario:password http://localhost/fhir/metadata   # 200
```
