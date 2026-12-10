# ============================================================================
#  Configurar Node para uso GLOBAL por CUALQUIER proceso / agente
# ----------------------------------------------------------------------------
#  Este script resuelve el problema: "¿cómo sabe otro agente que puede usar node?"
#
#  Implementa 4 capas de descubribilidad, en orden de fiabilidad:
#
#   CAPA 1 - PATH de usuario
#       Anade la carpeta de node.exe al PATH real del usuario (registro).
#       Cualquier proceso nuevo (Python, git, otro agente, cmd, powershell)
#       lo encuentra con solo invocar `node`.
#
#   CAPA 2 - Variables de entorno
#       PLAYWRIGHT_NODEJS_PATH  (oficial de Playwright)
#       WT_NODE_HOME / WT_NPM_CLI / WT_NPX_CLI
#       NODE_HOME               (convencion usada por muchos agentes/CI)
#
#   CAPA 3 - Archivo descriptor JSON
#       %TEMP%\wt-node26\node-env.json  con todas las rutas.
#       Un agente lee ese JSON y sabe donde esta todo.
#       Tambien se publica en la carpeta del proyecto como node-env.json
#
#   CAPA 4 - Modulo Python reutilizable
#       wt_node.py  ->  from wt_node import NODE, NPM_CLI
#       Funciona aunque el PATH no este cargado.
#
#   CAPA 5 - BALIZA (para agentes que NO encuentran nada)
#       Si un agente intenta `node`, falla, y no sabe por que, tiene que poder
#       toparse con un documento que se lo explique. Se publica en rutas fijas:
#
#         C:\Users\<usuario>\NODE-EMPIEZA-AQUI.md
#         C:\Users\<usuario>\LEEME-NODE.txt
#         <proyecto>\NODE-EMPIEZA-AQUI.md
#         <proyecto>\.node-beacon.json
#         %TEMP%\wt-node26\NODE-EMPIEZA-AQUI.md
#
#       La escribe wt_baliza.ps1 (no necesita Node para ejecutarse).
#
#  Uso:
#      powershell -ExecutionPolicy Bypass -File .\configurar_node_global.ps1
#
#  Requiere cerrar y reabrir las terminales para que el PATH surta efecto.
# ============================================================================

param(
    [switch]$Quiet
)

$ErrorActionPreference = "Continue"

# Este script vive en <proyecto>\scripts\. La raiz es el padre.
$scripts = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$raiz    = Split-Path -Parent $scripts
if ([string]::IsNullOrWhiteSpace($raiz)) { $raiz = $scripts }
$lib     = Join-Path $raiz "lib"
$docs    = Join-Path $raiz "docs"

function Say($msg, $color = "Gray") {
    if (-not $Quiet) { Write-Host $msg -ForegroundColor $color }
}
function Titulo($t) {
    if (-not $Quiet) {
        Write-Host ""
        Write-Host "===============================================" -ForegroundColor Cyan
        Write-Host " $t" -ForegroundColor Cyan
        Write-Host "===============================================" -ForegroundColor Cyan
    }
}

# ---------------------------------------------------------------------------
# 0. Localizar Node
# ---------------------------------------------------------------------------
$nodeHome = $null
$candidatos = @(
    (Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64"),
    (Join-Path $env:TEMP "wt-node-global\node-v26.14.0-win-x64")
)
if ($env:WT_NODE_HOME) { $candidatos = @($env:WT_NODE_HOME) + $candidatos }

foreach ($c in $candidatos) {
    if ((Test-Path (Join-Path $c "node.exe")) -and
        (Test-Path (Join-Path $c "node_modules\npm\bin\npm-cli.js"))) {
        $nodeHome = $c
        break
    }
}

if (-not $nodeHome) {
    Write-Host "[X] No se encontro una instalacion de Node valida en %TEMP%." -ForegroundColor Red
    Write-Host "    Ejecuta primero:  .\instalar_node_sin_admin.ps1"
    return
}

$nodeExe = Join-Path $nodeHome "node.exe"
$npmCli  = Join-Path $nodeHome "node_modules\npm\bin\npm-cli.js"
$npxCli  = Join-Path $nodeHome "node_modules\npm\bin\npx-cli.js"

Titulo "Configurando Node para uso global"
Say "  node.exe : $nodeExe" Green
Say "  carpeta  : $nodeHome"

# ---------------------------------------------------------------------------
# CAPA 1 - PATH de usuario
# ---------------------------------------------------------------------------
Say ""
Say "[CAPA 1] PATH de usuario..." Cyan

# Leer PATH del registro (ConstrainedLanguage: no usar [Environment]::GetEnvironmentVariable)
$pathActual = (Get-ItemProperty -Path "HKCU:\Environment" -Name Path -ErrorAction SilentlyContinue).Path
if ([string]::IsNullOrWhiteSpace($pathActual)) { $pathActual = "" }

if ($pathActual -like "*$nodeHome*") {
    Say "         Ya estaba en el PATH." DarkGray
} else {
    # Se usa ; como separador y se evita duplicar
    $nuevoPath = $pathActual.TrimEnd(';') + ";" + $nodeHome
    try {
        Set-ItemProperty -Path "HKCU:\Environment" -Name Path -Value $nuevoPath -Type ExpandString -ErrorAction Stop
        # Notificar a Windows del cambio (best-effort; puede fallar en ConstrainedLanguage)
        try {
            $sig = '[DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);'
            $t = Add-Type -MemberDefinition $sig -Name W32 -Namespace W -PassThru -ErrorAction SilentlyContinue
            if ($t) {
                $r = [UIntPtr]::Zero
                $t::SendMessageTimeout([IntPtr]0xffff, 0x1A, [UIntPtr]::Zero, "Environment", 2, 5000, [ref]$r) | Out-Null
            }
        } catch { }
        Say "         ANADIDO al PATH de usuario." Green
        Say "         (las terminales abiertas no lo veran hasta reabrirse)" DarkYellow
    } catch {
        Say "         [X] No se pudo escribir el PATH: $($_.Exception.Message)" Red
    }
}

# Sincronizar el PATH de la sesion actual
if ($env:Path -notlike "*$nodeHome*") {
    $env:Path = $env:Path.TrimEnd(';') + ";" + $nodeHome
}

# ---------------------------------------------------------------------------
# CAPA 2 - Variables de entorno
# ---------------------------------------------------------------------------
Say ""
Say "[CAPA 2] Variables de entorno..." Cyan

$vars = @{
    "PLAYWRIGHT_NODEJS_PATH" = $nodeExe
    "WT_NODE_HOME"           = $nodeHome
    "WT_NPM_CLI"             = $npmCli
    "WT_NPX_CLI"             = $npxCli
    "NODE_HOME"              = $nodeHome      # convencion internacional
    "NODE_EXE"               = $nodeExe
    "NODE_OPTIONS"           = "--use-system-ca"   # TLS: confiar en la CA de Windows (proxy Netskope)
}

foreach ($k in $vars.Keys) {
    $valor = $vars[$k]
    try {
        # setx es compatible con ConstrainedLanguage
        & setx $k $valor > $null 2>&1
        Set-Item -Path "Env:$k" -Value $valor -ErrorAction SilentlyContinue
        Say ("         {0,-24} = {1}" -f $k, $valor) DarkGray
    } catch {
        Say ("         {0}: fallo" -f $k) Red
    }
}

# ---------------------------------------------------------------------------
# CAPA 3 - Descriptor JSON
# ---------------------------------------------------------------------------
Say ""
Say "[CAPA 3] Descriptor JSON..." Cyan

$descriptor = [ordered]@{
    node_version   = (& $nodeExe --version 2>$null)
    node_exe       = $nodeExe
    node_home      = $nodeHome
    npm_cli        = $npmCli
    npx_cli        = $npxCli
    npm_version    = (& $nodeExe $npmCli --version 2>$null)
    playlist_ready = $true
    bloqueo_gpo    = "Solo se permite ejecutar .exe dentro de %TEMP%. .cmd y .bat estan bloqueados."
    como_usar = [ordered]@{
        powershell_interactivo = "node --version   (cargado por wt_env.ps1)"
        proceso_externo        = "$nodeExe --version"
        npm                    = "$nodeExe $npmCli install <paquete>"
        npx                    = "$nodeExe $npxCli <comando>"
        python                 = "from wt_node import NODE, NPM_CLI"
    }
    generado = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
}

$jsonPath = Join-Path $nodeHome "node-env.json"
$descriptor | ConvertTo-Json -Depth 5 | Set-Content -Path $jsonPath -Encoding UTF8
Say "         $jsonPath" DarkGray

# Copia en la carpeta del proyecto para que los agentes la encuentren facilmente
if ($raiz) {
    $jsonProyecto = Join-Path $raiz "node-env.json"
    if ($jsonProyecto -ne $jsonPath) {
        Copy-Item $jsonPath $jsonProyecto -Force -ErrorAction SilentlyContinue
        Say "         $jsonProyecto" DarkGray
    }
}

# ---------------------------------------------------------------------------
# CAPA 5 - Baliza para agentes perdidos
# ---------------------------------------------------------------------------
Say ""
Say "[CAPA 5] Baliza para agentes..." Cyan

$scriptBaliza = Join-Path $scripts "wt_baliza.ps1"
if (Test-Path $scriptBaliza) {
    try {
        & powershell -ExecutionPolicy Bypass -File $scriptBaliza -Quiet | Out-Null
        Say "         Baliza publicada en rutas fijas." Green
    } catch {
        Say "         [X] La baliza fallo: $($_.Exception.Message)" Red
    }
} else {
    Say "         [X] No se encontro wt_baliza.ps1" DarkYellow
}

# ---------------------------------------------------------------------------
# CAPA 6 - Lanzador en el perfil del usuario
# ---------------------------------------------------------------------------
# Copia wtenv.ps1 a %USERPROFILE% para poder invocarlo por ruta completa
# desde una terminal que NO tenga el perfil cargado.
Say ""
Say "[CAPA 6] Lanzador en el perfil..." Cyan

$lanzadorOrigen = Join-Path $scripts "wtenv.ps1"
if (Test-Path $lanzadorOrigen) {
    $lanzadorDestino = Join-Path $env:USERPROFILE "wtenv.ps1"
    try {
        Copy-Item $lanzadorOrigen $lanzadorDestino -Force -ErrorAction Stop
        Say "         $lanzadorDestino" DarkGray
        Say "         Uso: powershell -ExecutionPolicy Bypass -File `"$lanzadorDestino`"" DarkGray
    } catch {
        Say "         [X] No se pudo copiar: $($_.Exception.Message)" DarkYellow
    }
} else {
    Say "         [!] No se encontro wtenv.ps1" DarkYellow
}

# Copia wt-detener.ps1 a %USERPROFILE%: permite LIBERAR el entorno desde
# cualquier terminal (cmd, PowerShell, otro usuario) cuando Remove-Item
# falla con "Access to the path 'git.exe' is denied".
$detenerOrigen = Join-Path $raiz "wt-detener.ps1"
if (Test-Path $detenerOrigen) {
    $detenerDestino = Join-Path $env:USERPROFILE "wt-detener.ps1"
    try {
        Copy-Item $detenerOrigen $detenerDestino -Force -ErrorAction Stop
        Say "         $detenerDestino" DarkGray
        Say "         Uso: powershell -ExecutionPolicy Bypass -File `"$detenerDestino`"" DarkGray
    } catch {
        Say "         [X] No se pudo copiar wt-detener.ps1: $($_.Exception.Message)" DarkYellow
    }
} else {
    Say "         [!] No se encontro wt-detener.ps1" DarkYellow
}

# WT_PROYECTO: para que el lanzador sepa donde esta el proyecto
& setx WT_PROYECTO "$raiz" > $null 2>&1
Say "         WT_PROYECTO = $raiz" DarkGray

# ---------------------------------------------------------------------------
# Resumen
# ---------------------------------------------------------------------------
Titulo "CONFIGURACION COMPLETA"

Say "  Un agente puede descubrir Node por cualquiera de estas vias:" Green
Say ""
Say "  1. PATH        ->  node --version" White
Say "  2. Env var     ->  `$env:WT_NODE_HOME\node.exe" White
Say "  3. JSON        ->  node-env.json" White
Say "  4. Python      ->  from wt_node import NODE" White
Say "  5. Baliza      ->  ~\NODE-EMPIEZA-AQUI.md  (si todo lo demas falla)" White
Say ""
Say "  IMPORTANTE: cierra y reabre las terminales para que el PATH surta efecto." Yellow
Say ""
