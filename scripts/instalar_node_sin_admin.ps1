# ============================================================================
#  Instalador de Node.js portable (SIN administrador ni UAC)
# ----------------------------------------------------------------------------
#  La politica de grupo (GPO) del equipo bloquea node.exe, .cmd y .bat fuera
#  de %TEMP%. Solo se permite ejecutar .exe / .ps1 DENTRO de %TEMP%.
#
#  Uso (forma RECOMENDADA):
#      powershell -ExecutionPolicy Bypass -File .\instalar_node_sin_admin.ps1
#
#  Reinstalar aunque ya exista:
#      powershell -ExecutionPolicy Bypass -File .\instalar_node_sin_admin.ps1 -Force
#
#  Con otro ZIP:
#      powershell -ExecutionPolicy Bypass -File .\instalar_node_sin_admin.ps1 -ZipRuta "C:\ruta\node.zip"
#
#  IMPORTANTE:
#   - Usa `return`, NO `exit`, para que pueda ejecutarse con `. .\script.ps1`
#     sin cerrar la consola del usuario.
#   - Si node.exe esta en uso (otra terminal lo tiene abierto) NO falla:
#     instala en una carpeta nueva y actualiza las variables.
# ============================================================================

param(
    [string]$ZipRuta = "",
    [string]$DestinoBase = "",
    [switch]$Force
)

$ErrorActionPreference = "Continue"

# ---------------------------------------------------------------------------
# Rutas
# ---------------------------------------------------------------------------
if ([string]::IsNullOrWhiteSpace($ZipRuta)) {
    # El ZIP puede estar en vendor\ (estructura nueva) o junto al script
    $raiz = Split-Path -Parent $PSScriptRoot
    $candidatosZip = @()
    if ($raiz)          { $candidatosZip += (Join-Path $raiz "vendor\node-v26.14.0-win-x64.zip") }
    if ($raiz)          { $candidatosZip += (Join-Path $raiz "node-v26.14.0-win-x64.zip") }
    if ($PSScriptRoot)  { $candidatosZip += (Join-Path $PSScriptRoot "node-v26.14.0-win-x64.zip") }

    foreach ($c in $candidatosZip) {
        if (Test-Path $c) { $ZipRuta = $c; break }
    }
    if ([string]::IsNullOrWhiteSpace($ZipRuta)) { $ZipRuta = $candidatosZip[0] }
}
if ([string]::IsNullOrWhiteSpace($DestinoBase)) {
    $DestinoBase = Join-Path $env:TEMP "wt-node26"
}
$Marcador = Join-Path $DestinoBase "ACTIVE_NODE.txt"

# ---------------------------------------------------------------------------
# Descarga de respaldo (si falta el ZIP en vendor\)
# ---------------------------------------------------------------------------
# Igual que en instalar_git_sin_admin.ps1: si el ZIP offline no esta, se
# descarga el oficial de nodejs.org. Asi 'wt -Instalar' funciona aunque
# alguien borre vendor\ (o si se clona el repo sin los binarios).
$nodeVersion    = "v26.14.0"
$zipNombreNode  = "node-v26.14.0-win-x64.zip"
$urlRemotaNode  = "https://nodejs.org/dist/$nodeVersion/$zipNombreNode"
$zipTempNode    = Join-Path $env:TEMP $zipNombreNode

function Descargar-NodeZip {
    <# Intenta bajar el ZIP oficial. Devuelve la ruta o $null. #>
    param([string]$Url, [string]$Destino)

    try {
        try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }
        Write-Host "      Descargando $Url"
        Invoke-WebRequest -Uri $Url -OutFile $Destino -UseBasicParsing -TimeoutSec 300 -ErrorAction Stop
        if ((Test-Path $Destino) -and ((Get-Item $Destino).Length -gt 10MB)) {
            return $Destino
        }
        return $null
    } catch {
        Write-Host ("      [X] Fallo la descarga: " + $_.Exception.Message) -ForegroundColor Red
        return $null
    }
}

function Titulo($t) {
    Write-Host ""
    Write-Host "===============================================" -ForegroundColor Cyan
    Write-Host " $t" -ForegroundColor Cyan
    Write-Host "===============================================" -ForegroundColor Cyan
}

function Probar-Node($exe) {
    # Devuelve la version si el ejecutable corre; $null si esta bloqueado.
    if (-not (Test-Path $exe)) { return $null }
    try {
        $v = & $exe --version 2>$null
        if ($LASTEXITCODE -eq 0 -and $v) { return "$v" }
    } catch { }
    return $null
}

function Buscar-NodeFuncional {
    if (Test-Path $Marcador) {
        $guardado = (Get-Content $Marcador -Raw -ErrorAction SilentlyContinue)
        if ($guardado) {
            $guardado = $guardado.Trim()
            $v = Probar-Node $guardado
            if ($v) { return @{ Exe = $guardado; Version = $v } }
        }
    }
    if (Test-Path $DestinoBase) {
        $candidatos = Get-ChildItem -Path $DestinoBase -Recurse -Filter "node.exe" -ErrorAction SilentlyContinue |
                      Sort-Object LastWriteTime -Descending
        foreach ($c in $candidatos) {
            $v = Probar-Node $c.FullName
            if ($v) { return @{ Exe = $c.FullName; Version = $v } }
        }
    }
    return $null
}

function Liberar-Node($exe) {
    Write-Host "      Buscando procesos que bloquean node.exe..."
    $detenidos = 0
    try {
        Get-Process -ErrorAction SilentlyContinue | ForEach-Object {
            $rutaProceso = $null
            try { $rutaProceso = $_.Path } catch { }
            if ($rutaProceso -eq $exe) {
                try {
                    Write-Host ("      deteniendo PID {0} ({1})" -f $_.Id, $_.ProcessName) -ForegroundColor DarkYellow
                    Stop-Process -Id $_.Id -Force -ErrorAction Stop
                    $detenidos++
                } catch { }
            }
        }
    } catch { }

    if ($detenidos -eq 0) {
        try {
            Get-Process -Name "node" -ErrorAction SilentlyContinue | ForEach-Object {
                Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
                $detenidos++
            }
        } catch { }
    }

    if ($detenidos -gt 0) {
        Write-Host ("      {0} proceso(s) detenido(s). Esperando 2 s..." -f $detenidos) -ForegroundColor Green
        Start-Sleep -Seconds 2
    }
    return $detenidos
}

function Registrar-Variables($nodeExe) {
    $nodeDir = Split-Path $nodeExe -Parent
    $npmCli = Join-Path $nodeDir "node_modules\npm\bin\npm-cli.js"

    # setx es seguro en ConstrainedLanguage (no usa metodos .NET)
    & setx PLAYWRIGHT_NODEJS_PATH "$nodeExe" > $null 2>&1
    & setx WT_NODE_HOME "$nodeDir" > $null 2>&1
    if (Test-Path $npmCli) { & setx WT_NPM_CLI "$npmCli" > $null 2>&1 }

    # Variables de la sesion actual (uso inmediato)
    $env:PLAYWRIGHT_NODEJS_PATH = $nodeExe
    $env:WT_NODE_HOME = $nodeDir
    if (Test-Path $npmCli) { $env:WT_NPM_CLI = $npmCli }

    Write-Host "      PLAYWRIGHT_NODEJS_PATH = $nodeExe"
    Write-Host "      WT_NODE_HOME           = $nodeDir"
    if (Test-Path $npmCli) { Write-Host "      WT_NPM_CLI             = $npmCli" }

    New-Item -ItemType Directory -Path $DestinoBase -Force | Out-Null
    Set-Content -Path $Marcador -Value $nodeExe -Encoding ASCII
}

# ===========================================================================
Titulo "Instalador de Node.js portable (sin admin)"

# --- 1. Instalacion existente valida? --------------------------------------
Write-Host "[1/6] Comprobando instalacion existente..."
$actual = Buscar-NodeFuncional

if ($actual -and -not $Force) {
    Write-Host ("      Node ya operativo: {0}" -f $actual.Version) -ForegroundColor Green
    Write-Host ("      Ruta: {0}" -f $actual.Exe)
    Registrar-Variables $actual.Exe
    Titulo "NADA QUE HACER - la instalacion ya es valida"
    Write-Host "  (usa -Force para reinstalar de todos modos)" -ForegroundColor DarkGray
    return
}

# --- 2. ZIP -----------------------------------------------------------------
Write-Host "[2/6] Verificando el ZIP..."
if (-not (Test-Path $ZipRuta)) {
    Write-Host "      No hay ZIP offline en vendor\." -ForegroundColor DarkYellow
    Write-Host "      Intentando descargar el oficial de nodejs.org..."
    $descargado = Descargar-NodeZip -Url $urlRemotaNode -Destino $zipTempNode
    if ($descargado) {
        $ZipRuta = $descargado
        $mbDesc = [int]((Get-Item $ZipRuta).Length / 1MB)
        Write-Host ("      Descargado: {0} ({1} MB)" -f $ZipRuta, $mbDesc) -ForegroundColor Green
    } else {
        Write-Host "[X] No hay ZIP y la descarga fallo." -ForegroundColor Red
        Write-Host "    Buscado en:" -ForegroundColor DarkGray
        foreach ($c in $candidatosZip) { Write-Host ("      " + $c) -ForegroundColor DarkGray }
        Write-Host "    Opciones:" -ForegroundColor White
        Write-Host "      1. Conectate a la red corporativa y reintenta:  wt -Instalar" -ForegroundColor Gray
        Write-Host "      2. Descarga el ZIP a mano desde:" -ForegroundColor Gray
        Write-Host ("         " + $urlRemotaNode) -ForegroundColor DarkGray
        Write-Host "         y dejalo en:  <repo>\vendor\node-v26.14.0-win-x64.zip" -ForegroundColor Gray
        Write-Host "      3. O pasa la ruta:  -ZipRuta 'C:\ruta\node-v26.14.0-win-x64.zip'" -ForegroundColor Gray
        return
    }
}
Write-Host "      ZIP: $ZipRuta"

# --- 3. Preparar destino ----------------------------------------------------
Write-Host "[3/6] Preparando carpeta destino..."

$destino = $DestinoBase
$instalacionLimpia = $true

if (Test-Path $DestinoBase) {
    $hayNode = Get-ChildItem -Path $DestinoBase -Recurse -Filter "node.exe" -ErrorAction SilentlyContinue |
               Select-Object -First 1

    if ($hayNode) {
        $v = Probar-Node $hayNode.FullName
        if (-not $v) {
            Write-Host "      Node existente esta bloqueado por un proceso." -ForegroundColor DarkYellow
            Liberar-Node $hayNode.FullName
        }

        Write-Host "      Intentando limpiar instalacion previa..."
        try {
            Remove-Item $DestinoBase -Recurse -Force -ErrorAction Stop
            Write-Host "      Limpieza OK" -ForegroundColor Green
        } catch {
            $sello = (Get-Date).ToString("yyyyMMdd-HHmmss")
            $destino = Join-Path $DestinoBase ("run-" + $sello)
            $instalacionLimpia = $false
            Write-Host "      Archivo bloqueado: no se pudo limpiar." -ForegroundColor DarkYellow
            Write-Host "      Se instalara en una carpeta nueva:" -ForegroundColor DarkYellow
            Write-Host "        $destino" -ForegroundColor DarkYellow
        }
    }
}

New-Item -ItemType Directory -Path $destino -Force | Out-Null

# --- 4. Extraer -------------------------------------------------------------
Write-Host "[4/6] Extrayendo en $destino ..."
try {
    Expand-Archive -Path $ZipRuta -DestinationPath $destino -Force -ErrorAction Stop
} catch {
    Write-Host "[X] Fallo la extraccion:" -ForegroundColor Red
    Write-Host "    $($_.Exception.Message)"
    Write-Host ""
    Write-Host "    Causa habitual: node.exe esta en uso por otra terminal." -ForegroundColor Yellow
    Write-Host "    Solucion: cierra esa terminal y vuelve a ejecutar." -ForegroundColor Yellow
    Write-Host "    Alternativa: usa -Force para instalar en carpeta nueva." -ForegroundColor Yellow
    return
}

# --- 5. Localizar y validar -------------------------------------------------
Write-Host "[5/6] Localizando node.exe..."
$nodeExe = Get-ChildItem -Path $destino -Recurse -Filter "node.exe" -ErrorAction SilentlyContinue |
           Sort-Object LastWriteTime -Descending |
           Select-Object -First 1 -ExpandProperty FullName

if (-not $nodeExe) {
    Write-Host "[X] El ZIP no contiene node.exe" -ForegroundColor Red
    return
}

$version = Probar-Node $nodeExe
if (-not $version) {
    Write-Host "[X] node.exe existe pero no se puede ejecutar (GPO)." -ForegroundColor Red
    Write-Host "    Ruta: $nodeExe"
    Write-Host "    Comprueba que este dentro de %TEMP% = $env:TEMP"
    return
}
Write-Host ("      node.exe OK -> {0}" -f $version) -ForegroundColor Green

$nodeDir = Split-Path $nodeExe -Parent
$npmCli = Join-Path $nodeDir "node_modules\npm\bin\npm-cli.js"
if (Test-Path $npmCli) {
    try {
        $npmVer = & $nodeExe $npmCli --version 2>$null
        Write-Host ("      npm OK -> {0}" -f $npmVer) -ForegroundColor Green
    } catch { }
}

# --- 5b. Quitar shims .ps1 de npm/npx ---------------------------------------
# El ZIP oficial trae npm.ps1 y npx.ps1. PowerShell los prefiere sobre el .cmd,
# pero USAN [Management.Automation.Language.Parser], que esta BLOQUEADO en
# ConstrainedLanguage. Resultado:
#
#   npm : Cannot invoke method. Method invocation is supported only on core
#         types in this language mode.
#
# Al eliminarlos, `npm` en PowerShell cae a la funcion de wt_env.ps1 (correcta).
Write-Host "[5b/6] Quitando shims .ps1 de npm/npx (rompen ConstrainedLanguage)..."
$shimsQuitados = 0
foreach ($shim in @("npm.ps1", "npx.ps1", "corepack.ps1", "yarn.ps1", "pnpm.ps1")) {
    $ruta = Join-Path $nodeDir $shim
    if (Test-Path $ruta) {
        try {
            Remove-Item $ruta -Force -ErrorAction Stop
            Write-Host ("      eliminado: {0}" -f $shim) -ForegroundColor DarkGray
            $shimsQuitados++
        } catch {
            Write-Host ("      [!] no se pudo eliminar {0}" -f $shim) -ForegroundColor DarkYellow
        }
    }
}
if ($shimsQuitados -eq 0) {
    Write-Host "      no habia shims que quitar" -ForegroundColor DarkGray
}

# --- 6. Registrar -----------------------------------------------------------
Write-Host "[6/6] Registrando variables de entorno..."
Registrar-Variables $nodeExe

Titulo "INSTALACION COMPLETA"
Write-Host "  node : $version"
Write-Host "  ruta : $nodeDir"
Write-Host ""
Write-Host "  Abre una terminal NUEVA y prueba:   node --version" -ForegroundColor Yellow
Write-Host ""
Write-Host "  RECUERDA:" -ForegroundColor DarkYellow
Write-Host "   - Node vive en %TEMP%: si se limpian temporales, reejecuta este script."
Write-Host "   - npm/npx necesitan node (no lo reemplazan)."
Write-Host "   - Los .cmd estan bloqueados: usa las funciones de wt_env.ps1."
Write-Host ""
