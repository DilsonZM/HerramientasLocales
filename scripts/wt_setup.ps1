# ============================================================================
#  WorkTrack - DISPARADOR UNICO  (wt_setup.ps1)
# ----------------------------------------------------------------------------
#  Un solo comando hace TODO:
#
#      wt            (alias, si el perfil esta cargado)
#      wt-setup      (idem)
#      powershell -ExecutionPolicy Bypass -File .\wt_setup.ps1
#
#  Que hace, en orden:
#      1. Comprueba si Node funciona ya -> si si, salta al paso 3
#      2. Instala Node portable en %TEMP%  (si falta o esta roto)
#      3. Configura PATH, variables de entorno, JSON y baliza
#      4. Verifica las 5 capas y muestra el resultado
#      5. IMPRIME EL README/RESUMEN EN CONSOLA
#
#  Con -Git tambien instala y configura Git portable (MinGit) en %TEMP%.
#  Git se incluye POR DEFECTO: usa -NoGit para saltarlo.
#
#  No pide admin. No usa .cmd/.bat (bloqueados por GPO).
#
#  Flags:
#      -Forzar        reinstala aunque Node ya funcione
#      -SoloVerificar no instala, solo comprueba y muestra el resumen
#      -SinResumen    no imprime el README al final
#      -Git           (por defecto) incluye Git portable
#      -NoGit         NO toca Git
# ============================================================================

# ============================================================================
#  MODO RAPIDO (por defecto): solo VALIDA y muestra el estado
#  MODO INSTALAR (-Instalar): instala + configura lo que falte
#  MODO DETENER  (-Detener):  mata procesos y libera %TEMP%\wt-*
# ============================================================================

param(
    [switch]$Instalar,
    [switch]$Forzar,
    [switch]$SoloVerificar,
    [switch]$SinResumen,
    [switch]$Git,
    [switch]$NoGit,
    [switch]$Detener,
    [switch]$SoloVer,
    [switch]$NoBorrar
)

# ---------------------------------------------------------------------------
# MODO DETENER: delega en wt_detener.ps1 y sale
# ---------------------------------------------------------------------------
if ($Detener) {
    $detScript = if ($PSScriptRoot) { Join-Path $PSScriptRoot "wt_detener.ps1" } else { "wt_detener.ps1" }
    if (-not (Test-Path $detScript)) {
        Write-Host "No se encontro wt_detener.ps1 en $PSScriptRoot" -ForegroundColor Red
        return
    }
    $argsDet = @()
    if ($Forzar)   { $argsDet += "-Forzar" }
    if ($SoloVer)  { $argsDet += "-SoloVer" }
    if ($NoBorrar) { $argsDet += "-NoBorrar" }
    & powershell -ExecutionPolicy Bypass -File $detScript @argsDet
    return
}

# Por defecto: solo validar (rapido, no toca nada)
# -SoloVerificar se mantiene por compatibilidad
$modoValidar = -not $Instalar
if ($SoloVerificar) { $modoValidar = $true }

# Git va incluido salvo que se pida lo contrario
$incluirGit = -not $NoGit

$ErrorActionPreference = "Continue"

# Este script vive en <proyecto>\scripts\. La raiz es el padre.
$aqui    = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$scripts = $aqui
$raiz    = Split-Path -Parent $aqui
if ([string]::IsNullOrWhiteSpace($raiz)) { $raiz = $aqui }
$lib     = Join-Path $raiz "lib"
$docs    = Join-Path $raiz "docs"
$vendor  = Join-Path $raiz "vendor"

function Titulo($t) {
    Write-Host ""
    Write-Host ("=" * 64) -ForegroundColor Cyan
    Write-Host (" " + $t) -ForegroundColor Cyan
    Write-Host ("=" * 64) -ForegroundColor Cyan
}
function Paso($n, $t) {
    Write-Host ""
    Write-Host ("[$n] " + $t) -ForegroundColor Yellow
}
function Ok($m)    { Write-Host ("    OK   " + $m) -ForegroundColor Green }
function Aviso($m) { Write-Host ("    !!   " + $m) -ForegroundColor DarkYellow }
function Fallo($m) { Write-Host ("    XX   " + $m) -ForegroundColor Red }
function Dato($m)  { Write-Host ("         " + $m) -ForegroundColor DarkGray }

# ---------------------------------------------------------------------------
# 0. Detectar Node operativo
# ---------------------------------------------------------------------------
function Get-NodeOperativo {
    <# Devuelve la ruta de node.exe si existe Y ejecuta, o $null. #>
    $candidatos = @(
        $env:WT_NODE_HOME,
        $env:NODE_HOME
    )
    if ($env:TEMP) {
        $candidatos += (Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64")
        $candidatos += (Join-Path $env:TEMP "wt-node-global\node-v26.14.0-win-x64")
        Get-ChildItem (Join-Path $env:TEMP "wt-node26") -Directory -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending |
            ForEach-Object { $candidatos += $_.FullName }
    }
    $enPath = Get-Command node.exe -ErrorAction SilentlyContinue
    if ($enPath) { $candidatos += (Split-Path $enPath.Source -Parent) }

    foreach ($c in $candidatos) {
        if ([string]::IsNullOrWhiteSpace($c)) { continue }
        $exe = Join-Path $c "node.exe"
        $npm = Join-Path $c "node_modules\npm\bin\npm-cli.js"
        if (-not (Test-Path $exe)) { continue }
        if (-not (Test-Path $npm)) { continue }
        $v = & $exe --version 2>$null
        if ($LASTEXITCODE -eq 0 -and $v) { return $exe }
    }
    return $null
}

function Get-GitOperativo {
    <# Devuelve la ruta de git.exe si existe Y ejecuta, o $null. #>
    $cand = @()
    if ($env:GIT_EXE)     { $cand += $env:GIT_EXE }
    if ($env:WT_GIT_HOME) { $cand += (Join-Path $env:WT_GIT_HOME "cmd\git.exe") }
    if ($env:GIT_HOME)    { $cand += (Join-Path $env:GIT_HOME "cmd\git.exe") }
    if ($env:TEMP) {
        $cand += (Join-Path $env:TEMP "wt-git\MinGit\cmd\git.exe")
        Get-ChildItem (Join-Path $env:TEMP "wt-git") -Directory -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending |
            ForEach-Object { $cand += (Join-Path $_.FullName "cmd\git.exe") }
    }
    foreach ($c in $cand) {
        if ([string]::IsNullOrWhiteSpace($c)) { continue }
        if (-not (Test-Path $c)) { continue }
        $v = & $c --version 2>$null
        if ($LASTEXITCODE -eq 0 -and $v) { return $c }
    }
    return $null
}

# ---------------------------------------------------------------------------
# 0b. Deteccion de componentes
# ---------------------------------------------------------------------------
# El entorno tiene SOLO Node + Git. Lo que se dio de baja no se comprueba
# ni se reinstala.

# ---------------------------------------------------------------------------
# AUTO-REPARACION: descomprime desde vendor\ lo que falte en %TEMP%
# ---------------------------------------------------------------------------
#  La "data maestra" son los ZIP de vendor\. Si %TEMP% esta vacio (alguien lo
#  limpio, se reinicio el equipo, etc.) se vuelve a extraer de ahi.
#  No hace falta internet ni escribir nada.
# ---------------------------------------------------------------------------
function Invoke-ReparacionAutomatica {
    param(
        [bool]$FaltaNode,
        [bool]$FaltaGit
    )

    Titulo "AUTO-REPARACION"

    Write-Host "  Se detecto que falta:" -ForegroundColor Yellow
    if ($FaltaNode) { Write-Host "    - Node.js  (no hay node.exe en %TEMP%)" -ForegroundColor Yellow }
    if ($FaltaGit)  { Write-Host "    - Git      (no hay git.exe en %TEMP%)" -ForegroundColor Yellow }

    Write-Host ""
    Write-Host "  Data maestra (de aqui se descomprime):" -ForegroundColor White
    $hayVendor = $false
    foreach ($z in @("node-v26.14.0-win-x64.zip", "MinGit-2.56.1.2-64-bit.zip")) {
        $ruta = Join-Path $vendor $z
        if (Test-Path $ruta) {
            $mb = [int]((Get-Item $ruta).Length / 1MB)
            Write-Host ("    OK  {0}  ({1} MB)" -f $z, $mb) -ForegroundColor Green
            $hayVendor = $true
        } else {
            Write-Host ("    --  {0}  (no esta)" -f $z) -ForegroundColor DarkYellow
        }
    }
    if (-not $hayVendor) {
        Write-Host ""
        Write-Host "  [!] vendor\ esta vacio: habra que descargar de internet." -ForegroundColor DarkYellow
    }

    Write-Host ""
    Write-Host "  Destino: %TEMP% (es el UNICO sitio donde la GPO deja ejecutar)" -ForegroundColor DarkGray
    Write-Host "  Nada fuera de %TEMP% se modifica." -ForegroundColor DarkGray
    Write-Host ""

    if ($FaltaNode) {
        Paso 1 "Descomprimiendo Node desde vendor\"
        $inst = Join-Path $scripts "instalar_node_sin_admin.ps1"
        if (Test-Path $inst) {
            & powershell -ExecutionPolicy Bypass -File $inst
        } else {
            Fallo "No existe instalar_node_sin_admin.ps1"
        }
    }

    if ($FaltaGit -and $incluirGit) {
        Paso 2 "Descomprimiendo Git desde vendor\"
        $instG = Join-Path $scripts "instalar_git_sin_admin.ps1"
        if (Test-Path $instG) {
            & powershell -ExecutionPolicy Bypass -File $instG
        } else {
            Fallo "No existe instalar_git_sin_admin.ps1"
        }
    } elseif ($FaltaGit -and -not $incluirGit) {
        Aviso "Git falta pero se pidio -NoGit: no se instala"
    }

    # Siempre reconfigurar: PATH, variables, JSON y baliza.
    Paso 3 "Reconfigurando PATH, variables y baliza"
    $config = Join-Path $scripts "configurar_node_global.ps1"
    if (Test-Path $config) {
        & powershell -ExecutionPolicy Bypass -File $config -Quiet
        Ok "Configuracion aplicada"
    } else {
        Fallo "No existe configurar_node_global.ps1"
    }

    Write-Host ""
    Write-Host ("=" * 64) -ForegroundColor Green
    Write-Host " REPARACION TERMINADA" -ForegroundColor Green
    Write-Host ("=" * 64) -ForegroundColor Green
    Write-Host ""
}

Titulo "WorkTrack - entorno portable"

$nodeExe = Get-NodeOperativo
$gitExeD = Get-GitOperativo

# ---------------------------------------------------------------------------
# AUTO-REPARACION EN EL MODO POR DEFECTO
# ---------------------------------------------------------------------------
# Si falta Node o Git, `wt` se arregla solo: descomprime desde vendor\.
# No hay que recordar ningun flag. -SoloVerificar lo impide.
# ---------------------------------------------------------------------------
if ($modoValidar -and -not $SoloVerificar) {
    $faltaNode = -not $nodeExe
    $faltaGit  = (-not $gitExeD) -and $incluirGit

    if ($faltaNode -or $faltaGit) {
        Invoke-ReparacionAutomatica -FaltaNode $faltaNode -FaltaGit $faltaGit
        # Re-detectar tras reparar
        $nodeExe  = Get-NodeOperativo
        $gitExeD  = Get-GitOperativo
    }
}

# ---------------------------------------------------------------------------
# MODO VALIDAR: no instala nada, solo informa
# ---------------------------------------------------------------------------
if ($modoValidar) {

    # Node
    if ($nodeExe) {
        Ok ("Node  " + (& $nodeExe --version))
        Dato $nodeExe
    } else {
        Fallo "Node  NO instalado"
        Dato "Para instalarlo:  wt -Instalar"
    }

    # npm
    if ($nodeExe) {
        $homeNode = Split-Path $nodeExe -Parent
        $npmCliV = Join-Path $homeNode "node_modules\npm\bin\npm-cli.js"
        if (Test-Path $npmCliV) {
            $vNpm = & $nodeExe $npmCliV --version 2>$null
            Ok ("npm   " + $vNpm)
        } else {
            Fallo "npm   incompleto (falta npm-cli.js)"
        }
    }

    # Git
    $gitExeVal = $gitExeD
    if ($gitExeVal) {
        $vGit = & $gitExeVal --version 2>$null
        if ($vGit) { Ok ("Git   " + $vGit); Dato $gitExeVal }
        else       { Fallo "Git   presente pero no ejecuta" }
    } else {
        Fallo "Git   NO instalado"
        Dato "Para instalarlo:  wt -Instalar"
    }

    # (los componentes dados de baja no se comprueban)

    # PATH
    $pReg = (Get-ItemProperty 'HKCU:\Environment' -Name Path -ErrorAction SilentlyContinue).Path
    $faltan = @()
    if ($nodeExe) {
        $homeNodeP = Split-Path $nodeExe -Parent
        if ($pReg -notlike "*$homeNodeP*") { $faltan += "node" }
    }
    if ($gitExeVal) {
        $homeGitP = Split-Path (Split-Path $gitExeVal -Parent) -Parent
        if ($pReg -notlike "*$homeGitP*") { $faltan += "git" }
    }
    if ($faltan.Count -eq 0) { Ok "PATH  correcto" }
    else { Aviso ("PATH  faltan entradas: " + ($faltan -join ", ")) }

    # TLS
    $tls = (Get-ItemProperty 'HKCU:\Environment' -Name NODE_OPTIONS -ErrorAction SilentlyContinue).NODE_OPTIONS
    if ($tls -like "*--use-system-ca*") { Ok "TLS   NODE_OPTIONS = --use-system-ca" }
    else { Aviso "TLS   falta --use-system-ca (npm fallara con el proxy)" }

    # Baliza
    if ((Test-Path (Join-Path $env:USERPROFILE "NODE-EMPIEZA-AQUI.md")) -and
        (Test-Path (Join-Path $env:USERPROFILE "wtenv.ps1"))) {
        Ok "Ayuda documento y lanzador en su sitio"
    } else {
        Aviso "Ayuda faltan el documento o el lanzador"
    }

    # Auto-reparacion
    $auto = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'WT-VerificarEntorno' -ErrorAction SilentlyContinue).'WT-VerificarEntorno'
    if ($auto) { Ok "Auto  activa al iniciar sesion" }
    else       { Aviso "Auto  NO activa (wt -Instalar la configura)" }

    # Veredicto
    Write-Host ""
    $todoOk = $nodeExe -and $gitExeD
    if ($todoOk) {
        Write-Host ("=" * 64) -ForegroundColor Green
        Write-Host " TODO CORRECTO - puedes usar node y git" -ForegroundColor Green
        Write-Host ("=" * 64) -ForegroundColor Green
    } else {
        Write-Host ("=" * 64) -ForegroundColor Yellow
        Write-Host " FALTA ALGO - ejecuta:  wt -Instalar" -ForegroundColor Yellow
        Write-Host ("=" * 64) -ForegroundColor Yellow
        Write-Host ""
        Write-Host "  Otros comandos:" -ForegroundColor White
        Write-Host "    wt -Instalar      instala y configura lo que falte" -ForegroundColor DarkGray
        Write-Host "    wt-info           estado corto de Node" -ForegroundColor DarkGray
        Write-Host "    wt-git-info       estado corto de Git" -ForegroundColor DarkGray
        Write-Host "    wt-ayuda          documentacion completa" -ForegroundColor DarkGray
        Write-Host ""
        return
    }

    # -----------------------------------------------------------------------
    # COMO USARLO (el bloque que necesitan las IA y las personas)
    # -----------------------------------------------------------------------
    $lib  = Join-Path $raiz "lib"
    $proy = $raiz

    Write-Host ""
    Write-Host "  COMO USAR NODE" -ForegroundColor White
    Write-Host "  --------------" -ForegroundColor DarkGray
    Write-Host ""
    Write-Host "  PowerShell / cmd (ya funciona, esta en el PATH):" -ForegroundColor DarkGray
    Write-Host "      node --version" -ForegroundColor Gray
    Write-Host '      node script.js' -ForegroundColor Gray
    Write-Host "      node `"`$env:WT_NPM_CLI`" install express" -ForegroundColor Gray
    Write-Host ""
    Write-Host "  Python (lo mas fiable, no depende del PATH):" -ForegroundColor DarkGray
    Write-Host "      import sys" -ForegroundColor Gray
    Write-Host ("      sys.path.insert(0, r`"" + $lib + "`")") -ForegroundColor Gray
    Write-Host "      from wt_node import run_node, run_npm, run_npx" -ForegroundColor Gray
    Write-Host "" 
    Write-Host "      run_node([`"--version`"])" -ForegroundColor Gray
    Write-Host "      run_npm([`"install`", `"express`"])" -ForegroundColor Gray
    Write-Host ""
    Write-Host "  GIT" -ForegroundColor White
    Write-Host "  ---" -ForegroundColor DarkGray
    Write-Host "      git status  |  git add -A  |  git commit -m `"...`"  |  git push" -ForegroundColor Gray
    Write-Host ""
    Write-Host "  REGLAS QUE NO PUEDES ROMPER" -ForegroundColor White
    Write-Host "  ---------------------------" -ForegroundColor DarkGray
    Write-Host "      NO uses npm.cmd ni npx.cmd  -> no existen (GPO bloquea .cmd)" -ForegroundColor Yellow
    Write-Host "      NO copies node.exe fuera de %TEMP%  -> blocked by group policy" -ForegroundColor Yellow
    Write-Host "      NO uses npm install -g / npm link  -> crean .cmd" -ForegroundColor Yellow
    Write-Host "      NO uses `$env:NODE_TLS_REJECT_UNAUTHORIZED=0  -> ya esta resuelto" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "  SI ALGO FALLA" -ForegroundColor White
    Write-Host "  -------------" -ForegroundColor DarkGray
    Write-Host "      wt -Instalar     reinstala y reconfigura" -ForegroundColor Gray
    Write-Host "      wt -Detener      para los procesos y borra %TEMP%\wt-*" -ForegroundColor Gray
    Write-Host "      wt-diagnostico   explica que pasa" -ForegroundColor Gray
    Write-Host ("      Documentacion : " + (Join-Path $env:USERPROFILE "NODE-EMPIEZA-AQUI.md")) -ForegroundColor DarkGray
    Write-Host ""
    return
}

# ---------------------------------------------------------------------------
# MODO INSTALAR: instala y configura
# ---------------------------------------------------------------------------
if ($nodeExe -and -not $Forzar) {
    Ok ("Node ya funciona: " + (& $nodeExe --version))
    Dato $nodeExe
} else {
    Paso 1 "Instalando Node portable en %TEMP%"
    $instalador = Join-Path $scripts "instalar_node_sin_admin.ps1"
    if (-not (Test-Path $instalador)) {
        Fallo "No existe instalar_node_sin_admin.ps1 en $scripts"
        return
    }
    & powershell -ExecutionPolicy Bypass -File $instalador
    $nodeExe = Get-NodeOperativo
    if (-not $nodeExe) {
        Fallo "La instalacion no dejo un Node operativo. Revisa la salida de arriba."
        return
    }
    Ok ("Instalado: " + (& $nodeExe --version))
}

# ---------------------------------------------------------------------------
# 2. Configurar las capas
# ---------------------------------------------------------------------------
if (-not $SoloVerificar) {
    Paso 2 "Configurando PATH, variables y baliza"
    $config = Join-Path $scripts "configurar_node_global.ps1"
    if (Test-Path $config) {
        & powershell -ExecutionPolicy Bypass -File $config -Quiet
        Ok "Configuracion aplicada (5 capas)"
    } else {
        Fallo "No existe configurar_node_global.ps1"
    }
}

# ---------------------------------------------------------------------------
# 3. Verificar las 5 capas
# ---------------------------------------------------------------------------
Paso 3 "Verificando las 5 capas de descubribilidad"

$nodeHome = Split-Path $nodeExe -Parent
$npmCli   = Join-Path $nodeHome "node_modules\npm\bin\npm-cli.js"
$npxCli   = Join-Path $nodeHome "node_modules\npm\bin\npx-cli.js"

# CAPA 1 - PATH de usuario (registro)
$pathReg = (Get-ItemProperty -Path "HKCU:\Environment" -Name Path -ErrorAction SilentlyContinue).Path
if ($pathReg -and $pathReg -like "*$nodeHome*") { Ok "CAPA 1  PATH de usuario contiene node" }
else { Aviso "CAPA 1  PATH de usuario NO contiene node" }

# CAPA 2 - variables de entorno
$varOk = 0
foreach ($v in @("WT_NODE_HOME","NODE_HOME","WT_NPM_CLI","PLAYWRIGHT_NODEJS_PATH")) {
    $val = (Get-ItemProperty -Path "HKCU:\Environment" -Name $v -ErrorAction SilentlyContinue).$v
    if ($val) { $varOk++ }
}
if ($varOk -eq 4) { Ok "CAPA 2  4/4 variables de entorno persistidas" }
else { Aviso ("CAPA 2  solo {0}/4 variables persistidas" -f $varOk) }

# CAPA 2b - TLS para el proxy corporativo
$tls = (Get-ItemProperty -Path "HKCU:\Environment" -Name NODE_OPTIONS -ErrorAction SilentlyContinue).NODE_OPTIONS
if ($tls -like "*--use-system-ca*") { Ok "CAPA 2b NODE_OPTIONS = --use-system-ca (proxy Netskope)" }
else { Aviso "CAPA 2b NODE_OPTIONS sin --use-system-ca -> npm fallara con SELF_SIGNED_CERT_IN_CHAIN" }

# CAPA 3 - descriptor JSON
$jsonProyecto = Join-Path $raiz "node-env.json"
if (Test-Path $jsonProyecto) { Ok ("CAPA 3  " + $jsonProyecto) }
else { Aviso "CAPA 3  node-env.json ausente" }

# CAPA 4 - modulo Python
# OJO: `python` en el PATH suele ser el alias de Microsoft Store, que NO es
# un Python real y falla con "no se encontro Python". Se busca el ejecutable
# de verdad primero.
$pyExe = $null
foreach ($c in @(
    (Join-Path $env:LOCALAPPDATA "Programs\Python\Python315\python.exe"),
    (Join-Path $env:LOCALAPPDATA "Programs\Python\Python314\python.exe"),
    (Join-Path $env:LOCALAPPDATA "Programs\Python\Python313\python.exe"),
    (Join-Path $env:LOCALAPPDATA "Programs\Python\Python312\python.exe")
)) {
    if (Test-Path $c) { $pyExe = $c; break }
}
if (-not $pyExe) {
    # Buscar cualquier Python3* en Programs
    $base = Join-Path $env:LOCALAPPDATA "Programs\Python"
    if (Test-Path $base) {
        $dir = Get-ChildItem $base -Directory -Filter "Python3*" -ErrorAction SilentlyContinue |
               Sort-Object Name -Descending | Select-Object -First 1
        if ($dir) {
            $cand = Join-Path $dir.FullName "python.exe"
            if (Test-Path $cand) { $pyExe = $cand }
        }
    }
}
if (-not $pyExe) {
    $cmdPy = Get-Command python.exe -ErrorAction SilentlyContinue
    if ($cmdPy -and $cmdPy.Source -notlike "*WindowsApps*") { $pyExe = $cmdPy.Source }
}

if ($pyExe) {
    $salida = & $pyExe -c "import sys;sys.path.insert(0,r'$lib');from wt_node import run_node;print(run_node(['--version']).stdout.strip())" 2>&1
    if ($salida -match "^v\d") { Ok ("CAPA 4  wt_node.py -> " + $salida) }
    else { Aviso ("CAPA 4  wt_node.py respondio: " + ($salida -join " ")) }
} else {
    Aviso "CAPA 4  no se encontro python.exe real (el del PATH es el alias de Store)"
}

# CAPA 5 - baliza
$docPerfil = Join-Path $env:USERPROFILE "NODE-EMPIEZA-AQUI.md"
$beacon    = Join-Path $raiz ".node-beacon.json"
$balizaOk = (Test-Path $docPerfil) -and (Test-Path $beacon)
if ($balizaOk)  { Ok ("CAPA 5  baliza en " + $docPerfil) }
else            { Aviso "CAPA 5  baliza incompleta" }

# Prueba real de ejecucion
$prueba = & $nodeExe -e "console.log('node-ok-'+process.version)" 2>&1
if ($prueba -match "node-ok-") { Ok ("Ejecucion real: " + $prueba) }
else { Fallo ("Ejecucion real fallo: " + $prueba) }

# NOTA: CAPA 6 (Git) se comprueba DESPUES del paso [4], porque ese paso es
# el que instala Git. Comprobarlo antes daba falsos negativos cuando el
# git.exe viejo estaba bloqueado por un proceso.

# ---------------------------------------------------------------------------
# GIT portable (incluido por defecto; -NoGit lo salta)
# ---------------------------------------------------------------------------
$gitExe = $null
if ($incluirGit) {
    function Get-GitOperativo {
        $cand = @()
        if ($env:GIT_EXE) { $cand += $env:GIT_EXE }
        if ($env:WT_GIT_HOME) { $cand += (Join-Path $env:WT_GIT_HOME "cmd\git.exe") }
        if ($env:TEMP) {
            $cand += (Join-Path $env:TEMP "wt-git\MinGit\cmd\git.exe")
            Get-ChildItem (Join-Path $env:TEMP "wt-git") -Directory -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending |
                ForEach-Object { $cand += (Join-Path $_.FullName "cmd\git.exe") }
        }
        foreach ($c in $cand) {
            if ([string]::IsNullOrWhiteSpace($c)) { continue }
            if (-not (Test-Path $c)) { continue }
            $v = & $c --version 2>$null
            if ($LASTEXITCODE -eq 0 -and $v) { return $c }
        }
        return $null
    }

    Paso 4 "Git portable"
    $gitExe = Get-GitOperativo
    if ($gitExe -and -not $Forzar) {
        Ok ("Git ya funciona: " + (& $gitExe --version))
        Dato $gitExe
    } elseif (-not $SoloVerificar) {
        $instGit = Join-Path $scripts "instalar_git_sin_admin.ps1"
        if (Test-Path $instGit) {
            & powershell -ExecutionPolicy Bypass -File $instGit -Quiet
            $gitExe = Get-GitOperativo
            if ($gitExe) { Ok ("Git instalado: " + (& $gitExe --version)) }
            else { Fallo "Git no quedo operativo" }
        } else { Fallo "No existe instalar_git_sin_admin.ps1" }
    }

    # CAPA 6 - Git (se comprueba aqui, DESPUES de intentar instalarlo)
    $gitDetectado = Get-GitOperativo
    if ($gitDetectado) {
        $gv = & $gitDetectado --version 2>$null
        if ($gv) { Ok ("CAPA 6  Git -> " + $gv) }
        else     { Aviso "CAPA 6  git.exe presente pero no ejecuta" }
    } else {
        Aviso "CAPA 6  Git no instalado (ejecuta: wt -Instalar)"
    }

    # (CAPA 7 eliminada: el entorno tiene SOLO Node + Git)
}

# ---------------------------------------------------------------------------
# Resumen / README en consola
# ---------------------------------------------------------------------------
if (-not $SinResumen) {
    Titulo "LO QUE DEBES TENER EN CUENTA"

    Write-Host ""
    Write-Host "  QUE HAY INSTALADO" -ForegroundColor White
    Write-Host ("    node  " + (& $nodeExe --version)) -ForegroundColor DarkGray
    Write-Host ("    npm   " + (& $nodeExe $npmCli --version)) -ForegroundColor DarkGray
    Write-Host ("    ruta  " + $nodeHome) -ForegroundColor DarkGray

    Write-Host ""
    Write-Host "  REGLAS DEL EQUIPO (GPO) - incumplirlas rompe todo" -ForegroundColor White
    Write-Host "    - node.exe SOLO se ejecuta dentro de %TEMP%" -ForegroundColor DarkGray
    Write-Host "      Fuera de ahi: WinError 1260 / Access denied" -ForegroundColor DarkGray
    Write-Host "    - .cmd y .bat estan BLOQUEADOS en todas las rutas" -ForegroundColor DarkGray
    Write-Host "      Por eso no hay npm.cmd ni npx.cmd" -ForegroundColor DarkGray
    Write-Host "    - PowerShell esta en ConstrainedLanguage" -ForegroundColor DarkGray
    Write-Host "      Usa setx (no [Environment]::SetEnvironmentVariable)" -ForegroundColor DarkGray
    Write-Host "      Usa [System.Math]::Round (no [math]::Round)" -ForegroundColor DarkGray
    Write-Host "    - Playwright usa Edge del sistema, NO Chromium" -ForegroundColor DarkGray
    Write-Host "    - Nada de npm install -g ni npm link (crean .cmd)" -ForegroundColor DarkGray

    Write-Host ""
    Write-Host "  COMO USAR NODE" -ForegroundColor White
    Write-Host "    Terminal PowerShell nueva:   node --version" -ForegroundColor DarkGray
    Write-Host "    npm / npx:                   node `"`$env:WT_NPM_CLI`" install express" -ForegroundColor DarkGray
    Write-Host "    Desde Python:                from wt_node import run_node, run_npm" -ForegroundColor DarkGray
    Write-Host "    Ver estado:                  wt-info" -ForegroundColor DarkGray

    if ($gitExe) {
        Write-Host ""
        Write-Host "  GIT (versionado local)" -ForegroundColor White
        Write-Host ("    " + (& $gitExe --version)) -ForegroundColor DarkGray
        Write-Host ("    exe: " + $gitExe) -ForegroundColor DarkGray
        Write-Host "    Iniciar repositorio en una carpeta:" -ForegroundColor DarkGray
        Write-Host "      cd <tu-carpeta>" -ForegroundColor DarkGray
        Write-Host "      git init" -ForegroundColor DarkGray
        Write-Host "      git add -A" -ForegroundColor DarkGray
        Write-Host '      git commit -m "primer commit"' -ForegroundColor DarkGray
    }

    Write-Host ""
    Write-Host "  CERTIFICADOS (error SELF_SIGNED_CERT_IN_CHAIN)" -ForegroundColor White
    Write-Host "    El proxy Netskope intercepta HTTPS y npm falla." -ForegroundColor DarkGray
    Write-Host "    Ya resuelto con:  NODE_OPTIONS = --use-system-ca" -ForegroundColor Green
    Write-Host "    Si hiciera falta la alternativa:" -ForegroundColor DarkGray
    Write-Host "      python -m wt_cert" -ForegroundColor DarkGray
    Write-Host '      $env:NODE_EXTRA_CA_CERTS = "$env:TEMP\wt-node26\corp-ca.pem"' -ForegroundColor DarkGray

    Write-Host ""
    Write-Host "  SI ALGO FALLA" -ForegroundColor White
    Write-Host "    Reinstalar todo:             wt -Instalar -Forzar" -ForegroundColor DarkGray
    Write-Host "    Solo comprobar:              wt" -ForegroundColor DarkGray
    Write-Host "    Liberar y borrar %TEMP%:     wt -Detener -Forzar" -ForegroundColor DarkGray
    Write-Host "    Documento de ayuda:" -ForegroundColor DarkGray
    Write-Host ("      " + $docPerfil) -ForegroundColor DarkGray
    Write-Host "    JSON para agentes:" -ForegroundColor DarkGray
    Write-Host ("      " + $beacon) -ForegroundColor DarkGray
    Write-Host ""
    Write-Host "  NOTA: si 'wt' abre una ventana de Windows Terminal, el perfil no cargo." -ForegroundColor Yellow
    Write-Host "  En ese caso usa 'wtenv' (nunca colisiona) o abre una terminal nueva." -ForegroundColor DarkGray

    Write-Host ""
    Write-Host "  PLAN B - A MANO POR LA GUI (tu puedes hacerlo)" -ForegroundColor White
    Write-Host "    Si los scripts fallan, esto se puede arreglar sin admin:" -ForegroundColor DarkGray
    Write-Host "      1. Win+R  ->  rundll32 sysdm.cpl,EditEnvironmentVariables" -ForegroundColor DarkGray
    Write-Host "         (o: Inicio -> 'Editar las variables de entorno del sistema')" -ForegroundColor DarkGray
    Write-Host "      2. En 'Variables de usuario de <tu usuario>':" -ForegroundColor DarkGray
    Write-Host "" -ForegroundColor DarkGray
    Write-Host "         Path      Editar -> Nuevo -> pegar:" -ForegroundColor DarkGray
    Write-Host ("                    " + $nodeHome) -ForegroundColor Gray
    Write-Host "" -ForegroundColor DarkGray
    Write-Host "         Nuevo -> Nombre / Valor:" -ForegroundColor DarkGray
    Write-Host ("           NODE_HOME              = " + $nodeHome) -ForegroundColor Gray
    Write-Host ("           NODE_EXE               = " + $nodeExe) -ForegroundColor Gray
    Write-Host ("           WT_NODE_HOME           = " + $nodeHome) -ForegroundColor Gray
    Write-Host ("           WT_NPM_CLI             = " + $npmCli) -ForegroundColor Gray
    Write-Host ("           WT_NPX_CLI             = " + $npxCli) -ForegroundColor Gray
    Write-Host ("           PLAYWRIGHT_NODEJS_PATH = " + $nodeExe) -ForegroundColor Gray
    Write-Host "" -ForegroundColor DarkGray
    Write-Host "      3. Aceptar todo y ABRIR UNA TERMINAL NUEVA." -ForegroundColor DarkGray
    Write-Host "" -ForegroundColor DarkGray
    Write-Host "    Nota: la GUI escribe lo mismo que el script. Sirve para" -ForegroundColor DarkGray
    Write-Host "    desatascar el equipo cuando no puedes ejecutar .ps1." -ForegroundColor DarkGray

    Write-Host ""
    Write-Host "  IMPORTANTE: %TEMP% es volatil." -ForegroundColor Yellow
    Write-Host "  Si limpian temporales, Node desaparece: vuelve a ejecutar  wt" -ForegroundColor Yellow

    Write-Host ""
    Write-Host ("=" * 64) -ForegroundColor Cyan
    Write-Host " LISTO" -ForegroundColor Green
    Write-Host ("=" * 64) -ForegroundColor Cyan
    Write-Host ""
}
