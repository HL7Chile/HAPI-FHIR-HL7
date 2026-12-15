# HAPI FHIR IPS – HL7 Chile

Servidor HAPI FHIR (R4) con las guías de implementación de HL7 Chile, protegido con basic auth.

```
cliente ──► nginx (puerto 80) ──► Kong (basic auth) ──► HAPI FHIR (8080) ──► Postgres
                                   │
                                   └──► Postgres de Kong (usuarios)
```

- **nginx** es el único servicio publicado hacia afuera, en el puerto `80`.
- **Kong** exige usuario y contraseña (basic auth) para todo, excepto los health checks.
- **HAPI FHIR** y **Kong** solo son accesibles dentro de la red de Docker, así que no se puede saltar la autenticación.
- La **Admin API de Kong**, que se usa para crear usuarios, solo responde en `127.0.0.1:8001`, es decir, desde el propio servidor.

| Ruta | Autenticación |
|------|---------------|
| `/actuator/_health` (se reenvía a `/actuator/health` de HAPI) | Ninguna |
| `/actuator/health`, `/actuator/health/liveness`, `/actuator/health/readiness` | Ninguna |
| Todo lo demás (`/fhir/...`, interfaz web, Swagger, etc.) | Basic auth |

## Requisitos

- Docker con soporte para **contenedores Linux** (Docker Desktop o Docker Engine con WSL2 en Windows Server) y Docker Compose v2 (`docker compose`).
- Git.
- Puerto `80` libre en el servidor. Si IIS está instalado, puede estar usándolo.
- Unos 4 GB de RAM libres para HAPI. La primera compilación de la imagen tarda varios minutos.

## Instalación (Windows Server, PowerShell)

1. Clonar el repositorio:

   ```powershell
   git clone https://github.com/HL7Chile/HAPI-FHIR-HL7.git
   cd HAPI-FHIR-HL7
   ```

   El repositorio trae un `.gitattributes` que mantiene los scripts `.sh` con finales de línea LF, porque se ejecutan dentro de contenedores Linux. No hace falta cambiar `core.autocrlf`.

2. (Opcional, recomendado) Cambiar la contraseña de la base de datos de Kong. Para eso, crea un archivo `.env` junto a `compose.yaml`:

   ```
   KONG_PG_PASSWORD=una-clave-segura
   ```

   Hazlo antes del primer arranque: la contraseña queda guardada en el volumen de Postgres de Kong.

3. Levantar todo:

   ```powershell
   docker compose up -d --build
   ```

   Al arrancar se ejecutan dos contenedores que terminan solos. Es normal verlos como `Exited (0)`:
   - `kong-migrations`: prepara la base de datos de Kong.
   - `kong-init`: crea en Kong el servicio, las rutas y los plugins (`kong/kong-init.sh`). Se puede volver a ejecutar sin problema.

   Además, queda corriendo `watchdog`, que reinicia los contenedores que se cuelguen (ver *Recuperación automática*).

4. Revisar que todo esté arriba:

   ```powershell
   docker compose ps
   docker compose logs -f repo_ips_hl7     # HAPI tarda unos minutos en cargar las guías
   ```

## Usuarios

Los usuarios se administran desde el mismo servidor donde corre Docker. Los cambios aplican al instante, sin reiniciar nada, y quedan guardados en el volumen `kong-postgres`.

### Windows (PowerShell)

```powershell
.\kong\kong-users.ps1 add <usuario> <password>      # crear
.\kong\kong-users.ps1 passwd <usuario> <password>   # cambiar contraseña
.\kong\kong-users.ps1 list                          # listar
.\kong\kong-users.ps1 delete <usuario>              # eliminar
```

Si la política de ejecución bloquea el script:

```powershell
powershell -ExecutionPolicy Bypass -File .\kong\kong-users.ps1 list
```

### Linux / macOS / Git Bash

```sh
./kong/kong-users.sh add <usuario> <password>
./kong/kong-users.sh passwd <usuario> <password>
./kong/kong-users.sh list
./kong/kong-users.sh delete <usuario>
```

Si los scripts se ejecutan desde otra máquina, apunta a la Admin API con la variable `KONG_ADMIN_URL`. Esa API no debe quedar expuesta a internet.

## Probar

En PowerShell usa `curl.exe`, no el alias `curl`.

```powershell
curl.exe -i http://localhost/actuator/_health                      # 200, sin credenciales
curl.exe -i http://localhost/fhir/metadata                         # 401
curl.exe -i -u usuario:password http://localhost/fhir/metadata     # 200
```

Desde un navegador, al abrir `http://<servidor>/` aparece la ventana de usuario y contraseña.

## Operación

| Acción | Comando |
|--------|---------|
| Ver estado | `docker compose ps` |
| Ver logs | `docker compose logs -f <servicio>` (`nginx`, `kong`, `repo_ips_hl7`, ...) |
| Reiniciar HAPI | `docker compose restart repo_ips_hl7` |
| Actualizar a una nueva versión | `git pull` y luego `docker compose up -d --build` |
| Volver a aplicar la configuración de Kong | `docker compose up kong-init` |
| Detener todo (los datos se conservan) | `docker compose down` |

> No uses `docker compose down -v`: borra los volúmenes, es decir, los datos FHIR y los usuarios de Kong.

## Recuperación automática

| Situación | Qué pasa |
|-----------|----------|
| Un contenedor se cae (error, falta de memoria, etc.) | Docker lo reinicia solo (`restart: unless-stopped`). |
| nginx o Kong quedan colgados (healthcheck "unhealthy") | El contenedor `watchdog` los reinicia. |
| HAPI queda colgado (no responde `/actuator/health`) | `watchdog` lo revisa cada 30 s y lo reinicia después de 3 fallas seguidas. No lo revisa durante los primeros 5 minutos después de arrancar, mientras carga las guías. |
| Se cae Postgres | Docker lo reinicia. Si después HAPI no se recupera solo, `watchdog` lo reinicia. |
| Se reinicia Windows Server | Los contenedores vuelven solos **si Docker arranca con Windows** (ver abajo). |

La imagen de HAPI es *distroless*: no trae `curl` ni `wget`, así que no puede tener healthcheck propio. Por eso lo revisa `watchdog` desde afuera (`watchdog/watchdog.sh`). Los tiempos se ajustan en las variables del servicio `watchdog` en `compose.yaml`. Para ver qué ha reiniciado:

```powershell
docker compose logs watchdog
```

`watchdog` usa el socket de Docker (`/var/run/docker.sock`) para poder reiniciar contenedores. Funciona igual con Docker Desktop y con Docker Engine usando contenedores Linux.

### Que Docker arranque con Windows

Este stack usa imágenes Linux, así que en Windows Server corre con Docker Desktop o con Docker Engine dentro de WSL2. Para saber cuál está instalado: si existe el servicio `com.docker.service` (`Get-Service com.docker.service`), es Docker Desktop.

**Docker Desktop**: Docker Desktop arranca solo cuando un usuario inicia sesión. Para que funcione después de un reinicio sin nadie conectado:

1. En Docker Desktop, en *Settings → General*, activar **Start Docker Desktop when you sign in to your computer**.
2. Configurar el inicio de sesión automático del usuario que usa Docker, por ejemplo con [Sysinternals Autologon](https://learn.microsoft.com/sysinternals/downloads/autologon).
3. Bloquear la pantalla después del inicio automático, por seguridad: con una tarea programada al iniciar sesión que ejecute `rundll32.exe user32.dll,LockWorkStation`.

Si no se puede habilitar el inicio de sesión automático, conviene usar Docker Engine dentro de WSL2 (abajo), que no necesita sesión iniciada.

**Docker Engine dentro de WSL2** (sin Docker Desktop): crea una tarea programada que, al iniciar el sistema, inicie Docker dentro de WSL y deje WSL abierto, porque si no WSL se apaga solo al quedar sin procesos. Por ejemplo, desde PowerShell como administrador:

```powershell
$a = New-ScheduledTaskAction -Execute "wsl.exe" -Argument "-d Ubuntu -u root -- sh -c 'service docker start; exec sleep infinity'"
$t = New-ScheduledTaskTrigger -AtStartup
Register-ScheduledTask -TaskName "Docker WSL" -Action $a -Trigger $t -User "<usuario>" -Password "<clave>" -RunLevel Highest
```

Reemplaza `Ubuntu` por el nombre de la distro (`wsl -l -v`) y usa el mismo usuario de Windows que instaló WSL.

(El servicio `docker` nativo de Windows Server, el de Mirantis o Moby, solo corre contenedores Windows, así que no sirve para este stack.)

Para comprobarlo, reinicia el servidor y, después de unos 5 minutos, ejecuta `curl.exe -i http://localhost/actuator/_health`.

## Configuración

| Archivo | Para qué |
|---------|----------|
| `compose.yaml` | Servicios, puertos y volúmenes |
| `hapi.application.yaml` | Configuración de HAPI FHIR (guías, terminología, etc.) |
| `nginx/default.conf` | Reverse proxy (tamaño máximo de request, timeouts, headers) |
| `kong/kong-init.sh` | Rutas y plugins de Kong (qué rutas son públicas) |
| `kong/kong-users.ps1`, `kong/kong-users.sh` | Administración de usuarios |
| `watchdog/watchdog.sh` | Reinicio de contenedores colgados |

Para agregar otra ruta pública, copia el bloque `hapi-health-nativo` de `kong/kong-init.sh` con otro nombre y otro path, y ejecuta `docker compose up kong-init`.

## Problemas comunes

- **El puerto 80 está ocupado**: detén IIS (`iisreset /stop`) o cambia `"80:80"` por, por ejemplo, `"8080:80"` en el servicio `nginx` de `compose.yaml`.
- **`kong-init` falla con errores raros de `sh`**: suele ser por finales de línea CRLF en `kong/kong-init.sh`. El contenedor ya los quita, pero si persiste, ejecuta `git add --renormalize .` y vuelve a hacer checkout.
- **`502 Bad Gateway`**: HAPI todavía está arrancando. Revisa `docker compose logs -f repo_ips_hl7`.
- **`kong-users.ps1` no conecta**: verifica que `kong` esté `healthy` en `docker compose ps` y que el puerto `8001` no esté bloqueado localmente.
- **Las URLs de HAPI salen con el host o el esquema equivocado**: si hay un balanceador con HTTPS delante, este debe enviar `X-Forwarded-Proto: https`. nginx y Kong lo pasan tal cual a HAPI.

## Despliegue en AWS

`buildspec.yml` sigue construyendo y publicando solo la imagen de HAPI en ECR. nginx y Kong solo están en `compose.yaml`: si se despliega en AWS, hay que agregarlos aparte.
