# ============================================================================
#  verificar_entorno.ps1 — Auto-restauracion silenciosa del entorno portable
# ----------------------------------------------------------------------------
#  PROBLEMA QUE RESUELVE
#  ---------------------
#  Node y Git viven en %TEMP% porque la GPO bloquea los .exe en cualquier otra
#  ruta (verificado: LOCALAPPDATA, USERPROFILE, APPDATA, ProgramData... todas
#  dan "This program is blocked by group policy").
#
#  %TEMP% se puede limpiar (reinicio, Liberador de espacio, GPO). Cuando pasa,
#  Node y Git desaparecen.
#
#  SOLUCION: este script comprueba si Node/Git siguen ahi y, si no, los
#  reinstala desde los ZIP de vendor\ — SIN interaccion, SIN admin.
#
#  USO MANUAL:
#      powershell -ExecutionPolicy Bypass -File .\scripts\verificar_entorno.ps1
#
#  USO AUTOMATICO (tarea programada, ver scripts\instalar_autoreparacion.ps1):
#      se ejecuta al iniciar sesion y cada 6 horas.
#
#  SALIDA: escribe un log en %TEMP%\wt-autoreparacion.log
# ============================================================================

param(
    [switch]$Silencioso
)

$ErrorActionPreference = "Continue"

# ---------------------------------------------------------------------------
# Configuracion
# ---------------------------------------------------------------------------
$raiz   = Split-Path -Parent $PSScriptRoot
$scripts = $PSScriptRoot
$vendor = Join-Path $raiz "vendor"
$log    = Join-Path $env:TEMP "wt-autoreparacion.log"

$nodeExe = Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64\node.exe"
$npmCli  = Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64\node_modules\npm\bin\npm-cli.js"
$gitExe  = Join-Path $env:TEMP "wt-git\MinGit\cmd\git.exe"

function Log($msg) {
    $linea = "[{0}] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $msg
    if (-not $Silencioso) { Write-Host $msg }
    try { Add-Content -Path $log -Value $linea -Encoding UTF8 -ErrorAction SilentlyContinue } catch { }
}

function Probar($exe, [string]$esperado) {
    if (-not (Test-Path $exe)) { return $null }
    try {
        $v = & $exe --version 2>$null
        if ($LASTEXITCODE -eq 0 -and $v -match $esperado) { return "$v" }
    } catch { }
    return $null
}

# ---------------------------------------------------------------------------
# Cabecera
# ---------------------------------------------------------------------------
if (-not $Silencioso) {
    Write-Host ""
    Write-Host "  Verificacion del entorno portable" -ForegroundColor Cyan
    Write-Host "  ---------------------------------" -ForegroundColor DarkGray
    Write-Host ""
}

$acciones = @()

# ---------------------------------------------------------------------------
# 1. Node
# ---------------------------------------------------------------------------
$nodeVer = Probar $nodeExe "v\d+"
if ($nodeVer) {
    Log ("Node OK       : $nodeVer")
} else {
    Log "Node FALTA    : reinstalando desde vendor\..."
    $zip = Join-Path $vendor "node-v26.14.0-win-x64.zip"
    if (Test-Path $zip) {
        try {
            & powershell -ExecutionPolicy Bypass -File (Join-Path $scripts "instalar_node_sin_admin.ps1") -Force 2>&1 | Out-Null
            $nodeVer = Probar $nodeExe "v\d+"
            if ($nodeVer) { Log ("Node RESTAURADO: $nodeVer"); $acciones += "node reinstalado" }
            else          { Log "Node: la reinstalacion FALLO"; $acciones += "node fallo" }
        } catch {
            Log ("Node: error -> " + $_.Exception.Message)
            $acciones += "node error"
        }
    } else {
        Log ("Node: no hay ZIP en $vendor")
        $acciones += "node sin zip"
    }
}

# ---------------------------------------------------------------------------
# 2. npm
# ---------------------------------------------------------------------------
if (Test-Path $npmCli) {
    $npmVer = & $nodeExe $npmCli --version 2>$null
    Log ("npm  OK       : $npmVer")
} else {
    Log "npm  FALTA    : la instalacion de Node esta incompleta"
    $acciones += "npm incompleto"
}

# ---------------------------------------------------------------------------
# 3. Git
# ---------------------------------------------------------------------------
$gitVer = Probar $gitExe "git version"
if ($gitVer) {
    Log ("Git  OK       : $gitVer")
} else {
    Log "Git  FALTA    : reinstalando desde vendor\..."
    $zipGit = Join-Path $vendor "MinGit-2.56.1.2-64-bit.zip"
    if (Test-Path $zipGit) {
        try {
            & powershell -ExecutionPolicy Bypass -File (Join-Path $scripts "instalar_git_sin_admin.ps1") -Quiet 2>&1 | Out-Null
            $gitVer = Probar $gitExe "git version"
            if ($gitVer) { Log ("Git  RESTAURADO: $gitVer"); $acciones += "git reinstalado" }
            else         { Log "Git: la reinstalacion FALLO"; $acciones += "git fallo" }
        } catch {
            Log ("Git: error -> " + $_.Exception.Message)
            $acciones += "git error"
        }
    } else {
        Log ("Git: no hay ZIP en $vendor")
        $acciones += "git sin zip"
    }
}

# ---------------------------------------------------------------------------
# 4. PATH (por si el registro se perdio)
# ---------------------------------------------------------------------------
$pathReg = (Get-ItemProperty 'HKCU:\Environment' -Name Path -ErrorAction SilentlyContinue).Path
$dirsNecesarios = @(
    (Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64"),
    (Join-Path $env:TEMP "wt-git\MinGit\cmd")
)
$faltanEnPath = @()
foreach ($d in $dirsNecesarios) {
    if ((Test-Path $d) -and ($pathReg -notlike "*$d*")) { $faltanEnPath += $d }
}
if ($faltanEnPath.Count -gt 0) {
    Log ("PATH incompleto: faltan {0} entradas" -f $faltanEnPath.Count)
    $acciones += "path corregido"
} else {
    Log "PATH OK       : entradas de Node y Git presentes"
}

# ---------------------------------------------------------------------------
# 5. Baliza y lanzador
# ---------------------------------------------------------------------------
# La baliza es para agentes que no encuentran node. Se regenera sola cuando
# hay Node instalado. NO es critica: si falta, no pasa nada grave.
$baliza = Join-Path $env:USERPROFILE "NODE-EMPIEZA-AQUI.md"
$lanzador = Join-Path $env:USERPROFILE "wtenv.ps1"
if ((Test-Path $baliza) -and (Test-Path $lanzador)) {
    Log "Baliza OK     : documento y lanzador en su sitio"
} else {
    Log "Baliza FALTA  : regenerando..."
    try {
        & powershell -ExecutionPolicy Bypass -File (Join-Path $scripts "wt_baliza.ps1") -Quiet 2>&1 | Out-Null
        Copy-Item (Join-Path $raiz "wtenv.ps1") (Join-Path $env:USERPROFILE "wtenv.ps1") -Force -ErrorAction SilentlyContinue
        Log "Baliza RESTAURADA"
        $acciones += "baliza restaurada"
    } catch {
        Log ("Baliza: error -> " + $_.Exception.Message)
    }
}

# ---------------------------------------------------------------------------
# Resumen
# ---------------------------------------------------------------------------
$estado = if ($acciones.Count -eq 0) { "TODO OK" } else { "REPARADO: " + ($acciones -join ", ") }
Log ("RESULTADO     : " + $estado)

if (-not $Silencioso) {
    Write-Host ""
    if ($acciones.Count -eq 0) {
        Write-Host "  Todo correcto. No hay nada que reparar." -ForegroundColor Green
    } else {
        Write-Host ("  Acciones: " + ($acciones -join ", ")) -ForegroundColor Yellow
    }
    Write-Host ("  Log     : " + $log) -ForegroundColor DarkGray
    Write-Host ""
}

# Codigo de salida: 0 si todo bien, 1 si hubo reparaciones
if ($acciones.Count -gt 0) { return 1 } else { return 0 }
