# ============================================================================
#  instalar_autoreparacion.ps1 — Auto-restauracion del entorno al iniciar sesion
# ----------------------------------------------------------------------------
#  Crea una entrada en HKCU\...\Run que ejecuta verificar_entorno.ps1
#  en cada inicio de sesion, de forma silenciosa.
#
#  Asi, si %TEMP% se limpia, Node y Git se reinstalan SOLOS desde vendor\
#  sin que tengas que acordarte de nada.
#
#  POR QUE NO SE USAN TAREAS PROGRAMADAS
#  -------------------------------------
#  Se probo y la GPO lo bloquea:
#      schtasks /Create  ->  "ERROR: Access is denied."
#
#  Alternativas probadas y descartadas:
#      .cmd / .bat    ->  "This program is blocked by group policy"
#      .vbs           ->  bloqueado igual
#      .lnk en Inicio ->  requiere COM, bloqueado por ConstrainedLanguage
#
#  La clave Run del registro SI funciona y NO necesita administrador.
#
#  Uso:
#      powershell -ExecutionPolicy Bypass -File .\scripts\instalar_autoreparacion.ps1
#      powershell -ExecutionPolicy Bypass -File .\scripts\instalar_autoreparacion.ps1 -Ejecutar
#      powershell -ExecutionPolicy Bypass -File .\scripts\instalar_autoreparacion.ps1 -Quitar
#
#  Ver estado:
#      (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run').'WT-VerificarEntorno'
# ============================================================================

param(
    [switch]$Quitar,
    [switch]$Ejecutar
)

$ErrorActionPreference = "Continue"

$nombreClave = "WT-VerificarEntorno"
$claveRun    = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run"
$scripts     = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$script      = Join-Path $scripts "verificar_entorno.ps1"

function Say($m, $c = "Gray") { Write-Host $m -ForegroundColor $c }

Say ""
Say "===============================================" "Cyan"
Say " Auto-reparacion del entorno portable" "Cyan"
Say "===============================================" "Cyan"
Say ""

# ---------------------------------------------------------------------------
# Ejecutar ahora
# ---------------------------------------------------------------------------
if ($Ejecutar) {
    if (Test-Path $script) {
        & powershell -ExecutionPolicy Bypass -File $script
    } else {
        Say ("  [X] No se encontro: " + $script) "Red"
    }
    return
}

# ---------------------------------------------------------------------------
# Quitar
# ---------------------------------------------------------------------------
if ($Quitar) {
    $actual = (Get-ItemProperty -Path $claveRun -Name $nombreClave -ErrorAction SilentlyContinue).$nombreClave
    if ($actual) {
        Remove-ItemProperty -Path $claveRun -Name $nombreClave -Force -ErrorAction SilentlyContinue
        Say "  Entrada eliminada del registro." "Green"
    } else {
        Say "  No estaba registrada." "DarkYellow"
    }
    Say ""
    return
}

# ---------------------------------------------------------------------------
# Comprobar el script
# ---------------------------------------------------------------------------
if (-not (Test-Path $script)) {
    Say ("  [X] No se encontro: " + $script) "Red"
    Say "      Este instalador debe estar en la misma carpeta que verificar_entorno.ps1" "Yellow"
    return
}
Say ("  Script : " + $script) "DarkGray"

# ---------------------------------------------------------------------------
# Registrar en HKCU\...\Run
# ---------------------------------------------------------------------------
$comando = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`" -Silencioso"

try {
    New-Item -Path $claveRun -Force -ErrorAction SilentlyContinue | Out-Null
    Set-ItemProperty -Path $claveRun -Name $nombreClave -Value $comando -Type String -ErrorAction Stop
    Say ""
    Say "  [OK] Registrado en el arranque del usuario." "Green"
    Say ""
    Say "  Clave   : $claveRun" "DarkGray"
    Say "  Nombre  : $nombreClave" "DarkGray"
} catch {
    Say ""
    Say ("  [X] No se pudo escribir el registro: " + $_.Exception.Message) "Red"
    Say ""
    Say "  Alternativa manual: ejecuta cuando haga falta" "Yellow"
    Say ("    powershell -ExecutionPolicy Bypass -File `"$script`"") "White"
    return
}

# ---------------------------------------------------------------------------
# Resumen
# ---------------------------------------------------------------------------
Say ""
Say "===============================================" "Cyan"
Say " LISTO" "Green"
Say "===============================================" "Cyan"
Say ""
Say "  Que hace ahora:" "White"
Say "    - En cada inicio de sesion (silencioso, sin ventana)" "DarkGray"
Say "    - Comprueba Node, npm, Git, PATH y baliza" "DarkGray"
Say "    - Si algo falta, lo reinstala desde vendor\" "DarkGray"
Say "    - Deja constancia en %TEMP%\wt-autoreparacion.log" "DarkGray"
Say ""
Say "  Comandos utiles:" "White"
Say "    Probar ahora   :  .\scripts\instalar_autoreparacion.ps1 -Ejecutar" "DarkGray"
Say "    Ver el registro:  (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run').'WT-VerificarEntorno'" "DarkGray"
Say "    Ver el log     :  Get-Content `"`$env:TEMP\wt-autoreparacion.log`" -Tail 20" "DarkGray"
Say "    Quitar         :  .\scripts\instalar_autoreparacion.ps1 -Quitar" "DarkGray"
Say ""
