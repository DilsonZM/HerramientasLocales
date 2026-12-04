# ============================================================================
#  wtenv.ps1 — Lanzador del entorno portable SIN depender del perfil
# ----------------------------------------------------------------------------
#  PROBLEMA QUE RESUELVE
#  ---------------------
#  `wtenv` es un alias que define el perfil de PowerShell. Si la terminal se
#  abrio ANTES de instalar el entorno, el alias no existe y PowerShell dice:
#
#      wtenv : The term 'wtenv' is not recognized...
#
#  SOLUCION: este archivo es un script real (no un alias). Se puede ejecutar
#  por ruta completa desde cualquier terminal, sin perfil y sin nada cargado.
#
#  Uso desde CUALQUIER carpeta:
#
#      powershell -ExecutionPolicy Bypass -File "C:\ruta\wtenv.ps1"
#
#  Copia recomendada en el perfil del usuario para invocarlo siempre igual:
#
#      powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\wtenv.ps1"
#
#  Este archivo NO instala nada: carga wt_env.ps1, que define
#  node / npm / npx / git / wtenv.
# ============================================================================

$ErrorActionPreference = "Continue"

# ---------------------------------------------------------------------------
# Localizar wt_env.ps1
# ---------------------------------------------------------------------------
# Orden:
#   1. $env:WT_PROYECTO\scripts\wt_env.ps1
#   2. <padre de este script>\scripts\wt_env.ps1   (si vive en la raiz)
#   3. <este script>\scripts\wt_env.ps1            (si vive en la raiz)
#   4. $env:WT_PROYECTO\wt_env.ps1                 (estructura plana antigua)
#   5. %USERPROFILE%\Documents\Agentes\WorkTrack\scripts\wt_env.ps1
$candidatos = @()

if ($env:WT_PROYECTO) {
    $candidatos += (Join-Path $env:WT_PROYECTO "scripts\wt_env.ps1")
    $candidatos += (Join-Path $env:WT_PROYECTO "wt_env.ps1")
}
if ($PSScriptRoot) {
    $padre = Split-Path -Parent $PSScriptRoot
    $candidatos += (Join-Path $PSScriptRoot "wt_env.ps1")
    $candidatos += (Join-Path $PSScriptRoot "scripts\wt_env.ps1")
    if ($padre) {
        $candidatos += (Join-Path $padre "scripts\wt_env.ps1")
        $candidatos += (Join-Path $padre "wt_env.ps1")
    }
}
$candidatos += (Join-Path $env:USERPROFILE "Documents\Agentes\WorkTrack\scripts\wt_env.ps1")
$candidatos += (Join-Path $env:USERPROFILE "Documents\Agentes\WorkTrack\wt_env.ps1")

$wtEnv = $null
foreach ($c in $candidatos) {
    if ([string]::IsNullOrWhiteSpace($c)) { continue }
    if (Test-Path $c) { $wtEnv = $c; break }
}

Write-Host ""
Write-Host "  Cargando entorno portable..." -ForegroundColor Cyan
Write-Host ""

if (-not $wtEnv) {
    Write-Host "  [X] No se encontro wt_env.ps1" -ForegroundColor Red
    Write-Host ""
    Write-Host "  Buscado en:" -ForegroundColor Yellow
    foreach ($c in $candidatos) { Write-Host "    $c" -ForegroundColor DarkGray }
    Write-Host ""
    Write-Host "  Define la carpeta del proyecto y reintenta:" -ForegroundColor Yellow
    Write-Host '      $env:WT_PROYECTO = "C:\ruta\al\proyecto"' -ForegroundColor White
    Write-Host '      & "$env:USERPROFILE\wtenv.ps1"' -ForegroundColor White
    Write-Host ""
    return
}

# Cargar el entorno (dot-source: define las funciones en el ambito global)
. $wtEnv

$proyecto = Split-Path -Parent (Split-Path -Parent $wtEnv)

Write-Host "  Entorno cargado desde: $proyecto" -ForegroundColor Green
Write-Host ""
Write-Host "  Comandos disponibles:" -ForegroundColor White
Write-Host "    node / npm / npx      -> Node.js portable" -ForegroundColor DarkGray
Write-Host "    git                   -> Git portable" -ForegroundColor DarkGray
Write-Host "    wtenv                 -> reinstalar/configurar todo" -ForegroundColor DarkGray
Write-Host "    wt-diagnostico        -> comprobar el entorno" -ForegroundColor DarkGray
Write-Host "    wt-info / wt-git-info -> estado de cada uno" -ForegroundColor DarkGray
Write-Host "    wt-doc / wt-ayuda     -> documentacion" -ForegroundColor DarkGray
Write-Host ""
