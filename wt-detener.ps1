# ============================================================================
#  wt-detener.ps1 — Lanzador universal para DETENER el entorno
# ----------------------------------------------------------------------------
#  Este archivo se copia a %USERPROFILE% para poder invocarlo desde CUALQUIER
#  terminal (PowerShell, cmd.exe, Windows Terminal, task runner...) sin
#  depender del perfil.
#
#  USO DESDE CMD.EXE:
#      powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\wt-detener.ps1"
#
#  USO DESDE POWERSHELL:
#      & "$env:USERPROFILE\wt-detener.ps1"
#
#  USO DESDE CUALQUIER TERMINAL (ruta absoluta):
#      powershell -NoProfile -ExecutionPolicy Bypass -File "C:\Users\<usuario>\wt-detener.ps1"
#
#  Es un envoltorio fino: localiza wt_detener.ps1 en el proyecto y lo ejecuta.
# ============================================================================

param(
    [switch]$Forzar,
    [switch]$SoloVer,
    [switch]$NoBorrar
)

$ErrorActionPreference = "Continue"

# ---------------------------------------------------------------------------
# Localizar wt_detener.ps1
# ---------------------------------------------------------------------------
$candidatos = @()

if ($env:WT_PROYECTO) {
    $candidatos += (Join-Path $env:WT_PROYECTO "scripts\wt_detener.ps1")
}
if ($PSScriptRoot) {
    $candidatos += (Join-Path $PSScriptRoot "scripts\wt_detener.ps1")
    $candidatos += (Join-Path $PSScriptRoot "wt_detener.ps1")
}
$candidatos += (Join-Path $env:USERPROFILE "Documents\Agentes\WorkTrack\scripts\wt_detener.ps1")

$det = $null
foreach ($c in $candidatos) {
    if ([string]::IsNullOrWhiteSpace($c)) { continue }
    if (Test-Path $c) { $det = $c; break }
}

if (-not $det) {
    Write-Host ""
    Write-Host "  [X] No se encontro wt_detener.ps1" -ForegroundColor Red
    Write-Host ""
    Write-Host "  Buscado en:" -ForegroundColor Yellow
    foreach ($c in $candidatos) { Write-Host "    $c" -ForegroundColor DarkGray }
    Write-Host ""
    Write-Host "  Define el proyecto y reintenta:" -ForegroundColor Yellow
    Write-Host '    $env:WT_PROYECTO = "C:\ruta\al\proyecto"' -ForegroundColor White
    Write-Host ""
    return
}

# ---------------------------------------------------------------------------
# Delegar
# ---------------------------------------------------------------------------
$argsDet = @()
if ($Forzar)   { $argsDet += "-Forzar" }
if ($SoloVer)  { $argsDet += "-SoloVer" }
if ($NoBorrar) { $argsDet += "-NoBorrar" }

& powershell -ExecutionPolicy Bypass -File $det @argsDet
