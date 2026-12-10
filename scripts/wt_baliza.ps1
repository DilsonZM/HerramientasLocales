# ============================================================================
#  WorkTrack - BALIZA de Node  (wt_baliza.ps1)
# ----------------------------------------------------------------------------
#  PROBLEMA QUE RESUELVE
#  ---------------------
#  Un agente intenta "node --version", falla por la GPO y NO TIENE FORMA de
#  saber que en este equipo existe una instalacion portable en %TEMP%.
#
#  SOLUCION: dejar un documento en RUTAS FIJAS Y PREDECIBLES que cualquiera
#  pueda encontrar incluso si no hay Node, ni PATH, ni variables de entorno.
#
#  Rutas publicadas:
#    1. C:\Users\<usuario>\NODE-EMPIEZA-AQUI.md          <- la mas facil
#    2. C:\Users\<usuario>\LEEME-NODE.txt                <- pista en texto plano
#    3. <carpeta del proyecto>\NODE-EMPIEZA-AQUI.md
#    4. %TEMP%\wt-node26\NODE-EMPIEZA-AQUI.md            <- junto a node.exe
#    5. <carpeta del proyecto>\.node-beacon.json         <- version maquina
#    6. %TEMP%\wt-node26\.node-beacon.json
#
#  Este script NO necesita Node para ejecutarse. Solo escribe archivos.
#
#  Uso:
#      powershell -ExecutionPolicy Bypass -File .\wt_baliza.ps1
#      powershell -ExecutionPolicy Bypass -File .\wt_baliza.ps1 -Quiet
# ============================================================================

param(
    [switch]$Quiet
)

$ErrorActionPreference = "Continue"

function Say($msg, $color = "Gray") {
    if (-not $Quiet) { Write-Host $msg -ForegroundColor $color }
}

$aqui = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$raiz = Split-Path -Parent $aqui
if ([string]::IsNullOrWhiteSpace($raiz)) { $raiz = $aqui }
$origenMd = Join-Path $raiz "docs\NODE-EMPIEZA-AQUI.md"
if (-not (Test-Path $origenMd)) { $origenMd = Join-Path $aqui "NODE-EMPIEZA-AQUI.md" }

# ---------------------------------------------------------------------------
# Contenido de emergencia (si el .md original ya no existe)
# ---------------------------------------------------------------------------
$mdEmergencia = @'
# NODE-EMPIEZA-AQUI  (documento de emergencia)

En este equipo **Node esta bloqueado por GPO fuera de %TEMP%**.
La instalacion portable vive en:

    %TEMP%\wt-node26\node-v26.14.0-win-x64\node.exe

## Como usarlo ahora

```powershell
python -m wt_node
```

o, si wt_node.py no esta en el directorio actual:

```powershell
python -c "import sys;sys.path.insert(0,r'__CARPETA__');from wt_node import run_node;print(run_node(['--version']).stdout)"
```

## Reglas

- `node.exe` solo se ejecuta dentro de `%TEMP%`.
- `.cmd` y `.bat` estan bloqueados en TODAS las rutas (no hay `npm.cmd`).
- Para npm: `from wt_node import run_npm; run_npm(["install","paquete"])`.
- Si los temporales se limpiaron, reinstala:

```powershell
cd "__CARPETA__"
powershell -ExecutionPolicy Bypass -File .\instalar_node_sin_admin.ps1
powershell -ExecutionPolicy Bypass -File .\configurar_node_global.ps1
```

Documentacion completa: `__CARPETA__\README.md`
'@

if (Test-Path $origenMd) {
    $contenido = Get-Content $origenMd -Raw -Encoding UTF8
    $fuente = $origenMd
} else {
    $contenido = $mdEmergencia
    $fuente = "(contenido de emergencia embebido)"
}

# Sustituir el marcador por la carpeta real de ESTE equipo.
# Asi el .md del repo puede versionarse sin rutas ni nombres de usuario.
$contenido = $contenido -replace '__CARPETA__', $raiz
$contenido = $contenido -replace '<usuario>', $env:USERNAME

# ---------------------------------------------------------------------------
# Guia de uso para IAs (documento aparte, mas corto y directo)
# ---------------------------------------------------------------------------
$origenGuia = Join-Path $raiz "docs\COMO-USAR-NODE-AQUI.md"
$guiaContenido = $null
if (Test-Path $origenGuia) {
    $guiaContenido = Get-Content $origenGuia -Raw -Encoding UTF8
    $guiaContenido = $guiaContenido -replace '__CARPETA__', $raiz
    $guiaContenido = $guiaContenido -replace '<usuario>', $env:USERNAME
}

# ---------------------------------------------------------------------------
# Localizar Node (opcional: la baliza funciona sin Node)
# ---------------------------------------------------------------------------
$nodeHome = $null
$nodeExe  = $null

foreach ($v in @($env:WT_NODE_HOME, $env:NODE_HOME)) {
    if (-not [string]::IsNullOrWhiteSpace($v) -and
        (Test-Path (Join-Path $v "node.exe"))) { $nodeHome = $v; break }
}
if (-not $nodeHome -and $env:TEMP) {
    foreach ($rel in @("wt-node26\node-v26.14.0-win-x64", "wt-node-global\node-v26.14.0-win-x64")) {
        $c = Join-Path $env:TEMP $rel
        if (Test-Path (Join-Path $c "node.exe")) { $nodeHome = $c; break }
    }
    if (-not $nodeHome) {
        $glob = Get-ChildItem (Join-Path $env:TEMP "wt-node*") -Directory -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending
        foreach ($g in $glob) {
            $sub = Get-ChildItem $g.FullName -Directory -Filter "node-v*" -ErrorAction SilentlyContinue |
                   Select-Object -First 1
            if ($sub -and (Test-Path (Join-Path $sub.FullName "node.exe"))) { $nodeHome = $sub.FullName; break }
            if (Test-Path (Join-Path $g.FullName "node.exe")) { $nodeHome = $g.FullName; break }
        }
    }
}
if ($nodeHome) {
    $nodeExe = Join-Path $nodeHome "node.exe"
}

$npmCli = if ($nodeHome) { Join-Path $nodeHome "node_modules\npm\bin\npm-cli.js" } else { $null }
$npxCli = if ($nodeHome) { Join-Path $nodeHome "node_modules\npm\bin\npx-cli.js" } else { $null }

# ---------------------------------------------------------------------------
# Destinos del documento
# ---------------------------------------------------------------------------
# IMPORTANTE: el .md dentro de la carpeta del proyecto es la PLANTILLA
# (versionada en git, con marcadores __CARPETA__ y <usuario>). NO se sobrescribe:
# si se hiciera, el repo acabaria con rutas absolutas y nombres de usuario.
$perfil = $env:USERPROFILE
$destinos = @()

if ($perfil) {
    $destinos += (Join-Path $perfil "NODE-EMPIEZA-AQUI.md")
}
if ($nodeHome) {
    $destinos += (Join-Path (Split-Path $nodeHome -Parent) "NODE-EMPIEZA-AQUI.md")
}

$escritos = @()
foreach ($d in ($destinos | Select-Object -Unique)) {
    try {
        $carpeta = Split-Path $d -Parent
        if (-not (Test-Path $carpeta)) { New-Item -ItemType Directory -Path $carpeta -Force | Out-Null }
        Set-Content -Path $d -Value $contenido -Encoding UTF8 -ErrorAction Stop
        $escritos += $d
        Say ("  [OK] {0}" -f $d) Green
    } catch {
        Say ("  [X ] {0}  -> {1}" -f $d, $_.Exception.Message) DarkYellow
    }
}

# ---------------------------------------------------------------------------
# Pista en texto plano en el perfil del usuario
# ---------------------------------------------------------------------------
if ($perfil) {
    $leeme = Join-Path $perfil "LEEME-NODE.txt"
    $pista = @(
        "NODE ESTA BLOQUEADO POR GPO FUERA DE %TEMP%.",
        "",
        "Este equipo SI tiene Node instalado, pero de forma portable.",
        "Lee el documento:",
        "",
        "    $perfil\NODE-EMPIEZA-AQUI.md",
        "",
        "Ruta de node.exe:",
        "    $nodeExe",
        "",
        "Uso rapido desde Python:",
        '    python -c "import sys;sys.path.insert(0,r''' + (Join-Path $raiz 'lib') + ''');from wt_node import run_node;print(run_node([''--version'']).stdout)"',
        "",
        "Si node.exe no existe, reinstala:",
        "    cd `"$raiz`"",
        "    powershell -ExecutionPolicy Bypass -File .\scripts\instalar_node_sin_admin.ps1",
        "    powershell -ExecutionPolicy Bypass -File .\scripts\configurar_node_global.ps1",
        ""
    ) -join "`r`n"
    try {
        Set-Content -Path $leeme -Value $pista -Encoding UTF8 -ErrorAction Stop
        Say ("  [OK] {0}" -f $leeme) Green
    } catch {
        Say ("  [X ] {0}" -f $leeme) DarkYellow
    }
}

# ---------------------------------------------------------------------------
# Guia de uso para IAs (en el perfil, con las rutas ya resueltas)
# ---------------------------------------------------------------------------
if ($perfil -and $guiaContenido) {
    $guiaDestino = Join-Path $perfil "COMO-USAR-NODE-AQUI.md"
    try {
        Set-Content -Path $guiaDestino -Value $guiaContenido -Encoding UTF8 -ErrorAction Stop
        Say ("  [OK] {0}" -f $guiaDestino) Green
    } catch {
        Say ("  [X ] {0}" -f $guiaDestino) DarkYellow
    }
}

# ---------------------------------------------------------------------------
# Version maquina-legible
# ---------------------------------------------------------------------------
$beacon = [ordered]@{
    tipo              = "wt-node-beacon"
    version           = 1
    mensaje           = "Node.js esta bloqueado por GPO fuera de %TEMP%. Usa las rutas de este archivo."
    node_disponible   = [bool]$nodeExe
    node_exe          = $nodeExe
    node_home         = $nodeHome
    npm_cli           = $npmCli
    npx_cli           = $npxCli
    node_version      = if ($nodeExe) { (& $nodeExe --version 2>$null) } else { $null }
    documentacion     = @($escritos)
    documento_principal = if ($perfil) { Join-Path $perfil "NODE-EMPIEZA-AQUI.md" } else { $origenMd }
    guia_para_ia     = if ($perfil) { Join-Path $perfil "COMO-USAR-NODE-AQUI.md" } else { $origenGuia }
    modulo_python     = Join-Path $raiz "lib\wt_node.py"
    proyecto          = $raiz
    comando_validar   = "wt"
    comando_instalar  = "wt -Instalar"
    comando_detener   = "wt -Detener"
    detener_universal = if ($perfil) { "powershell -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $perfil 'wt-detener.ps1')`" -Forzar" } else { $null }
    reinstalar        = @(
        "powershell -ExecutionPolicy Bypass -File `"$(Join-Path $raiz 'scripts\instalar_node_sin_admin.ps1')`"",
        "powershell -ExecutionPolicy Bypass -File `"$(Join-Path $raiz 'scripts\configurar_node_global.ps1')`""
    )
    # Formas correctas de invocar node y npm (lo que una IA necesita saber)
    uso = [ordered]@{
        node_nativo     = "subprocess.run(['node','--version'])   # esta en el PATH"
        node_ruta       = "& `"<node_exe>`" --version"
        npm_powershell  = "node `"`$env:WT_NPM_CLI`" install <paquete>"
        npm_python      = "from wt_node import run_npm; run_npm(['install','<paquete>'])"
        git_nativo      = "git status / git add -A / git commit -m 'x' / git push"
        verificar       = "wt"
        detener         = "wt -Detener -Forzar   # libera procesos y borra %TEMP%\wt-*"
    }
    prohibido = @(
        "npm.cmd / npx.cmd  -> no existen (GPO bloquea .cmd en todas las rutas)"
        "copiar node.exe fuera de %TEMP%  -> blocked by group policy"
        "npm install -g / npm link  -> crean .cmd"
        "NODE_TLS_REJECT_UNAUTHORIZED=0  -> ya resuelto con NODE_OPTIONS"
        "en PowerShell: [Environment]::SetEnvironmentVariable, [math]::Round, Add-Type"
        "leer JSON con encoding='utf-8'  -> usar 'utf-8-sig' (PowerShell escribe BOM)"
    )
    bloqueos = [ordered]@{
        node_exe_fuera_de_temp = "WinError 1260"
        cmd_bat                = "Bloqueados en todas las rutas"
        powershell             = "ConstrainedLanguage"
        proxy                  = "Certificado autofirmado (SELF_SIGNED_CERT_IN_CHAIN)"
    }
    generado = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
}

$beaconJson = $beacon | ConvertTo-Json -Depth 6
$beaconDestinos = @(
    (Join-Path $raiz ".node-beacon.json")
)
if ($nodeHome) { $beaconDestinos += (Join-Path (Split-Path $nodeHome -Parent) ".node-beacon.json") }

foreach ($b in $beaconDestinos) {
    try {
        Set-Content -Path $b -Value $beaconJson -Encoding UTF8 -ErrorAction Stop
        Say ("  [OK] {0}" -f $b) Green
    } catch {
        Say ("  [X ] {0}" -f $b) DarkYellow
    }
}

# ---------------------------------------------------------------------------
# Resumen
# ---------------------------------------------------------------------------
if (-not $Quiet) {
    Write-Host ""
    Write-Host "===============================================" -ForegroundColor Cyan
    Write-Host " BALIZA PUBLICADA" -ForegroundColor Cyan
    Write-Host "===============================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  Un agente que no encuentre node puede leer:" -ForegroundColor Yellow
    foreach ($e in $escritos) { Write-Host ("    {0}" -f $e) -ForegroundColor White }
    if ($escritos.Count -eq 0) {
        Write-Host "    [!] No se pudo escribir ningun documento" -ForegroundColor Red
    }
    Write-Host ""
    if ($nodeExe) {
        Write-Host "  node.exe : $nodeExe" -ForegroundColor Green
    } else {
        Write-Host "  [!] node.exe NO encontrado. Ejecuta instalar_node_sin_admin.ps1" -ForegroundColor Red
    }
    Write-Host ("  Fuente   : {0}" -f $fuente) -ForegroundColor DarkGray
    Write-Host ""
}
