# ============================================================================
#  check-js.ps1 - Valida sintaxis JavaScript sin npm, sin node_modules
# ----------------------------------------------------------------------------
#  POR QUE EXISTE
#  -------------
#  Un `let x` + `const x` en el mismo ambito es un SyntaxError que rompe el
#  archivo ENTERO en el navegador, pero un validador de llaves no lo ve
#  (las llaves estan balanceadas). node --check SI lo detecta.
#
#  DOS CAPAS
#  ---------
#   Capa 1: js\*.js          <- donde esta el riesgo real (logica de negocio)
#   Capa 2: <script> en .aspx <- opcional (-IncluirAspx), se extrae a temporal
#
#  QUE DETECTA Y QUE NO
#  --------------------
#   DETECTA (sintaxis, node --check):
#     - redeclaraciones let/const/var en el mismo ambito
#     - llaves o parentesis desbalanceados
#     - template literals mal cerrados
#     - return fuera de funcion
#     - palabras reservadas mal usadas
#
#   NO DETECTA (necesita ESLint, que requiere package.json):
#     - variables no definidas (no-undef)
#     - variables declaradas y no usadas (no-unused-vars)
#     - imports rotos
#     - estilo (eso es Prettier)
#
#  USO
#  ---
#     .\check-js.ps1                        revisa js\*.js del directorio actual
#     .\check-js.ps1 -Ruta C:\proy\js      otra carpeta
#     .\check-js.ps1 -IncluirAspx          ademas extrae y valida <script> de .aspx
#     .\check-js.ps1 -Detallado            muestra el error completo de cada fallo
#
#  CODIGO DE SALIDA
#  ----------------
#     0 = todo valido
#     1 = hay errores de sintaxis
#     2 = no se encontro node o no hay archivos que revisar
#
#  Requiere node (en este equipo vive en %TEMP%; lo resuelve wt_env.ps1).
# ============================================================================

param(
    [string]$Ruta = "",
    [switch]$IncluirAspx,
    [switch]$Detallado
)

$ErrorActionPreference = "Continue"

# ---------------------------------------------------------------------------
# 0. Localizar node
# ---------------------------------------------------------------------------
function Get-NodeExe {
    $cand = @()
    if ($env:WT_NODE_HOME) { $cand += (Join-Path $env:WT_NODE_HOME "node.exe") }
    if ($env:TEMP) {
        $cand += (Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64\node.exe")
        Get-ChildItem (Join-Path $env:TEMP "wt-node26") -Directory -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending |
            ForEach-Object { $cand += (Join-Path $_.FullName "node.exe") }
    }
    $cmd = Get-Command node.exe -ErrorAction SilentlyContinue
    if ($cmd) { $cand += $cmd.Source }

    foreach ($c in $cand) {
        if ([string]::IsNullOrWhiteSpace($c)) { continue }
        if (Test-Path $c) {
            & $c --version > $null 2>&1
            if ($LASTEXITCODE -eq 0) { return $c }
        }
    }
    return $null
}

$nodeExe = Get-NodeExe
if (-not $nodeExe) {
    Write-Host "  [X] No se encontro node.exe." -ForegroundColor Red
    Write-Host "      Ejecuta:  wt" -ForegroundColor Yellow
    return 2
}

# ---------------------------------------------------------------------------
# 1. Resolver la carpeta a revisar
# ---------------------------------------------------------------------------
if ([string]::IsNullOrWhiteSpace($Ruta)) {
    $Ruta = if ($PSScriptRoot) { Split-Path -Parent $PSScriptRoot } else { (Get-Location).Path }
}
if (-not (Test-Path $Ruta)) {
    Write-Host ("  [X] No existe la ruta: " + $Ruta) -ForegroundColor Red
    return 2
}

Write-Host ""
Write-Host ("=" * 64) -ForegroundColor Cyan
Write-Host " check-js - validacion de sintaxis JavaScript" -ForegroundColor Cyan
Write-Host ("=" * 64) -ForegroundColor Cyan
Write-Host ("  node  : " + (& $nodeExe --version)) -ForegroundColor DarkGray
Write-Host ("  ruta  : " + $Ruta) -ForegroundColor DarkGray
Write-Host ""

$errores = 0
$revisados = 0

# ---------------------------------------------------------------------------
# CAPA 1 - js\*.js  (el riesgo real)
# ---------------------------------------------------------------------------
Write-Host "  CAPA 1 - archivos .js" -ForegroundColor White
Write-Host "  --------------------" -ForegroundColor DarkGray

$jsDir = Join-Path $Ruta "js"
$carpetaJs = if (Test-Path $jsDir) { $jsDir } else { $Ruta }

$archivosJs = @(Get-ChildItem $carpetaJs -Filter "*.js" -File -Recurse -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notlike "*\node_modules\*" })

if ($archivosJs.Count -eq 0) {
    Write-Host "    (no hay archivos .js)" -ForegroundColor DarkYellow
} else {
    foreach ($f in $archivosJs) {
        $revisados++
        # 2>$null + $LASTEXITCODE: sin parseo de stderr, sin RemoteException
        $salida = & $nodeExe --check $f.FullName 2>&1
        if ($LASTEXITCODE -ne 0) {
            $errores++
            Write-Host ("    XX  " + $f.Name) -ForegroundColor Red
            if ($Detallado) {
                foreach ($l in $salida) {
                    $t = [string]$l
                    # Descartar el wrapper del host, que no aporta nada
                    if ($t -like "*RemoteException*") { continue }
                    if ([string]::IsNullOrWhiteSpace($t)) { continue }
                    Write-Host ("          " + $t.Trim()) -ForegroundColor DarkGray
                }
            } else {
                # Sin -Detallado: solo la linea del SyntaxError
                $linea = $salida | Where-Object {
                    [string]$_ -match "SyntaxError|Error:" -and [string]$_ -notlike "*RemoteException*"
                } | Select-Object -First 1
                if ($linea) { Write-Host ("          " + ([string]$linea).Trim()) -ForegroundColor DarkGray }
            }
        }
    }
    if ($errores -eq 0) {
        Write-Host ("    OK  " + $archivosJs.Count + " archivo(s) sin errores de sintaxis") -ForegroundColor Green
    }
}

Write-Host ""

# ---------------------------------------------------------------------------
# CAPA 2 - <script> dentro de .aspx / .html / .htm
# ---------------------------------------------------------------------------
if ($IncluirAspx) {
    Write-Host "  CAPA 2 - JS inline en .aspx / .html" -ForegroundColor White
    Write-Host "  ----------------------------------" -ForegroundColor DarkGray

    $paginas = @(Get-ChildItem $Ruta -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -in @(".aspx", ".html", ".htm") })

    if ($paginas.Count -eq 0) {
        Write-Host "    (no hay paginas .aspx/.html)" -ForegroundColor DarkYellow
    } else {
        # Los temporales van a %TEMP%: es el unico sitio donde la GPO deja
        # ejecutar node, y asi no se ensucia el proyecto.
        $tmpDir = Join-Path $env:TEMP ("wt-checkjs-" + $PID)
        if (-not (Test-Path $tmpDir)) { New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null }

        # [regex]::Matches con [\s\S]*? es obligatorio: un patron con `.` no
        # cruza lineas, y el bloque de una pagina real tiene muchas.
        $patron = '<script[^>]*>([\s\S]*?)</script>'

        try {
            foreach ($p in $paginas) {
                $texto = Get-Content -Path $p.FullName -Raw -ErrorAction SilentlyContinue
                if ([string]::IsNullOrWhiteSpace($texto)) { continue }

                $bloques = [regex]::Matches($texto, $patron)
                $i = 0
                foreach ($b in $bloques) {
                    $i++
                    $codigo = $b.Groups[1].Value
                    if ([string]::IsNullOrWhiteSpace($codigo)) { continue }

                    $revisados++
                    $tmpJs = Join-Path $tmpDir ("{0}-{1}.js" -f $p.BaseName, $i)

                    # -Encoding UTF8 (con BOM): conserva los acentos.
                    # NO usar ASCII: convierte "nino" con virgulilla en '?' y
                    # corrompe el codigo. Verificado: 10 caracteres perdidos.
                    # El BOM no desplaza la linea del error (medido: ambos dan
                    # la misma linea), asi que no hay motivo para evitarlo.
                    Set-Content -Path $tmpJs -Value $codigo -Encoding UTF8 -ErrorAction SilentlyContinue

                    $salida = & $nodeExe --check $tmpJs 2>&1
                    if ($LASTEXITCODE -ne 0) {
                        $errores++
                        Write-Host ("    XX  " + $p.Name + "  (bloque <script> #" + $i + ")") -ForegroundColor Red
                        $linea = $salida | Where-Object {
                            [string]$_ -match "SyntaxError|Error:" -and [string]$_ -notlike "*RemoteException*"
                        } | Select-Object -First 1
                        if ($linea) { Write-Host ("          " + ([string]$linea).Trim()) -ForegroundColor DarkGray }
                    }
                }
            }

            if ($errores -eq 0) {
                Write-Host ("    OK  " + $paginas.Count + " pagina(s) sin errores en el JS inline") -ForegroundColor Green
            }
        } finally {
            Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    Write-Host ""
}

# ---------------------------------------------------------------------------
# Resultado
# ---------------------------------------------------------------------------
Write-Host ("=" * 64) -ForegroundColor Cyan
if ($errores -eq 0) {
    Write-Host (" VALIDO - " + $revisados + " archivo(s) revisado(s), 0 errores") -ForegroundColor Green
    Write-Host ("=" * 64) -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  NOTA: esto solo valida SINTAXIS." -ForegroundColor DarkGray
    Write-Host "  No detecta variables no definidas ni no usadas (eso es ESLint)." -ForegroundColor DarkGray
    Write-Host ""
    return 0
} else {
    Write-Host (" HAY " + $errores + " ERROR(ES) DE SINTAXIS en " + $revisados + " archivo(s)") -ForegroundColor Red
    Write-Host ("=" * 64) -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  Estos errores rompen el archivo ENTERO en el navegador." -ForegroundColor Yellow
    Write-Host "  No se ejecuta ni una linea, aunque las llaves esten balanceadas." -ForegroundColor Yellow
    Write-Host ""
    return 1
}
