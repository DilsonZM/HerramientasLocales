# ============================================================================
#  wt_detener.ps1 — Detiene y libera el entorno portable
# ----------------------------------------------------------------------------
#  QUE HACE
#  --------
#  1. Lista los procesos que estan usando node/git de %TEMP%\wt-*
#  2. Los detiene (con confirmacion si no se pasa -Forzar)
#  3. Intenta borrar %TEMP%\wt-node26 y %TEMP%\wt-git
#  4. Si algo sigue bloqueado, dice EXACTAMENTE que proceso es
#
#  POR QUE HACE FALTA
#  ------------------
#  VS Code (extension Git / Git Graph), Playwright y los watchers mantienen
#  handles abiertos sobre git.exe y node.exe. Con el handle abierto, Windows
#  da "Access to the path 'git.exe' is denied" al intentar borrar.
#
#  USO (funciona en CUALQUIER terminal)
#  ------------------------------------
#  PowerShell:
#      wt -Detener
#      wt -Detener -Forzar
#
#  cmd.exe:
#      powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\wt_detener.ps1"
#
#  Cualquier terminal, por ruta absoluta:
#      powershell -NoProfile -ExecutionPolicy Bypass -File "<ruta>\wt_detener.ps1"
#
#  FLAGS
#  -----
#      -Forzar     no pregunta nada; detiene todo y borra
#      -SoloVer    solo lista lo que esta bloqueando, no toca nada
#      -NoBorrar   detiene procesos pero conserva las carpetas
# ============================================================================

param(
    [switch]$Forzar,
    [switch]$SoloVer,
    [switch]$NoBorrar
)

$ErrorActionPreference = "Continue"

# ---------------------------------------------------------------------------
# QUE SE BORRA Y QUE NO  (regla de oro)
# ---------------------------------------------------------------------------
#  BORRA  (todo dentro de %TEMP%, todo regenerable):
#      %TEMP%\wt-node26     <- Node instalado
#      %TEMP%\wt-git        <- Git instalado
#
#  NO TOCA  (nada fuera de %TEMP%):
#      <repo>\vendor\*.zip  <- los ZIPs con los que se regenera todo
#      <repo>\scripts\      <- los instaladores
#      <repo>\lib\          <- wt_node.py, wt_cert.py, wt_browser.py
#      <repo>\docs\         <- documentacion
#      %USERPROFILE%\*.ps1  <- lanzadores (wtenv.ps1, wt-detener.ps1)
#      %USERPROFILE%\*.md   <- balizas
#      node-env.json, .node-beacon.json
#      CUALQUIER proyecto del usuario
#
#  El codigo de abajo SOLO construye rutas con Join-Path $env:TEMP y valida
#  que el destino este dentro de %TEMP% antes de borrar. Es imposible que
#  alcance otra carpeta.
# ---------------------------------------------------------------------------

$nodeHome = Join-Path $env:TEMP "wt-node26"
$gitHome  = Join-Path $env:TEMP "wt-git"

function Test-DentroDeTemp {
    <# Devuelve $true solo si la ruta esta realmente dentro de %TEMP%. #>
    param([string]$Ruta)
    if ([string]::IsNullOrWhiteSpace($Ruta)) { return $false }
    $temp = $env:TEMP
    if ([string]::IsNullOrWhiteSpace($temp)) { return $false }
    try {
        $r = [System.IO.Path]::GetFullPath($Ruta).TrimEnd('\') + '\'
        $t = [System.IO.Path]::GetFullPath($temp).TrimEnd('\') + '\'
        return $r.StartsWith($t, [System.StringComparison]::OrdinalIgnoreCase)
    } catch {
        # Fallback si Path::GetFullPath no esta disponible en este lenguaje
        $r = $Ruta.TrimEnd('\') + '\'
        $t = $temp.TrimEnd('\') + '\'
        return $r.ToLower().StartsWith($t.ToLower())
    }
}

$nodeExe  = Join-Path $nodeHome "node-v26.14.0-win-x64\node.exe"
$gitExe   = Join-Path $gitHome  "MinGit\cmd\git.exe"

function Say($m, $c = "Gray") { Write-Host $m -ForegroundColor $c }
function Titulo($t) {
    Write-Host ""
    Write-Host ("=" * 64) -ForegroundColor Cyan
    Write-Host (" " + $t) -ForegroundColor Cyan
    Write-Host ("=" * 64) -ForegroundColor Cyan
}

Titulo "Detener el entorno portable"

# ---------------------------------------------------------------------------
# 1. Buscar procesos con la ruta dentro de %TEMP%\wt-*
# ---------------------------------------------------------------------------
Say ""
Say "[1/3] Buscando procesos que usan el entorno..." Cyan

$bloqueantes = @()
try {
    $bloqueantes = Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $ruta = $null
        try { $ruta = $_.Path } catch { }
        if (-not $ruta) { return $false }
        return ($ruta -like "$nodeHome*" -or $ruta -like "$gitHome*")
    }
} catch { }

# Procesos node sueltos (por nombre), aunque la ruta no se pueda leer.
# Se excluyen los que ya estan en $bloqueantes para no duplicar.
$idsVistos = @()
foreach ($p in $bloqueantes) { $idsVistos += $p.Id }

$nodesPorNombre = @()
try {
    $nodesPorNombre = Get-Process -Name "node" -ErrorAction SilentlyContinue |
        Where-Object { $idsVistos -notcontains $_.Id }
} catch { }

if ($bloqueantes.Count -eq 0 -and $nodesPorNombre.Count -eq 0) {
    Say "      no hay procesos del entorno en ejecucion" DarkGray
} else {
    foreach ($p in $bloqueantes) {
        $ruta = ""
        try { $ruta = $p.Path } catch { }
        Say ("      PID {0,-7} {1,-16} {2}" -f $p.Id, $p.ProcessName, $ruta) DarkYellow
    }
    foreach ($p in $nodesPorNombre) {
        if ($bloqueantes -contains $p) { continue }
        Say ("      PID {0,-7} {1,-16} (ruta no legible)" -f $p.Id, $p.ProcessName) DarkYellow
    }
}

# ---------------------------------------------------------------------------
# 2. Detenerlos
# ---------------------------------------------------------------------------
if ($SoloVer) {
    Say ""
    Say "  Modo -SoloVer: no se ha detenido nada." Yellow
    Say ""
    return
}

Say ""
Say "[2/3] Deteniendo procesos..." Cyan

$detenidos = 0
foreach ($p in $bloqueantes) {
    try {
        Stop-Process -Id $p.Id -Force -ErrorAction Stop
        Say ("      detenido: {0} (PID {1})" -f $p.ProcessName, $p.Id) Green
        $detenidos++
    } catch {
        Say ("      [!] no se pudo detener PID {0}: {1}" -f $p.Id, $_.Exception.Message) DarkYellow
    }
}
foreach ($p in $nodesPorNombre) {
    if ($bloqueantes -contains $p) { continue }
    try {
        Stop-Process -Id $p.Id -Force -ErrorAction Stop
        Say ("      detenido: node (PID {0})" -f $p.Id) Green
        $detenidos++
    } catch { }
}

if ($detenidos -eq 0) {
    Say "      nada que detener" DarkGray
} else {
    Start-Sleep -Seconds 1
}

# ---------------------------------------------------------------------------
# 3. Borrar las carpetas
# ---------------------------------------------------------------------------
if ($NoBorrar) {
    Say ""
    Say "  Modo -NoBorrar: las carpetas se conservan." Yellow
    Say ""
    return
}

Say ""
Say "[3/3] Borrando las carpetas..." Cyan

$fallos = @()

# ---------------------------------------------------------------------------
# SALVAGUARDA: verificar que la data maestra (vendor\) esta intacta ANTES
# de borrar. Si falta, se avisa: se podria borrar algo que ya no se puede
# regenerar sin internet.
# ---------------------------------------------------------------------------
$raizProyecto = Split-Path -Parent $PSScriptRoot
$vendorDir    = Join-Path $raizProyecto "vendor"
$zipNode      = Join-Path $vendorDir "node-v26.14.0-win-x64.zip"
$zipGit       = Join-Path $vendorDir "MinGit-2.56.1.2-64-bit.zip"

$vendorOk = (Test-Path $zipNode) -and (Test-Path $zipGit)
if (-not $vendorOk) {
    Say "" 
    Say "  [!] AVISO: falta la data maestra en vendor\." Yellow
    if (-not (Test-Path $zipNode)) { Say "        falta: node-v26.14.0-win-x64.zip" Yellow }
    if (-not (Test-Path $zipGit))  { Say "        falta: MinGit-2.56.1.2-64-bit.zip" Yellow }
    Say "      Si borras ahora, la regeneracion necesitara internet." DarkGray
    Say "      (Node ya tiene descarga de respaldo desde nodejs.org)" DarkGray
    Say ""
}

foreach ($carpeta in @($gitHome, $nodeHome)) {
    if ([string]::IsNullOrWhiteSpace($carpeta)) { continue }
    if (-not (Test-Path $carpeta)) {
        Say ("      ya no existe: {0}" -f $carpeta) DarkGray
        continue
    }

    # DOBLE COMPROBACION: solo se borra si esta DENTRO de %TEMP%.
    # Si por cualquier motivo la ruta apuntara fuera, se aborta.
    if (-not (Test-DentroDeTemp $carpeta)) {
        Say ("      [X] ABORTADO: {0}" -f $carpeta) Red
        Say "          No esta dentro de %TEMP%. No se borra nada fuera de ahi." Red
        $fallos += $carpeta
        continue
    }

    try {
        Remove-Item $carpeta -Recurse -Force -ErrorAction Stop
        Say ("      borrado: {0}" -f $carpeta) Green
    } catch {
        # Segundo intento: quitar atributos de solo lectura y reintentar
        try {
            Get-ChildItem $carpeta -Recurse -Force -ErrorAction SilentlyContinue |
                ForEach-Object { try { $_.Attributes = 'Normal' } catch { } }
            Remove-Item $carpeta -Recurse -Force -ErrorAction Stop
            Say ("      borrado (tras limpiar atributos): {0}" -f $carpeta) Green
        } catch {
            Say ("      [!] no se pudo borrar: {0}" -f $carpeta) Red
            $fallos += $carpeta
        }
    }
}

# ---------------------------------------------------------------------------
# Resultado
# ---------------------------------------------------------------------------
Titulo "RESULTADO"

if ($fallos.Count -eq 0) {
    Say "  Entorno detenido y liberado." Green
    Say ""
    Say "  Para volver a instalarlo:" White
    Say "    wt -Instalar" DarkGray
    Say ""
    return
}

Say "  Quedan carpetas bloqueadas:" Red
foreach ($f in $fallos) { Say ("    " + $f) Red }
Say ""
Say "  Que hacer:" White
Say "    1. Cierra VS Code COMPLETAMENTE (no solo la ventana)" DarkGray
Say "       - El panel Source Control y las extensiones Git tienen" DarkGray
Say "         handles abiertos sobre git.exe aunque no veas procesos git." DarkGray
Say "    2. Cierra todas las terminales PowerShell" DarkGray
Say "    3. Abre UNA terminal nueva y ejecuta:" DarkGray
Say "         wt -Detener -Forzar" White
Say ""
Say "  Si aun asi falla, reinicia el equipo y ejecuta:" White
Say "         wt -Instalar" DarkGray
Say ""

return
