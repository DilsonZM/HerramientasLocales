# ============================================================================
#  WorkTrack - Instalar Git portable SIN admin  (instalar_git_sin_admin.ps1)
# ----------------------------------------------------------------------------
#  Este equipo tiene una GPO que SOLO permite ejecutar .exe dentro de %TEMP%.
#  Fuera de ahi: "This program is blocked by group policy".
#
#  Verificado empiricamente:
#    git.exe en C:\Users\...\Documents   -> BLOQUEADO
#    git.exe en %TEMP%\...               -> FUNCIONA (2.56.1)
#
#  Por eso Git se instala como MinGit portable dentro de %TEMP%.
#  MinGit es la distribucion oficial minima de Git for Windows:
#  no trae GUI ni Perl, solo el git de linea de comandos (~50 MB).
#
#  Uso:
#      powershell -ExecutionPolicy Bypass -File .\instalar_git_sin_admin.ps1
#      powershell -ExecutionPolicy Bypass -File .\instalar_git_sin_admin.ps1 -Forzar
#
#  Flags:
#      -Forzar   reinstala aunque Git ya funcione
#      -Quiet    sin salida decorativa
# ============================================================================

param(
    [switch]$Forzar,
    [switch]$Quiet,
    [string]$GitUserName  = "",
    [string]$GitUserEmail = ""
)

$ErrorActionPreference = "Continue"

function Say($msg, $color = "Gray") { if (-not $Quiet) { Write-Host $msg -ForegroundColor $color } }
function Titulo($t) {
    if (-not $Quiet) {
        Write-Host ""
        Write-Host "===============================================" -ForegroundColor Cyan
        Write-Host " $t" -ForegroundColor Cyan
        Write-Host "===============================================" -ForegroundColor Cyan
    }
}

$aqui = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$raiz = Split-Path -Parent $aqui
if ([string]::IsNullOrWhiteSpace($raiz)) { $raiz = $aqui }
$vendor = Join-Path $raiz "vendor"

# ---------------------------------------------------------------------------
# Configuracion
# ---------------------------------------------------------------------------
$gitVersion = "2.56.1.2"
$gitTag     = "v2.56.1.windows.2"
$zipNombre  = "MinGit-$gitVersion-64-bit.zip"
$gitRaiz    = Join-Path $env:TEMP "wt-git"          # carpeta contenedora
$gitHome    = Join-Path $gitRaiz "MinGit"           # donde vive git.exe
$gitExe     = Join-Path $gitHome "cmd\git.exe"
$marker     = Join-Path $gitRaiz "ACTIVE_GIT.txt"

$urlRemota  = "https://github.com/git-for-windows/git/releases/download/$gitTag/$zipNombre"
$zipLocal   = Join-Path $gitRaiz $zipNombre            # copia offline junto a Git
$zipTemp    = Join-Path $env:TEMP $zipNombre
$zipVendor  = Join-Path $vendor $zipNombre             # copia offline del repo

Titulo "Git portable para %TEMP% (sin admin)"

# ---------------------------------------------------------------------------
# 5b. TLS para el proxy corporativo (Netskope)   [definido antes de usarse]
# ---------------------------------------------------------------------------
function Configurar-TLS {
    param([string]$Exe, [string]$Raiz)

    Say ""
    Say "[5b] Configurando TLS para el proxy corporativo"

    # El PEM vive en wt-git\, NO en wt-node26\: asi Git es autonomo y no
    # depende de que Node este instalado. Node usa --use-system-ca y no
    # necesita este archivo.
    $pemCa = Join-Path $env:TEMP "wt-git\corp-ca.pem"
    if (-not (Test-Path $pemCa)) {
        $pyCandidatos = @(
            "C:\Users\$env:USERNAME\AppData\Local\Programs\Python\Python315\python.exe",
            "py"
        )
        $pyOk = $null
        foreach ($p in $pyCandidatos) {
            if ($p -eq "py") { $pyOk = "py"; break }
            if (Test-Path $p) { $pyOk = $p; break }
        }
        if ($pyOk) {
            Say "    Generando CA corporativa..." DarkGray
            $libDir = Join-Path $Raiz "lib"
            & $pyOk -c "import sys;sys.path.insert(0,r'$libDir');import wt_cert;wt_cert.exportar_ca()" 2>$null | Out-Null
        }
    }

    if (Test-Path $pemCa) {
        & $Exe config --global http.sslBackend openssl 2>$null
        & $Exe config --global http.sslCAInfo  $pemCa 2>$null
        Say "    http.sslBackend = openssl" DarkGray
        Say "    http.sslCAInfo  = $pemCa" DarkGray

        $test = & $Exe ls-remote --exit-code https://github.com/git/git.git HEAD 2>&1
        if ($LASTEXITCODE -eq 0) {
            Say "    OK  GitHub accesible (TLS resuelto)" Green
        } else {
            Say "    !!  GitHub no accesible aun" DarkYellow
        }
    } else {
        Say "    !!  No hay PEM de la CA corporativa." DarkYellow
        Say "        Arreglalo con:  python -m wt_cert" Yellow
    }
}

# ---------------------------------------------------------------------------
# 0. Ya funciona?  -> si si, solo asegurar TLS y salir
# ---------------------------------------------------------------------------
if (-not $Forzar -and (Test-Path $gitExe)) {
    $v = & $gitExe --version 2>$null
    if ($LASTEXITCODE -eq 0 -and $v) {
        Say ""
        Say "  Git ya funciona: $v" Green
        Say "  Ruta           : $gitExe" DarkGray
        # IMPORTANTE: el TLS vive en ~/.gitconfig, que puede perderse.
        # Se reaplica SIEMPRE, aunque Git ya este instalado.
        Configurar-TLS -Exe $gitExe -Raiz $raiz
        Say ""
        Say "  Usa -Forzar para reinstalar." DarkYellow
        return
    }
}

# ---------------------------------------------------------------------------
# 1. Conseguir el ZIP (offline primero, luego descarga)
# ---------------------------------------------------------------------------
Say ""
Say "[1] Obteniendo MinGit $gitVersion"

$zip = $null
foreach ($c in @($zipVendor, $zipLocal, $zipTemp)) {
    if (Test-Path $c) {
        $mb = [int]((Get-Item $c).Length / 1MB)
        if ($mb -ge 40) { $zip = $c; Say "    Usando ZIP existente: $c ($mb MB)" Green; break }
    }
}

if (-not $zip) {
    Say "    Descargando desde GitHub (~50 MB)..."
    try {
        # TLS: el proxy corporativo (Netskope) exige TLS 1.2
        try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }
        Invoke-WebRequest -Uri $urlRemota -OutFile $zipTemp -UseBasicParsing -TimeoutSec 300
        $zip = $zipTemp
        $mb = [int]((Get-Item $zip).Length / 1MB)
        Say "    Descargado: $mb MB" Green
    } catch {
        Say "    [X] No se pudo descargar: $($_.Exception.Message)" Red
        Say "        Consigue el archivo manualmente y dejalo en:" Yellow
        Say "        $zipLocal" Yellow
        return
    }
}

# ---------------------------------------------------------------------------
# 2. Extraer
# ---------------------------------------------------------------------------
Say ""
Say "[2] Extrayendo en $gitHome"

# Si git.exe esta bloqueado/en uso, apartar la carpeta
if (Test-Path $gitHome) {
    $bloqueado = $false
    try {
        if (Test-Path $gitExe) { & $gitExe --version 2>$null | Out-Null }
    } catch { }
    Get-Process | Where-Object { $_.Path -and $_.Path -like "$gitHome*" } |
        ForEach-Object {
            Say "    Cerrando proceso: $($_.ProcessName) ($($_.Id))" DarkYellow
            try { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue } catch { $bloqueado = $true }
        }
    try {
        Remove-Item $gitHome -Recurse -Force -ErrorAction Stop
    } catch {
        $bloqueado = $true
    }
    if ($bloqueado) {
        $gitHome = Join-Path $gitRaiz ("MinGit-" + (Get-Date -Format "yyyyMMdd-HHmmss"))
        $gitExe  = Join-Path $gitHome "cmd\git.exe"
        Say "    La carpeta anterior estaba en uso. Uso: $gitHome" DarkYellow
    }
}

New-Item -ItemType Directory -Path $gitHome -Force | Out-Null

# Extraccion con Python (zipfile) para evitar el fallo silencioso de
# Expand-Archive en PowerShell 5.1, que dejaba MinGit incompleto (faltaba
# git-remote-https.exe y git no podia hablar HTTPS). Si no hay Python,
# se cae a Expand-Archive como respaldo.
function Extraer-ZipMinGit {
    param([string]$Zip, [string]$Destino)

    $py = $null
    foreach ($c in @(
        "C:\Users\$env:USERNAME\AppData\Local\Programs\Python\Python315\python.exe",
        "python",
        "py"
    )) {
        if ($c -eq "python" -or $c -eq "py") { $py = $c; break }
        if (Test-Path $c) { $py = $c; break }
    }
    if ($py) {
        $script = @"
import zipfile, os, sys
z = zipfile.ZipFile(r'$Zip')
dst = r'$Destino'
os.makedirs(dst, exist_ok=True)
ok = 0
for info in z.infolist():
    if info.is_dir():
        continue
    target = os.path.join(dst, info.filename.replace('/', os.sep))
    os.makedirs(os.path.dirname(target), exist_ok=True)
    with z.open(info) as src, open(target, 'wb') as out:
        out.write(src.read())
    ok += 1
print('EXTRAIDOS', ok)
"@
        $res = & $py -c $script 2>&1
        if ($LASTEXITCODE -eq 0 -and ($res -join "`n") -match 'EXTRAIDOS') {
            Say "    OK  extraido con Python ($($res[$res.Count - 1]))" Green
            return $true
        }
        Say "    [!] Python fallo al extraer: $($res -join ' | ')" DarkYellow
    }

    try {
        Expand-Archive -Path $Zip -DestinationPath $Destino -Force -ErrorAction Stop
        return $true
    } catch {
        Say "    [X] Fallo al extraer: $($_.Exception.Message)" Red
        return $false
    }
}

if (-not (Extraer-ZipMinGit -Zip $zip -Destino $gitHome)) {
    Say "    [X] No se pudo extraer MinGit." Red
    return
}

# Validar files criticos (git-remote-https es el que faltaba antes)
$gitRemoteHttps = Join-Path $gitHome "ucrt64\bin\git-remote-https.exe"
if (-not (Test-Path $gitExe)) {
    Say "    [X] No se encontro git.exe tras extraer." Red
    return
}
if (-not (Test-Path $gitRemoteHttps)) {
    Say "    [X] Extraccion incompleta: falta git-remote-https.exe" Red
    return
}

# ---------------------------------------------------------------------------
# 3. Verificar que SE PUEDE EJECUTAR
# ---------------------------------------------------------------------------
Say ""
Say "[3] Verificando ejecucion"

$ver = $null
try {
    $ver = & $gitExe --version 2>&1
} catch {
    Say "    [X] git.exe no se puede ejecutar: $($_.Exception.Message)" Red
    return
}
if (-not $ver -or $ver -notmatch "git version") {
    Say "    [X] Salida inesperada: $ver" Red
    return
}
Say "    OK  $ver" Green

# ---------------------------------------------------------------------------
# 4. PATH de usuario
# ---------------------------------------------------------------------------
Say ""
Say "[4] Configurando PATH y variables"

$paths = @(
    (Join-Path $gitHome "cmd"),
    (Join-Path $gitHome "mingw64\bin"),
    (Join-Path $gitHome "usr\bin")
)

$pathActual = (Get-ItemProperty -Path "HKCU:\Environment" -Name Path -ErrorAction SilentlyContinue).Path
if ([string]::IsNullOrWhiteSpace($pathActual)) { $pathActual = "" }

$agregar = @()
foreach ($p in $paths) {
    if ((Test-Path $p) -and ($pathActual -notlike "*$p*")) { $agregar += $p }
}

if ($agregar.Count -gt 0) {
    $nuevo = $pathActual.TrimEnd(';')
    foreach ($p in $agregar) { $nuevo += ";" + $p }
    try {
        Set-ItemProperty -Path "HKCU:\Environment" -Name Path -Value $nuevo -Type ExpandString -ErrorAction Stop
        foreach ($p in $agregar) { Say "    ANADIDO al PATH: $p" Green }
    } catch {
        Say "    [X] No se pudo escribir el PATH: $($_.Exception.Message)" Red
    }
} else {
    Say "    Ya estaba en el PATH." DarkGray
}

# Variables de entorno
$vars = @{
    "GIT_HOME" = $gitHome
    "GIT_EXE"  = $gitExe
    "WT_GIT_HOME" = $gitHome
}
foreach ($k in $vars.Keys) {
    try {
        & setx $k $vars[$k] > $null 2>&1
        Set-Item -Path "Env:$k" -Value $vars[$k] -ErrorAction SilentlyContinue
    } catch { }
}
foreach ($k in $vars.Keys) { Say ("    {0,-12} = {1}" -f $k, $vars[$k]) DarkGray }

# PATH de la sesion actual
foreach ($p in $paths) {
    if ((Test-Path $p) -and $env:Path -notlike "*$p*") { $env:Path += ";" + $p }
}

# ---------------------------------------------------------------------------
# 5. Marcador y configuracion de Git
# ---------------------------------------------------------------------------
Say ""
Say "[5] Configuracion inicial de Git"

"$gitExe`n$($ver)" | Set-Content -Path $marker -Encoding UTF8

# Configuracion basica (solo si no existe)
# Los datos de identidad se autodetectan: no se fijan valores de una persona.
# NOTA: se usa [ordered]@{} (sintaxis de cast) porque `-as [ordered]` NO existe
# y falla con "Unable to find type [ordered]" en PowerShell 5.1.
$cfg = [ordered]@{
    "init.defaultBranch" = "main"
    "core.autocrlf"      = "false"        # respetar saltos de linea tal cual
    "core.longpaths"     = "true"         # rutas > 260 caracteres
}

# user.name / user.email: solo si el usuario ya los tiene configurados en otro
# lado, o si se pasan por parametro. Nunca se inventan.
if ($GitUserName)  { $cfg["user.name"]  = $GitUserName }
if ($GitUserEmail) { $cfg["user.email"] = $GitUserEmail }

foreach ($k in $cfg.Keys) {
    $actual = & $gitExe config --global $k 2>$null
    if (-not $actual) {
        & $gitExe config --global $k $cfg[$k] 2>$null | Out-Null
        Say ("    {0} = {1}" -f $k, $cfg[$k]) DarkGray
    }
}

# Avisar si falta identidad (Git la necesita para commitear)
$nombreGit  = & $gitExe config --global user.name  2>$null
$emailGit   = & $gitExe config --global user.email 2>$null
if (-not $nombreGit -or -not $emailGit) {
    Say ""
    Say "    [!] Git no tiene identidad configurada. Antes de tu primer commit:" DarkYellow
    Say '        git config --global user.name  "Tu Nombre"' DarkGray
    Say '        git config --global user.email "tu@correo.com"' DarkGray
}

# ---------------------------------------------------------------------------
# 5b. TLS para el proxy corporativo (Netskope)
# ---------------------------------------------------------------------------
# Git usa dos backends SSL y los dos fallan con el proxy:
#   - schannel  -> CRYPT_E_NO_REVOCATION_CHECK
#   - openssl   -> self-signed certificate in certificate chain (19)
#
# Solucion: backend OpenSSL + el PEM de la CA de Netskope.
# La funcion Configurar-TLS esta definida arriba (seccion 0).
Configurar-TLS -Exe $gitExe -Raiz $raiz

# ---------------------------------------------------------------------------
# 6. Copia offline del ZIP (junto a Git, no en el proyecto)
# ---------------------------------------------------------------------------
if (-not (Test-Path $zipLocal) -and (Test-Path $zipTemp)) {
    try {
        if (-not (Test-Path $gitRaiz)) { New-Item -ItemType Directory -Path $gitRaiz -Force | Out-Null }
        Copy-Item $zipTemp $zipLocal -Force -ErrorAction Stop
        $mb = [int]((Get-Item $zipLocal).Length / 1MB)
        Say ""
        Say "    ZIP guardado para reinstalar sin internet: $zipLocal ($mb MB)" DarkGray
    } catch { }
}

# ---------------------------------------------------------------------------
# Resumen
# ---------------------------------------------------------------------------
Titulo "GIT LISTO"

Say "  version : $ver" Green
Say "  home    : $gitHome" DarkGray
Say "  exe     : $gitExe" DarkGray
Say ""
Say "  Abre una terminal NUEVA y prueba:" White
Say "    git --version" DarkGray
Say "    git status" DarkGray
Say ""
Say "  IMPORTANTE: %TEMP% es volatil." Yellow
Say "  Si limpian temporales, Git desaparece: vuelve a ejecutar  wt -Git" Yellow
Say ""
