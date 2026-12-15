<#
Administra usuarios (consumers) de basic auth en Kong, desde Windows / PowerShell.

  .\kong\kong-users.ps1 add <usuario> <password>
  .\kong\kong-users.ps1 passwd <usuario> <password>
  .\kong\kong-users.ps1 list
  .\kong\kong-users.ps1 delete <usuario>

Habla con la Admin API publicada en http://127.0.0.1:8001 (solo accesible desde
el propio host). Cambiar con la variable de entorno KONG_ADMIN_URL.
Si la política de ejecución lo bloquea:
  powershell -ExecutionPolicy Bypass -File .\kong\kong-users.ps1 list
#>
param(
  [Parameter(Position = 0)][string]$Accion,
  [Parameter(Position = 1)][string]$Usuario,
  [Parameter(Position = 2)][string]$Password
)
$ErrorActionPreference = 'Stop'
$Admin = if ($env:KONG_ADMIN_URL) { $env:KONG_ADMIN_URL } else { 'http://127.0.0.1:8001' }

function Uso {
  Write-Host 'Uso: .\kong\kong-users.ps1 add|passwd <usuario> <password>  |  list  |  delete <usuario>'
  exit 1
}
function Url([string]$s) { [uri]::EscapeDataString($s) }

switch ($Accion) {
  'add' {
    if (-not $Usuario -or -not $Password) { Uso }
    Invoke-RestMethod -Method Put -Uri "$Admin/consumers/$(Url $Usuario)" | Out-Null
    Invoke-RestMethod -Method Post -Uri "$Admin/consumers/$(Url $Usuario)/basic-auth" `
      -ContentType 'application/x-www-form-urlencoded' -Body @{ username = $Usuario; password = $Password } | Out-Null
    Write-Host "Usuario '$Usuario' creado."
  }
  'passwd' {
    if (-not $Usuario -or -not $Password) { Uso }
    Invoke-RestMethod -Method Put -Uri "$Admin/consumers/$(Url $Usuario)/basic-auth/$(Url $Usuario)" `
      -ContentType 'application/x-www-form-urlencoded' -Body @{ username = $Usuario; password = $Password } | Out-Null
    Write-Host "Contraseña de '$Usuario' actualizada."
  }
  'list' {
    (Invoke-RestMethod -Uri "$Admin/consumers?size=1000").data | ForEach-Object { $_.username }
  }
  'delete' {
    if (-not $Usuario) { Uso }
    Invoke-RestMethod -Method Delete -Uri "$Admin/consumers/$(Url $Usuario)" | Out-Null
    Write-Host "Usuario '$Usuario' eliminado."
  }
  default { Uso }
}
