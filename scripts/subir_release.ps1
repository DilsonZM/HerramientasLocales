# ============================================================================
#  subir_release.ps1 — Adjunta los ZIPs de Node y MinGit a una GitHub Release
# ----------------------------------------------------------------------------
#  El codigo YA esta en el repo. Este script solo sube los binarios como
#  assets de la release, que es donde deben estar (no en el arbol de codigo).
#
#  REQUISITO: la variable de entorno GITHUB_TOKEN debe existir en ESTA sesion.
#
#      $env:GITHUB_TOKEN = "ghp_..."      # en tu terminal, nunca en el chat
#
#  Uso:
#      powershell -ExecutionPolicy Bypass -File .\subir_release.ps1
#      powershell -ExecutionPolicy Bypass -File .\subir_release.ps1 -Tag v1.0.0
#
#  El token NUNCA se imprime.
# ============================================================================

param(
    [string]$Owner  = "DilsonZM",
    [string]$Repo   = "HerramientasLocales",
    [string]$Tag    = "v1.0.0",
    [string]$Titulo = "Node v26.14.0 + MinGit 2.56.1 portable (Windows GPO)"
)

$ErrorActionPreference = "Stop"

function Say($m, $c = "Gray") { Write-Host $m -ForegroundColor $c }

# ---------------------------------------------------------------------------
# 1. Comprobar token
# ---------------------------------------------------------------------------
if (-not $env:GITHUB_TOKEN) {
    Say ""
    Say "[X] Falta la variable GITHUB_TOKEN en esta sesion." "Red"
    Say ""
    Say "    En esta misma terminal, ejecuta:" "Yellow"
    Say '      $env:GITHUB_TOKEN = "ghp_TU_TOKEN"' "White"
    Say ""
    Say "    Luego vuelve a lanzar este script." "Yellow"
    Say ""
    return
}

$headers = @{
    Authorization          = "Bearer $($env:GITHUB_TOKEN)"
    Accept                 = "application/vnd.github+json"
    "X-GitHub-Api-Version" = "2022-11-28"
    "User-Agent"           = "subir-release-ps"
}

Say ""
Say "===============================================" "Cyan"
Say " Subir binarios a GitHub Release" "Cyan"
Say "===============================================" "Cyan"
Say ("  Repo : {0}/{1}" -f $Owner, $Repo)
Say ("  Tag  : {0}" -f $Tag)
Say ""

# TLS 1.2 (el proxy corporativo lo exige)
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }

# ---------------------------------------------------------------------------
# 2. Localizar los ZIPs
# ---------------------------------------------------------------------------
$carpetas = @(
    "$env:TEMP",
    (Join-Path (Split-Path $PSScriptRoot -Parent) "vendor"),
    (Split-Path $PSScriptRoot -Parent),
    $PSScriptRoot
)

$archivos = @()
foreach ($patron in @("node-v26.14.0-win-x64.zip", "MinGit-2.56.1.2-64-bit.zip")) {
    $hallado = $null
    foreach ($c in $carpetas) {
        $p = Join-Path $c $patron
        if (Test-Path $p) { $hallado = $p; break }
    }
    if ($hallado) {
        $mb = [math]::Round((Get-Item $hallado).Length / 1MB, 2)
        Say ("  [OK] {0}  ({1} MB)" -f $patron, $mb) "Green"
        $archivos += $hallado
    } else {
        Say ("  [!!] No encontrado: {0}" -f $patron) "DarkYellow"
    }
}

if ($archivos.Count -eq 0) {
    Say ""
    Say "[X] No hay ningun ZIP que subir." "Red"
    return
}

# ---------------------------------------------------------------------------
# 3. Verificar el token y el repo
# ---------------------------------------------------------------------------
Say ""
Say "[1/5] Verificando token..."
try {
    $u = Invoke-RestMethod -Uri "https://api.github.com/user" -Headers $headers -TimeoutSec 30
    Say ("      Autenticado como: {0}" -f $u.login) "Green"
} catch {
    Say ("      [X] Token invalido o sin permisos: {0}" -f $_.Exception.Message) "Red"
    return
}

# Comprobar scope (repo es necesario para releases en repos publicos tambien)
try {
    $r = Invoke-WebRequest -Uri "https://api.github.com/repos/$Owner/$Repo" -Headers $headers -TimeoutSec 30 -UseBasicParsing
    $repoInfo = $r.Content | ConvertFrom-Json
    Say ("      Repo OK: {0} (privado={1})" -f $repoInfo.full_name, $repoInfo.private) "Green"
} catch {
    Say ("      [X] No accesible el repo: {0}" -f $_.Exception.Message) "Red"
    return
}

# ---------------------------------------------------------------------------
# 4. Crear (o reutilizar) la release
# ---------------------------------------------------------------------------
Say ""
Say "[2/5] Creando/verificando la release..."

$cuerpo = @"
## Herramientas portables para Windows con GPO restrictiva

Binarios listos para usar con los scripts de este repositorio.
Node y Git **no** se versionan en el codigo: van aqui como assets.

| Asset | Version | Uso |
|---|---|---|
| ``node-v26.14.0-win-x64.zip`` | Node.js **v26.14.0** (npm 11.21.3) | Extraer en ``%TEMP%\wt-node26\`` |
| ``MinGit-2.56.1.2-64-bit.zip`` | Git **2.56.1** | Extraer en ``%TEMP%\wt-git\`` |

### Instalacion automatica

``````powershell
cd C:\Users\<usuario>\Documents\Agentes\WorkTrack
powershell -ExecutionPolicy Bypass -File .\instalar_node_sin_admin.ps1
powershell -ExecutionPolicy Bypass -File .\configurar_node_global.ps1
``````

Los scripts detectan el ZIP en la carpeta del proyecto o en ``%TEMP%``.

Ver ``MANUAL-INSTALACION-NODE-OTRO-EQUIPO.md`` para el paso a paso completo.
"@

$release = $null
try {
    $release = Invoke-RestMethod `
        -Uri "https://api.github.com/repos/$Owner/$Repo/releases/tags/$Tag" `
        -Headers $headers -TimeoutSec 30
    Say ("      La release {0} ya existe (id={1})" -f $Tag, $release.id) "DarkYellow"
} catch {
    $payload = @{
        tag_name         = $Tag
        name             = $Titulo
        body             = $cuerpo
        draft            = $false
        prerelease       = $false
    } | ConvertTo-Json -Depth 5

    try {
        $release = Invoke-RestMethod `
            -Uri "https://api.github.com/repos/$Owner/$Repo/releases" `
            -Method Post -Headers $headers -Body $payload -ContentType "application/json" `
            -TimeoutSec 60
        Say ("      Release {0} creada (id={1})" -f $Tag, $release.id) "Green"
    } catch {
        Say ("      [X] No se pudo crear: {0}" -f $_.Exception.Message) "Red"
        return
    }
}

# ---------------------------------------------------------------------------
# 5. Subir cada asset
# ---------------------------------------------------------------------------
Say ""
Say "[3/5] Subiendo assets..."

# Assets ya existentes (para no duplicar)
$existentes = @()
try {
    $assets = Invoke-RestMethod `
        -Uri "https://api.github.com/repos/$Owner/$Repo/releases/$($release.id)/assets" `
        -Headers $headers -TimeoutSec 30
    $existentes = @($assets | ForEach-Object { $_.name })
} catch { }

foreach ($f in $archivos) {
    $nombre = Split-Path $f -Leaf
    if ($existentes -contains $nombre) {
        Say ("      [=] Ya existe: {0}" -f $nombre) "DarkYellow"
        continue
    }

    $mb = [math]::Round((Get-Item $f).Length / 1MB, 2)
    Say ("      Subiendo {0} ({1} MB)..." -f $nombre, $mb) "White"

    $uploadUrl = $release.upload_url -replace '\{.*\}', ''
    $url = "$uploadUrl?name=$([uri]::EscapeDataString($nombre))"

    try {
        $resp = Invoke-RestMethod `
            -Uri $url -Method Post -Headers $headers `
            -ContentType "application/zip" -InFile $f -TimeoutSec 900
        Say ("      [OK] {0} -> {1}" -f $resp.name, $resp.browser_download_url) "Green"
    } catch {
        Say ("      [X] Fallo al subir {0}: {1}" -f $nombre, $_.Exception.Message) "Red"
    }
}

# ---------------------------------------------------------------------------
# Resumen
# ---------------------------------------------------------------------------
Say ""
Say "[4/5] Comprobando resultado final..."
try {
    $final = Invoke-RestMethod `
        -Uri "https://api.github.com/repos/$Owner/$Repo/releases/$($release.id)/assets" `
        -Headers $headers -TimeoutSec 30
    foreach ($a in $final) {
        Say ("      {0,-35} {1,10:N0} bytes  ({2} descargas)" -f $a.name, $a.size, $a.download_count) "Green"
    }
} catch { }

Say ""
Say "===============================================" "Cyan"
Say " LISTO" "Green"
Say "===============================================" "Cyan"
Say ("  Release : https://github.com/{0}/{1}/releases/tag/{2}" -f $Owner, $Repo, $Tag) "White"
Say ("  Codigo  : https://github.com/{0}/{1}" -f $Owner, $Repo) "White"
Say ""
Say "  Recuerda: quita el token de la sesion cuando termines:" "Yellow"
Say '    Remove-Item Env:\GITHUB_TOKEN' "DarkGray"
Say ""
