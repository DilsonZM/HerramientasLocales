# ============================================================================
#  WorkTrack - Node / npm / npx / Git en PowerShell  (sin admin)
# ----------------------------------------------------------------------------
#  Se carga automaticamente en cada sesion de PowerShell (desde el perfil).
#
#  Este archivo NO instala nada. Solo expone funciones que saben donde estan
#  Node y Git, y como invocarlos, porque los .cmd estan bloqueados por GPO.
#
#  COMPONENTES:
#    - Node.js portable  -> %TEMP%\wt-node26\node-v26.14.0-win-x64\
#    - Git portable      -> %TEMP%\wt-git\MinGit\
#
#  Descubrimiento del entorno (ver configurar_node_global.ps1):
#    1. PATH de usuario       -> node y git ya estan en el PATH
#    2. Variables de entorno  -> WT_NODE_HOME, NODE_HOME, ...
#    3. node-env.json         -> descriptor con todas las rutas
#    4. wt_node.py            -> modulo Python
# ============================================================================

# ---------------------------------------------------------------------------
# GUARD DE IDEMPOTENCIA
# ---------------------------------------------------------------------------
# PowerShell carga DOS perfiles: CurrentUserAllHosts (profile.ps1) y
# CurrentUserCurrentHost (Microsoft.PowerShell_profile.ps1 o VSCode_profile.ps1).
# Si ambos hacen dot-source de este archivo, se ejecuta 2 veces y los avisos
# salen duplicados. Este guard lo evita.
if ($global:WtEnvCargado) { return }
$global:WtEnvCargado = $true

function Get-WtNodeHome {
    <# Localiza la carpeta de Node con node.exe + npm. #>
    $candidatos = @()

    foreach ($v in @($env:WT_NODE_HOME, $env:NODE_HOME)) {
        if (-not [string]::IsNullOrWhiteSpace($v)) { $candidatos += $v }
    }

    if ($env:TEMP) {
        $candidatos += (Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64")
        if (Test-Path (Join-Path $env:TEMP "wt-node26")) {
            Get-ChildItem (Join-Path $env:TEMP "wt-node26") -Directory -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending |
                ForEach-Object { $candidatos += $_.FullName }
        }
    }

    # node.exe en el PATH (si ya esta configurado globalmente)
    $cmd = Get-Command node.exe -ErrorAction SilentlyContinue
    if ($cmd) { $candidatos += (Split-Path $cmd.Source -Parent) }

    foreach ($c in $candidatos) {
        if ([string]::IsNullOrWhiteSpace($c)) { continue }
        $exe = Join-Path $c "node.exe"
        $npm = Join-Path $c "node_modules\npm\bin\npm-cli.js"
        if ((Test-Path $exe) -and (Test-Path $npm)) { return $c }
    }
    return $null
}

${global:WtNodeHome} = Get-WtNodeHome

# ---------------------------------------------------------------------------
# Rutas del proyecto
# ---------------------------------------------------------------------------
${global:WtScripts} = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace(${global:WtScripts})) {
    ${global:WtScripts} = Split-Path -Parent $MyInvocation.MyCommand.Path
}
${global:WtCarpeta} = Split-Path -Parent ${global:WtScripts}
if ([string]::IsNullOrWhiteSpace(${global:WtCarpeta})) { ${global:WtCarpeta} = ${global:WtScripts} }

${global:WtSetupPs1} = Join-Path ${global:WtScripts} "wt_setup.ps1"

# ---------------------------------------------------------------------------
# DISPARADOR UNICO (se define ANTES de saber si Node existe:
# si Node falta, es justo cuando mas falta hace poder ejecutar `wt`)
# ---------------------------------------------------------------------------
function global:wt {
    <#
    .SYNOPSIS  Valida el entorno portable. Con -Instalar, lo instala y configura.
    .DESCRIPTION
        Por defecto VALIDA y, si falta algo, lo RECONSTRUYE SOLO desde vendor\
        (Node + Git). No hay que pasar ningun flag.

        -Instalar      instala y configura explicitamente (reaplica las capas).
        -SoloVerificar solo comprueba, nunca repara.
        -Detener       libera procesos y borra %TEMP%\wt-*.
    .EXAMPLE   wt                  valida y repara si hace falta
    .EXAMPLE   wt -Instalar        instala y configura lo que falte
    .EXAMPLE   wt -Instalar -Forzar   reinstala aunque ya funcione
    .EXAMPLE   wt -SoloVerificar   solo comprueba, nunca repara
    .EXAMPLE   wt -Detener -Forzar   borra %TEMP%\wt-*
    #>
    if (-not (Test-Path ${global:WtSetupPs1})) {
        Write-Host "No se encontro wt_setup.ps1 en ${global:WtScripts}" -ForegroundColor Red
        return
    }
    & powershell -ExecutionPolicy Bypass -File ${global:WtSetupPs1} @args
}

# ---------------------------------------------------------------------------
# ALIAS SIN COLISION
# ---------------------------------------------------------------------------
# 'wt' es TAMBIEN el ejecutable de Windows Terminal
# (C:\...\WindowsApps\wt.exe). Si la funcion no esta cargada (terminal abierta
# antes de instalar), escribir `wt` abre una ventana nueva de Windows Terminal
# en lugar de ejecutar nuestro script. Eso confunde mucho.
#
# Solucion: alias con nombres que NO colisionan con nada del sistema.
Set-Alias -Name wt-setup -Value wt -Scope Global -Force
Set-Alias -Name wtenv   -Value wt -Scope Global -Force
Set-Alias -Name wt-node -Value wt -Scope Global -Force

function global:wt-detener {
    <#
    .SYNOPSIS  Detiene y libera el entorno portable (node/git de %TEMP%).
    .DESCRIPTION
        Busca procesos con la ruta dentro de %TEMP%\wt-*, los detiene y borra
        las carpetas. Util cuando "Access to the path 'git.exe' is denied".

        Equivalente a:  wt -Detener
    .EXAMPLE   wt-detener              pregunta antes de borrar
    .EXAMPLE   wt-detener -Forzar      no pregunta
    .EXAMPLE   wt-detener -SoloVer     solo lista lo que bloquea
    .EXAMPLE   wt-detener -NoBorrar    detiene pero conserva las carpetas
    #>
    $det = Join-Path ${global:WtScripts} "wt_detener.ps1"
    if (-not (Test-Path $det)) {
        Write-Host "No se encontro wt_detener.ps1 en ${global:WtScripts}" -ForegroundColor Red
        return
    }
    & powershell -ExecutionPolicy Bypass -File $det @args
}

function global:wt-ayuda {
    <# Muestra el README en consola. #>
    $md = Join-Path ${global:WtCarpeta} "docs\README.md"
    if (Test-Path $md) {
        Get-Content $md -Encoding UTF8 | ForEach-Object { Write-Host $_ }
    } else {
        Write-Host "README.md no encontrado en ${global:WtCarpeta}\docs" -ForegroundColor Yellow
    }
}

function global:wt-diagnostico {
    <#
    .SYNOPSIS  Comprueba que el entorno esta bien y explica la colision con Windows Terminal.
    .EXAMPLE   wt-diagnostico
    #>
    Write-Host ""
    Write-Host "  Diagnostico del entorno WorkTrack" -ForegroundColor Cyan
    Write-Host "  ---------------------------------" -ForegroundColor DarkGray
    Write-Host ""

    # 1. Que resuelve `wt`
    $cmdWt = Get-Command wt -ErrorAction SilentlyContinue
    if ($cmdWt) {
        if ($cmdWt.CommandType -eq "Function") {
            Write-Host "  wt          : Funcion (nuestro script) - OK" -ForegroundColor Green
        } else {
            Write-Host "  wt          : $($cmdWt.CommandType) -> $($cmdWt.Source)" -ForegroundColor Red
            Write-Host "                ^^ COLISION: esto es Windows Terminal, no nuestro script" -ForegroundColor Red
            Write-Host "                Usa wtenv en su lugar." -ForegroundColor Yellow
        }
    } else {
        Write-Host "  wt          : no definido -> se usara wt.exe (Windows Terminal)" -ForegroundColor Red
        Write-Host "                Usa wtenv en su lugar." -ForegroundColor Yellow
    }

    # 2. Alias seguros
    foreach ($a in @("wtenv", "wt-setup", "wt-node")) {
        $c = Get-Command $a -ErrorAction SilentlyContinue
        if ($c) { Write-Host ("  {0,-11} : OK ({1})" -f $a, $c.CommandType) -ForegroundColor Green }
        else    { Write-Host ("  {0,-11} : NO disponible" -f $a) -ForegroundColor Red }
    }

    Write-Host ""
    Write-Host "  Componentes" -ForegroundColor Cyan
    Write-Host "  -----------" -ForegroundColor DarkGray

    # 3. Node
    if (${global:WtNodeHome}) {
        Write-Host ("  node        : " + (& ${global:WtNodeExe} --version 2>&1) + "  OK") -ForegroundColor Green
        Write-Host ("  npm         : " + (& ${global:WtNodeExe} ${global:WtNpmCli} --version 2>&1) + "  OK") -ForegroundColor Green
    } else {
        Write-Host "  node        : NO encontrado  ->  wt -Instalar" -ForegroundColor Red
    }

    # 4. Git
    if (${global:WtGitExe}) {
        Write-Host ("  git         : " + (& ${global:WtGitExe} --version 2>&1) + "  OK") -ForegroundColor Green
    } else {
        Write-Host "  git         : NO encontrado  ->  wt -Instalar" -ForegroundColor Red
    }

    # 5. Perfil
    $perfil = $PROFILE.CurrentUserCurrentHost
    if (Test-Path $perfil) {
        $cont = Get-Content $perfil -Raw -ErrorAction SilentlyContinue
        if ($cont -like "*wt_env.ps1*") {
            Write-Host "  perfil      : carga wt_env.ps1  OK" -ForegroundColor Green
        } else {
            Write-Host "  perfil      : NO carga wt_env.ps1" -ForegroundColor Red
        }
    } else {
        Write-Host "  perfil      : no existe ($perfil)" -ForegroundColor Yellow
    }

    Write-Host ""
    Write-Host "  Usa  wt  para validar y reparar (Node + Git)." -ForegroundColor Yellow
    Write-Host "  Usa  wt -Detener -Forzar  para liberar y borrar %TEMP%\wt-*." -ForegroundColor Yellow
    Write-Host ""
}

function global:wt-doc {
    <# Abre el documento de ayuda para agentes. #>
    $doc = Join-Path $env:USERPROFILE "NODE-EMPIEZA-AQUI.md"
    if (Test-Path $doc) { Start-Process notepad.exe $doc }
    else {
        $alt = Join-Path ${global:WtCarpeta} "docs\NODE-EMPIEZA-AQUI.md"
        if (Test-Path $alt) { Start-Process notepad.exe $alt }
        else { Write-Host "No existe $doc  ->  ejecuta: wt" -ForegroundColor Yellow }
    }
}

function global:Get-WtGitExe {
    <# Busca git.exe. Global porque la funcion global:git lo invoca. #>
    $cand = @()
    if ($env:GIT_EXE)      { $cand += $env:GIT_EXE }
    if ($env:WT_GIT_HOME)  { $cand += (Join-Path $env:WT_GIT_HOME "cmd\git.exe") }
    if ($env:GIT_HOME)     { $cand += (Join-Path $env:GIT_HOME "cmd\git.exe") }
    if ($env:TEMP) {
        $cand += (Join-Path $env:TEMP "wt-git\MinGit\cmd\git.exe")
        Get-ChildItem (Join-Path $env:TEMP "wt-git") -Directory -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending |
            ForEach-Object { $cand += (Join-Path $_.FullName "cmd\git.exe") }
    }
    foreach ($c in $cand) {
        if ([string]::IsNullOrWhiteSpace($c)) { continue }
        if (Test-Path $c) { return $c }
    }
    return $null
}

${global:WtGitExe} = Get-WtGitExe

if (${global:WtGitExe}) {
    $gitHomeSesion = Split-Path (Split-Path ${global:WtGitExe} -Parent) -Parent
    $env:GIT_HOME    = $gitHomeSesion
    $env:GIT_EXE     = ${global:WtGitExe}
    $env:WT_GIT_HOME = $gitHomeSesion
    foreach ($sub in @("cmd", "mingw64\bin", "usr\bin")) {
        $p = Join-Path $gitHomeSesion $sub
        if ((Test-Path $p) -and $env:Path -notlike "*$p*") { $env:Path += ";" + $p }
    }
}

function global:git {
    <# Git portable.  Ej: git init   |   git status   |   git commit -m "x" #>
    # Se busca en el momento de la llamada, NO al cargar el perfil.
    $exe = Get-WtGitExe
    if (-not $exe) {
        Write-Host "Git portable no encontrado." -ForegroundColor Red
        Write-Host "  Restauralo con:" -ForegroundColor Yellow
        Write-Host '    powershell -ExecutionPolicy Bypass -File "<repo>\scripts\instalar_git_sin_admin.ps1"' -ForegroundColor White
        return
    }
    & $exe @args
}

function global:wt-git-info {
    <# Estado de Git. #>
    $exe = Get-WtGitExe
    Write-Host ""
    Write-Host "  Git portable" -ForegroundColor Cyan
    Write-Host "  ------------" -ForegroundColor DarkGray
    if ($exe) {
        Write-Host ("  version : " + (& $exe --version 2>&1))
        Write-Host ("  exe     : " + $exe)
        $ca = & $exe config --global http.sslCAInfo 2>$null
        if ($ca) { Write-Host ("  CA      : " + $ca) }
    } else {
        Write-Host "  NO instalado" -ForegroundColor Yellow
    }
    Write-Host ""
}
# ---------------------------------------------------------------------------
# NODE portable
# ---------------------------------------------------------------------------
if (-not ${global:WtNodeHome}) {
    Write-Warning "Node portable no encontrado."
    Write-Warning "Ejecuta UN solo comando para arreglarlo todo:"
    Write-Warning "  wt"
    Write-Warning "  (se reinstala solo desde vendor\)"
    return
}

${global:WtNodeExe} = Join-Path ${global:WtNodeHome} "node.exe"
${global:WtNpmCli}  = Join-Path ${global:WtNodeHome} "node_modules\npm\bin\npm-cli.js"
${global:WtNpxCli}  = Join-Path ${global:WtNodeHome} "node_modules\npm\bin\npx-cli.js"

# Variables de la sesion
$env:WT_NODE_HOME = ${global:WtNodeHome}
$env:NODE_HOME    = ${global:WtNodeHome}
$env:PLAYWRIGHT_NODEJS_PATH = ${global:WtNodeExe}
$env:WT_NPM_CLI   = ${global:WtNpmCli}
$env:WT_NPX_CLI   = ${global:WtNpxCli}

# ---------------------------------------------------------------------------
# TLS: el proxy corporativo (Netskope) intercepta HTTPS y Node no confia en su CA.
# --use-system-ca hace que Node use el almacen de certificados de Windows,
# donde Netskope ya esta instalada. Es la solucion correcta.
# ---------------------------------------------------------------------------
if ($env:NODE_OPTIONS -notlike "*--use-system-ca*") {
    $env:NODE_OPTIONS = ("--use-system-ca " + $env:NODE_OPTIONS).Trim()
}

# NODE_TLS_REJECT_UNAUTHORIZED=0 desactiva TODA la verificacion TLS.
# Solo se deja si el usuario lo puso a proposito; se avisa.
if ($env:NODE_TLS_REJECT_UNAUTHORIZED -eq "0") {
    Write-Host "[aviso] NODE_TLS_REJECT_UNAUTHORIZED=0 desactiva la verificacion TLS." -ForegroundColor DarkYellow
    Write-Host "        No hace falta: --use-system-ca ya resuelve el proxy." -ForegroundColor DarkYellow
}

# PATH de la sesion (para procesos hijos)
if ($env:Path -notlike "*${global:WtNodeHome}*") {
    $env:Path = $env:Path.TrimEnd(';') + ";" + ${global:WtNodeHome}
}

# ---------------------------------------------------------------------------
# Funciones
# ---------------------------------------------------------------------------
function global:node {
    <# Node portable.  Ej: node --version #>
    & ${global:WtNodeExe} @args
}

function global:npm {
    <# npm.  Ej: npm --version   |   npm install express #>
    & ${global:WtNodeExe} ${global:WtNpmCli} @args
}

function global:npx {
    <# npx.  Ej: npx playwright --version #>
    if (Test-Path ${global:WtNpxCli}) {
        & ${global:WtNodeExe} ${global:WtNpxCli} @args
    } else {
        & ${global:WtNodeExe} ${global:WtNpmCli} exec -- @args
    }
}

function global:wt-info {
    <# Estado del entorno. #>
    Write-Host ""
    Write-Host "  Entorno Node portable" -ForegroundColor Cyan
    Write-Host "  ---------------------" -ForegroundColor DarkGray
    Write-Host ("  node : " + (& ${global:WtNodeExe} --version 2>&1))
    Write-Host ("  npm  : " + (& ${global:WtNodeExe} ${global:WtNpmCli} --version 2>&1))
    Write-Host ("  home : " + ${global:WtNodeHome})
    if ($env:Path -like "*${global:WtNodeHome}*") {
        Write-Host "  PATH : incluido"
    } else {
        Write-Host "  PATH : NO incluido" -ForegroundColor Yellow
    }
    Write-Host ""
}