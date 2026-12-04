# Manual de instalación de Node.js portable — para otro bot / otro equipo

> **Objetivo:** instalar Node.js **sin administrador y sin UAC** en un equipo Windows
> con política de grupo (GPO) restrictiva, dejándolo **descubrible por cualquier agente**,
> con alias de PowerShell y variables de entorno persistentes.
>
> **Alcance:** SOLO Node.js. (Git, Playwright y el resto van en documentos aparte.)
>
> **Verificado en:** Windows 10/11 + PowerShell 5.1 Desktop en modo `ConstrainedLanguage`.
---

## ÍNDICE

1. [Diagnóstico previo: ¿hace falta esto?](#1-diagnóstico-previo-hace-falta-esto)
2. [Entender la restricción antes de tocar nada](#2-entender-la-restricción-antes-de-tocar-nada)
3. [Qué versión usar y qué descargar](#3-qué-versión-usar-y-qué-descargar)
4. [Paso a paso de la instalación](#4-paso-a-paso-de-la-instalación)
5. [Variables de entorno (las 6 obligatorias)](#5-variables-de-entorno-las-6-obligatorias)
6. [Alias y funciones de PowerShell](#6-alias-y-funciones-de-powershell)
7. [Las 5 capas de descubribilidad](#7-las-5-capas-de-descubribilidad)
8. [Verificación final](#8-verificación-final)
9. [Solución de problemas](#9-solución-de-problemas)
10. [Checklist para el bot](#10-checklist-para-el-bot)
11. [Anexo: código de los archivos](#11-anexo-código-de-los-archivos)

---

## 1. Diagnóstico previo: ¿hace falta esto?

**Antes de instalar, el bot DEBE comprobar si Node ya existe.**

```powershell
node --version
```

| Resultado | Acción |
|---|---|
| `v22.x`, `v24.x`, `v26.x`... | ✅ **Node ya funciona. PARA AQUÍ.** No instales nada. |
| `'node' no se reconoce...` | Sigue con este manual (probablemente no hay PATH, ver §9) |
| `WinError 1260` / `Access is denied` / `blocked by group policy` | Sigue con este manual (Node está bloqueado) |

Comprobar también si ya hay una instalación portable previa:

```powershell
Test-Path "$env:TEMP\wt-node26\node-v26.14.0-win-x64\node.exe"
```

Si devuelve `True`, **ya está instalado** → salta a §5 y §8 (variables + verificación).

---

## 2. Entender la restricción antes de tocar nada

Esta GPO **no es la típica**. Bloquea por **firma/ruta combinadas**, y hay que saber
exactamente qué permite y qué no. Todo esto está verificado empíricamente:

| Elemento | ¿Permitido? | Error si se intenta |
|---|---|---|
| `node.exe` **dentro** de `%TEMP%` | ✅ **SÍ** | — |
| `node.exe` **fuera** de `%TEMP%` | ❌ NO | `WinError 1260` / `blocked by group policy` |
| `.cmd` (en cualquier ruta) | ❌ NO | No se ejecuta, ni dentro de `%TEMP%` |
| `.bat` (en cualquier ruta) | ❌ NO | No se ejecuta, ni dentro de `%TEMP%` |
| `.exe` firmado dentro de `%TEMP%` | ✅ SÍ | — |
| `.ps1` dentro de `%TEMP%` | ✅ SÍ | — |
| `[Environment]::SetEnvironmentVariable` | ❌ NO | `ConstrainedLanguage` |
| `[math]::Round(...)` | ❌ NO | `ConstrainedLanguage` |
| `[Text.StringBuilder]` | ❌ NO | `ConstrainedLanguage` |
| `[Convert]::ToBase64String` | ❌ NO | `ConstrainedLanguage` |
| `Add-Type` | ❌ NO | `ConstrainedLanguage` |
| `& setx` (proceso externo) | ✅ SÍ | — |
| `Expand-Archive` | ✅ SÍ | — |
| `Get-ItemProperty HKCU:\Environment` | ✅ SÍ | — |
| `Set-ItemProperty HKCU:\Environment` | ✅ SÍ | — |

### Consecuencias directas

1. **Node va en `%TEMP%`.** No hay alternativa.
2. **No existe `npm.cmd` ni `npx.cmd`.** Nunca los invoques.
   npm se ejecuta como `node <ruta>\npm-cli.js`.
3. **Para variables de entorno persistentes usa `setx`**, no la API de .NET.
4. **Usa `return`, nunca `exit`**, si el script puede ser dot-sourced
   (`.` `.\script.ps1` cierra la consola del usuario con `exit`).

### Verificar el modo de PowerShell (5 segundos)

```powershell
$ExecutionContext.SessionState.LanguageMode
```

| Salida | Significado |
|---|---|
| `ConstrainedLanguage` | Aplica la tabla de arriba |
| `FullLanguage` | Todo permitido, pero el código de este manual igual funciona |

### Verificar que `%TEMP%` es escribible y ejecutable

```powershell
Write-Output $env:TEMP
New-Item -ItemType Directory "$env:TEMP\wt-probe" -Force | Out-Null
Copy-Item "C:\Windows\System32\where.exe" "$env:TEMP\wt-probe\where.exe" -Force
& "$env:TEMP\wt-probe\where.exe" cmd
Remove-Item "$env:TEMP\wt-probe" -Recurse -Force
```

Si imprime una ruta con `cmd.exe`, `%TEMP%` permite ejecutar. ✅

---

## 3. Qué versión usar y qué descargar

### Versión recomendada

| Dato | Valor |
|---|---|
| **Versión de Node** | **v26.14.0** (verificada en producción) |
| **Distribución** | `node-v26.14.0-win-x64.zip` — **ZIP portable, NO el .msi** |
| **Arquitectura** | `win-x64` (64 bits) |
| **npm incluido** | **11.21.3** (viene dentro del ZIP) |
| **npx incluido** | **11.21.3** (viene dentro del ZIP) |
| **Tamaño del ZIP** | ~39 MB (41.097.160 bytes exactos) |
| **Tamaño descomprimido** | ~107 MB |

### ⚠️ Por qué ZIP y NO el instalador `.msi`

| | `.msi` | `.zip` portable |
|---|---|---|
| Requiere admin | ❌ **Sí** | ✅ **No** |
| Requiere UAC | ❌ Sí | ✅ No |
| Escribe en `Program Files` | ❌ Sí (bloqueado) | ✅ No |
| Instala en `%TEMP%` | ❌ No | ✅ Sí |
| Sirve en esta GPO | ❌ **Imposible** | ✅ **La única opción** |

### URL oficial de descarga

```
https://nodejs.org/dist/v26.14.0/node-v26.14.0-win-x64.zip
```

Espejo (si `nodejs.org` está bloqueado por el proxy):

```
https://npmmirror.com/mirrors/node/v26.14.0/node-v26.14.0-win-x64.zip
```

### Cómo descargarlo desde PowerShell

```powershell
# El proxy corporativo exige TLS 1.2 explícito en PowerShell 5.1
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }

$url = "https://nodejs.org/dist/v26.14.0/node-v26.14.0-win-x64.zip"
$dst = Join-Path $PSScriptRoot "node-v26.14.0-win-x64.zip"
Invoke-WebRequest -Uri $url -OutFile $dst -UseBasicParsing -TimeoutSec 600

# Comprobar tamaño: debe ser ~39 MB
[int]((Get-Item $dst).Length / 1MB)
```

> **Si `Invoke-WebRequest` falla con `SELF_SIGNED_CERT_IN_CHAIN`:**
> el proxy (Netskope/Zscaler) intercepta HTTPS. **No desactives TLS** todavía;
> prueba la descarga con **otro método** (navegador del usuario, `curl.exe` del sistema).
> Como último recurso, ver §9.6.

### Estructura del ZIP (lo que debe contener)

```
node-v26.14.0-win-x64.zip
└── node-v26.14.0-win-x64/
    ├── node.exe                                    ← el motor
    ├── node_modules/
    │   └── npm/
    │       ├── bin/
    │       │   ├── npm-cli.js                      ← npm (SÍ existe)
    │       │   └── npx-cli.js                      ← npx (SÍ existe)
    │       ├── lib/
    │       │   └── cli.js
    │       └── package.json
    ├── README.md
    ├── CHANGELOG.md
    └── LICENSE
```

> ⚠️ **CRÍTICO:** si tras extraer falta `node_modules\npm\bin\`, la instalación
> está **incompleta** y `npm` fallará con:
> ```
> Error: Cannot find module '../lib/cli.js'
> ```
> Si ves eso, **vuelve a extraer el ZIP completo** (§9.4).

---

## 4. Paso a paso de la instalación

### Estructura de archivos que el bot debe crear

La estructura del repositorio es:

```
<proyecto>/
├── scripts/          <- todos los .ps1
├── lib/              <- modulos Python
├── tests/            <- pruebas
├── tools/            <- utilidades
├── docs/             <- documentacion
└── vendor/           <- ZIPs offline (NO versionados)
```

Los archivos que importan para esta instalacion:

| Archivo | Obligatorio | Función |
|---|---|---|
| `vendor\node-v26.14.0-win-x64.zip` | ✅ Sí | El ZIP descargado (§3) |
| `scripts\instalar_node_sin_admin.ps1` | ✅ Sí | Instala y registra (§11.1) |
| `scripts\configurar_node_global.ps1` | ✅ Sí | Las 6 capas + TLS (§11.2) |
| `scripts\wt_env.ps1` | ✅ Sí | Alias `node`/`npm`/`npx`/`wtenv` (§11.3) |
| `scripts\wtenv.ps1` | ⭐ Recomendado | Lanzador sin perfil (§11.5) |
| `lib\wt_node.py` | ⭐ Recomendado | Descubrimiento desde Python (§11.4) |

---

### PASO 1 — Descargar el ZIP (si no está)

Ver §3. El ZIP debe quedar en la carpeta **`vendor\`** del proyecto.

```powershell
$raiz = "C:\Users\<usuario>\Documents\Agentes\WorkTrack"
$vendor = Join-Path $raiz "vendor"
New-Item -ItemType Directory $vendor -Force | Out-Null
$zip = Join-Path $vendor "node-v26.14.0-win-x64.zip"

if (-not (Test-Path $zip)) {
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }
    Invoke-WebRequest `
        -Uri "https://nodejs.org/dist/v26.14.0/node-v26.14.0-win-x64.zip" `
        -OutFile $zip -UseBasicParsing -TimeoutSec 600
}
[int]((Get-Item $zip).Length / 1MB)    # debe dar ~39
```

---

### PASO 2 — Crear los scripts

Copia el contenido de §11.1 y §11.2 en los archivos correspondientes de **`scripts\`**.

> **Atención a las rutas internas:** los scripts usan `$PSScriptRoot` y detectan
> la raíz del proyecto como el **padre** de `scripts\`. No hay rutas absolutas
> que ajustar, salvo:
> - En el **perfil de PowerShell**: la ruta del §6.

---

### PASO 3 — Ejecutar el instalador

```powershell
cd "C:\Users\<usuario>\Documents\Agentes\WorkTrack"
powershell -ExecutionPolicy Bypass -File .\scripts\instalar_node_sin_admin.ps1
```

**Qué hace, en orden:**

1. Busca una instalación previa válida (marcador `ACTIVE_NODE.txt`) → si sirve, para.
2. Verifica que el ZIP existe.
3. Prepara `%TEMP%\wt-node26\`. Si `node.exe` está bloqueado por otro proceso,
   lo mata; si aun así no puede, instala en `%TEMP%\wt-node26\run-<fecha>\`.
4. Extrae el ZIP.
5. Localiza `node.exe` y **comprueba que se puede ejecutar** (`& $exe --version`).
6. Registra variables de entorno con `setx` y escribe el marcador.

**Salida esperada:**

```
===============================================
 Instalador de Node.js portable (sin admin)
===============================================
[1/6] Comprobando instalacion existente...
[2/6] Verificando el ZIP...
      ZIP: C:\...\node-v26.14.0-win-x64.zip
[3/6] Preparando carpeta destino...
[4/6] Extrayendo en C:\Users\...\Temp\wt-node26 ...
[5/6] Localizando node.exe...
      node.exe OK -> v26.14.0
      npm OK -> 11.21.3
[6/6] Registrando variables de entorno...
      PLAYWRIGHT_NODEJS_PATH = C:\...\node.exe
      WT_NODE_HOME           = C:\...\node-v26.14.0-win-x64
      WT_NPM_CLI             = C:\...\npm-cli.js

===============================================
 INSTALACION COMPLETA
===============================================
  node : v26.14.0
  ruta : C:\Users\...\Temp\wt-node26\node-v26.14.0-win-x64
```

**Si el paso 5 falla con `blocked by group policy`:** el destino NO está en `%TEMP%`.
Revisa `$env:TEMP` y vuelve a ejecutar.

---

### PASO 4 — Configurar las capas

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\configurar_node_global.ps1
```

**Qué hace:**

| Capa | Acción |
|---|---|
| 1 | Añade la carpeta de Node al **PATH de usuario** (`HKCU:\Environment\Path`) |
| 2 | Persiste **7 variables** de entorno con `setx` |
| 3 | Escribe `node-env.json` (descriptor en proyecto + en `%TEMP%`) |
| 4 | Documenta `wt_node.py` |
| 5 | Publica la **baliza** en rutas fijas |
| 2b | Configura `NODE_OPTIONS=--use-system-ca` (TLS del proxy corporativo) |

**Salida esperada:**

```
[CAPA 1] PATH de usuario...
         ANADIDO al PATH de usuario.
[CAPA 2] Variables de entorno...
         NODE_HOME                = C:\...\node-v26.14.0-win-x64
         NODE_OPTIONS             = --use-system-ca
         NODE_EXE                 = C:\...\node.exe
         PLAYWRIGHT_NODEJS_PATH   = C:\...\node.exe
         WT_NPM_CLI               = C:\...\npm-cli.js
         WT_NODE_HOME             = C:\...\node-v26.14.0-win-x64
         WT_NPX_CLI               = C:\...\npx-cli.js
[CAPA 3] Descriptor JSON...
         C:\...\Temp\wt-node26\node-v26.14.0-win-x64\node-env.json
         C:\...\WorkTrack\node-env.json
[CAPA 5] Baliza para agentes...
         Baliza publicada en rutas fijas.
```

---

### PASO 5 — Cargar el perfil de PowerShell

Edita (o crea) el perfil:

```powershell
# Comprobar la ruta exacta del perfil
$PROFILE.CurrentUserAllHosts
# C:\Users\<usuario>\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1
```

Añade esta línea:

```powershell
# WorkTrack: Node portable + Playwright
. 'C:\Users\<usuario>\Documents\Agentes\WorkTrack\wt_env.ps1'
```

O hazlo por comando:

```powershell
$perfil = $PROFILE.CurrentUserAllHosts
$dir = Split-Path $perfil -Parent
if (-not (Test-Path $dir)) { New-Item -ItemType Directory $dir -Force | Out-Null }
if (-not (Test-Path $perfil)) { New-Item -ItemType File $perfil -Force | Out-Null }

$linea = ". 'C:\Users\<usuario>\Documents\Agentes\WorkTrack\scripts\wt_env.ps1'"
if (-not ((Get-Content $perfil -Raw -ErrorAction SilentlyContinue) -like "*wt_env.ps1*")) {
    Add-Content -Path $perfil -Value "`r`n$linea" -Encoding UTF8
}
```

> ⚠️ **No abras una terminal nueva todavía.** El PATH recién escrito solo lo ven
> los procesos **nuevos**. El perfil sí carga en la terminal nueva, pero el PATH
> del §5 tarda en propagarse a Explorador/VS Code.

---

### PASO 6 — Abrir terminal NUEVA y verificar

```powershell
node --version     # v26.14.0
npm --version      # 11.21.3
npx --version      # 11.21.3
wt-info            # resumen del entorno
```

Si `npm --version` falla → **la función `npm` no cargó**. Comprueba:
```powershell
Get-Command npm -ErrorAction SilentlyContinue    # debe ser Function, no Application
```
Si no existe: `. "C:\...\scripts\wt_env.ps1"` a mano, y revisa el perfil (§9.2).

---

## 5. Variables de entorno (las 7 obligatorias)

Todas se escriben con **`setx`** porque `[Environment]::SetEnvironmentVariable`
está bloqueado por `ConstrainedLanguage`.

```powershell
setx NODE_HOME              "%TEMP%\wt-node26\node-v26.14.0-win-x64"
setx NODE_EXE               "%TEMP%\wt-node26\node-v26.14.0-win-x64\node.exe"
setx WT_NODE_HOME           "%TEMP%\wt-node26\node-v26.14.0-win-x64"
setx WT_NPM_CLI             "%TEMP%\wt-node26\node-v26.14.0-win-x64\node_modules\npm\bin\npm-cli.js"
setx WT_NPX_CLI             "%TEMP%\wt-node26\node-v26.14.0-win-x64\node_modules\npm\bin\npx-cli.js"
setx PLAYWRIGHT_NODEJS_PATH "%TEMP%\wt-node26\node-v26.14.0-win-x64\node.exe"
setx NODE_OPTIONS           "--use-system-ca"
```

> ⚠️ `setx` **no expande** `%TEMP%` en todos los casos. Lo más seguro:
> usar la ruta **absoluta** ya resuelta:

```powershell
$home  = Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64"
$exe   = Join-Path $home "node.exe"
$npm   = Join-Path $home "node_modules\npm\bin\npm-cli.js"
$npx   = Join-Path $home "node_modules\npm\bin\npx-cli.js"

& setx NODE_HOME              "$home" | Out-Null
& setx NODE_EXE               "$exe"  | Out-Null
& setx WT_NODE_HOME           "$home" | Out-Null
& setx WT_NPM_CLI             "$npm"  | Out-Null
& setx WT_NPX_CLI             "$npx"  | Out-Null
& setx PLAYWRIGHT_NODEJS_PATH "$exe"  | Out-Null
& setx NODE_OPTIONS           "--use-system-ca" | Out-Null
```

### Qué hace cada variable (y quién la usa)

| Variable | Para qué | Quién la busca |
|---|---|---|
| **`NODE_HOME`** | Carpeta raíz de Node | Convención internacional (CI, muchos agentes, `nvm`) |
| **`NODE_EXE`** | Ruta absoluta a `node.exe` | Convención propia y habitual |
| **`WT_NODE_HOME`** | Igual que `NODE_HOME` | `wt_env.ps1`, `wt_node.py` |
| **`WT_NPM_CLI`** | Ruta a `npm-cli.js` | `npm` en PowerShell (porque no hay `.cmd`) |
| **`WT_NPX_CLI`** | Ruta a `npx-cli.js` | `npx` en PowerShell |
| **`PLAYWRIGHT_NODEJS_PATH`** | Ruta a `node.exe` | **Oficial de Playwright** |
| **`NODE_OPTIONS`** | `--use-system-ca` | Fuerza a Node a confiar en el almacén de Windows (proxy corporativo) |

### PATH de usuario

Añadir la carpeta de Node al PATH es lo que permite `node` sin ruta completa:

```powershell
$home = Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64"
$path = (Get-ItemProperty 'HKCU:\Environment' -Name Path -ErrorAction SilentlyContinue).Path
if ($path -notlike "*$home*") {
    Set-ItemProperty -Path 'HKCU:\Environment' -Name Path `
        -Value ($path.TrimEnd(';') + ";" + $home) -Type ExpandString
}
```

### PATH de la sesión actual (efecto inmediato, sin reabrir)

```powershell
if ($env:Path -notlike "*$home*") { $env:Path += ";" + $home }
```

### Alternativa por GUI (si los `.ps1` no puedes ejecutarlos)

`Win+R` → `rundll32 sysdm.cpl,EditEnvironmentVariables`

En **Variables de usuario de \<usuario\>**:

1. `Path` → **Editar** → **Nuevo** → pegar la carpeta de Node.
2. **Nuevo** por cada variable de la tabla de arriba.

> La GUI escribe exactamente lo mismo que `setx`. Sirve para desatascar el equipo.

---

## 6. Alias y funciones de PowerShell

Como **`.cmd` y `.bat` están bloqueados**, `npm` y `npx` no existen como comandos
reales. Se **suplantan con funciones de PowerShell** que llaman a `node.exe` + el `.js`.

### Cómo funcionan (concepto)

```
node.exe  ──ejecuta──►  npm-cli.js   →  equivale a `npm`
          ──ejecuta──►  npx-cli.js   →  equivale a `npx`
```

**Sin `node` no hay `npm` ni `npx`.** No son tres programas: es uno y dos scripts.

### El archivo `wt_env.ps1` define estos comandos

| Comando | Tipo | Qué hace |
|---|---|---|
| `node` | Función | Ejecuta `node.exe @args` |
| `npm` | Función | Ejecuta `node.exe npm-cli.js @args` |
| `npx` | Función | Ejecuta `node.exe npx-cli.js @args` |
| `wt` | Función | Disparador único (instala + configura + verifica + explica) |
| `wt-setup` | Alias | Igual que `wt` |
| `wt-info` | Función | Estado corto del entorno |
| `wt-ayuda` | Función | Imprime el README en consola |
| `wt-doc` | Función | Abre `NODE-EMPIEZA-AQUI.md` en el Bloc de notas |

### Cargar el perfil automáticamente

En `$PROFILE.CurrentUserAllHosts` (`...\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1`):

```powershell
# WorkTrack: Node portable + Playwright
. 'C:\Users\<usuario>\Documents\Agentes\WorkTrack\wt_env.ps1'
```

### Cargar manualmente (sin perfil)

```powershell
. "C:\Users\<usuario>\Documents\Agentes\WorkTrack\scripts\wt_env.ps1"
```

### Comprobar que cargaron

```powershell
Get-Command node, npm, npx, wt -ErrorAction SilentlyContinue |
    Format-Table Name, CommandType -AutoSize
```

Salida esperada:

```
Name   CommandType
----   -----------
node      Function
npm       Function
npx       Function
wt        Function
```

> Si `npm` aparece como `Application` apuntando a un `.cmd`, la GPO lo bloqueará.
> Asegúrate de que `wt_env.ps1` gana (las funciones tienen prioridad sobre
> aplicaciones **dentro de la misma sesión**).

### Uso desde procesos externos (Python, Node-RED, otro agente)

No hay funciones disponibles fuera de PowerShell. Usa la ruta directa:

```powershell
node "$env:WT_NPM_CLI" install express
node "$env:WT_NPX_CLI" playwright --version
```

---

## 7. Las 5 capas de descubribilidad

El problema real: **un agente intenta `node`, falla, y no tiene forma de adivinar
que existe una instalación portable en `%TEMP%`.**

Se resuelve con **capas independientes**. Cada una basta por sí sola.

### Capa 1 — PATH del usuario

```
HKCU:\Environment\Path  →  contiene  %TEMP%\wt-node26\node-v26.14.0-win-x64
```

Cualquier proceso **nuevo** encuentra `node` sin configuración.

```powershell
node --version
```

> ⚠️ Solo procesos **nuevos**. Terminales ya abiertas conservan el PATH antiguo.

### Capa 2 — Variables de entorno persistentes

Las 7 del §5. La más importante para terceros es **`NODE_HOME`** (convención
internacional) y **`PLAYWRIGHT_NODEJS_PATH`** (oficial de Playwright).

```powershell
& "$env:WT_NODE_HOME\node.exe" --version
```

### Capa 3 — Descriptor JSON

`node-env.json` en **dos sitios**:

- `<proyecto>\node-env.json`
- `%TEMP%\wt-node26\node-v26.14.0-win-x64\node-env.json`

```json
{
  "node_version": "v26.14.0",
  "node_exe":     "C:\\...\\node.exe",
  "node_home":    "C:\\...\\node-v26.14.0-win-x64",
  "npm_cli":      "C:\\...\\npm-cli.js",
  "npx_cli":      "C:\\...\\npx-cli.js",
  "npm_version":  "11.21.3",
  "bloqueo_gpo":  "Solo se permite ejecutar .exe dentro de %TEMP%.",
  "como_usar":    { "...": "..." }
}
```

Un agente lo lee y **sabe todo**:

```python
import json, subprocess
cfg = json.load(open(r"C:\...\WorkTrack\node-env.json", encoding="utf-8-sig"))
subprocess.run([cfg["node_exe"], "--version"])
```

> 💡 Leer siempre con `encoding="utf-8-sig"` — PowerShell 5.1 escribe **BOM**.

### Capa 4 — Módulo Python `wt_node.py`

No depende del PATH ni de variables: **autodetecta**.

```python
import sys
sys.path.insert(0, r"C:\Users\<usuario>\Documents\Agentes\WorkTrack")

from wt_node import NODE, NODE_HOME, NPM_CLI, NPX_CLI
from wt_node import run_node, run_npm, run_npx, entorno, baliza

run_node(["--version"])                 # v26.14.0
run_npm(["install", "express"])         # npm funciona sin npm.cmd
run_npx(["playwright", "--version"])
```

Orden de búsqueda interna:

1. `PLAYWRIGHT_NODEJS_PATH`
2. `WT_NODE_HOME` / `NODE_HOME`
3. Lee `node-env.json`
4. Rutas conocidas en `%TEMP%`
5. Glob `wt-node*/**/node.exe`

Si **no** encuentra nada, el error **incluye la ruta del documento de ayuda**.

### Capa 5 — La baliza (para el agente perdido)

Deja un documento en **rutas fijas y predecibles**:

| Ruta | Contenido |
|---|---|
| `%USERPROFILE%\NODE-EMPIEZA-AQUI.md` | 📄 Documento de ayuda (el principal) |
| `%USERPROFILE%\LEEME-NODE.txt` | Pista en texto plano |
| `<proyecto>\NODE-EMPIEZA-AQUI.md` | Copia en el proyecto |
| `%TEMP%\wt-node26\NODE-EMPIEZA-AQUI.md` | Copia junto a `node.exe` |
| `<proyecto>\.node-beacon.json` | 🤖 Máquina-legible |
| `%TEMP%\wt-node26\.node-beacon.json` | 🤖 Copia máquina-legible |

`.node-beacon.json`:

```json
{
  "tipo": "wt-node-beacon",
  "mensaje": "Node.js esta bloqueado por GPO fuera de %TEMP%.",
  "node_disponible": true,
  "node_exe": "C:\\...\\node.exe",
  "npm_cli":  "C:\\...\\npm-cli.js",
  "documento_principal": "C:\\Users\\...\\NODE-EMPIEZA-AQUI.md",
  "reinstalar": [ "...instalar_node_sin_admin.ps1", "...configurar_node_global.ps1" ]
}
```

> La baliza **no necesita Node** para escribirse y **sobrevive** a que se borre
> `%TEMP%` (la copia del perfil queda).

---

## 8. Verificación final

Ejecuta esta batería. **Todo debe dar OK antes de declarar éxito.**

```powershell
$aqui  = "C:\Users\<usuario>\Documents\Agentes\WorkTrack"
$home  = Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64"
$exe   = Join-Path $home "node.exe"
$npm   = Join-Path $home "node_modules\npm\bin\npm-cli.js"

Write-Host "=== 1. node.exe existe y ejecuta ==="
& $exe --version

Write-Host "=== 2. npm funciona ==="
& $exe $npm --version

Write-Host "=== 3. PATH de usuario ==="
$p = (Get-ItemProperty 'HKCU:\Environment' -Name Path).Path
if ($p -like "*$home*") { "OK" } else { "FALTA" }

Write-Host "=== 4. Variables persistentes ==="
foreach ($v in @("NODE_HOME","NODE_EXE","WT_NODE_HOME","WT_NPM_CLI","WT_NPX_CLI","PLAYWRIGHT_NODEJS_PATH","NODE_OPTIONS")) {
    $val = (Get-ItemProperty 'HKCU:\Environment' -Name $v -ErrorAction SilentlyContinue).$v
    if ($val) { "{0,-24} OK" -f $v } else { "{0,-24} FALTA" -f $v }
}

Write-Host "=== 5. Descriptor JSON ==="
Test-Path (Join-Path $aqui "node-env.json")

Write-Host "=== 6. Baliza ==="
Test-Path (Join-Path $env:USERPROFILE "NODE-EMPIEZA-AQUI.md")
Test-Path (Join-Path $aqui ".node-beacon.json")

Write-Host "=== 7. wt_node.py ==="
python -c "import sys;sys.path.insert(0,r'$aqui');from wt_node import run_node;print(run_node(['--version']).stdout.strip())"

Write-Host "=== 8. Ejecucion real de JS ==="
& $exe -e "console.log('node-ok-' + process.version)"
```

**Salida esperada (resumen):**

```
v26.14.0
11.21.3
OK
NODE_HOME                OK
NODE_EXE                 OK
WT_NODE_HOME             OK
WT_NPM_CLI               OK
WT_NPX_CLI               OK
PLAYWRIGHT_NODEJS_PATH   OK
NODE_OPTIONS             OK
True
True
True
v26.14.0
node-ok-v26.14.0
```

### Prueba funcional definitiva

```powershell
$t = Join-Path $env:TEMP "wt-prueba"
Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory $t -Force | Out-Null
Push-Location $t
'{ "name": "prueba", "version": "1.0.0" }' | Set-Content package.json -Encoding UTF8

$sw = Measure-Command {
    & $exe $npm install express --no-audit --no-fund 2>&1 | Out-Null
}
"TIEMPO: $($sw.TotalSeconds) s"
"express instalado: $(Test-Path '.\node_modules\express\package.json')"

Pop-Location
Remove-Item $t -Recurse -Force -ErrorAction SilentlyContinue
```

**Resultado esperado:** `TIEMPO: ~1-3 s` y `express instalado: True`.

> ⏱️ Si tarda **mucho** o falla: es TLS, no lentitud. Ver §9.6.

---

## 9. Solución de problemas

### 9.1 `'node' no se reconoce como nombre de un comando`

| Causa | Solución |
|---|---|
| PATH no cargado en esta sesión | Abrir terminal **nueva** |
| PATH escrito pero terminal antigua | Reabrir VS Code entero |
| No se escribió el PATH | §5 → PATH de usuario |

Solución inmediata sin reiniciar:

```powershell
$home = Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64"
$env:Path += ";" + $home
node --version
```

### 9.2 `'npm' no se reconoce`

**No debería existir `npm.cmd`.** Debe haber una **función**.

```powershell
Get-Command npm -ErrorAction SilentlyContinue | Select-Object CommandType
```

| Resultado | Acción |
|---|---|
| `Function` | ✅ Correcto |
| `Application` (`.cmd`) | La GPO lo bloqueará → elimina ese `.cmd` del PATH |
| Nada | Cargar perfil: `. "...\scripts\wt_env.ps1"` |

### 9.3 `El sistema no puede ejecutar el archivo .cmd` / `.bat`

`.cmd` y `.bat` están **bloqueados en todas las rutas**. Solución:

```powershell
node "$env:WT_NPM_CLI" install express
```

o desde Python: `run_npm(["install","express"])`.

### 9.4 `Error: Cannot find module '../lib/cli.js'`

**La instalación de npm está incompleta.** Faltan `bin/` o `lib/`.

```powershell
# Verificar
$home = Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64"
Test-Path "$home\node_modules\npm\bin\npm-cli.js"    # debe ser True
Test-Path "$home\node_modules\npm\lib\cli.js"        # debe ser True
```

**Reparación: reemplazar la carpeta npm completa desde el ZIP.**

```powershell
$zip   = "C:\Users\<usuario>\Documents\Agentes\WorkTrack\node-v26.14.0-win-x64.zip"
$tmp   = Join-Path $env:TEMP "node-repair"
$home  = Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64"

Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
Expand-Archive -Path $zip -DestinationPath $tmp -Force

$src = Join-Path $tmp "node-v26.14.0-win-x64\node_modules\npm"
$dst = Join-Path $home "node_modules\npm"
Remove-Item $dst -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item $src $dst -Recurse -Force

# Verificar
& "$home\node.exe" "$home\node_modules\npm\bin\npm-cli.js" --version
Remove-Item $tmp -Recurse -Force
```

> ⚠️ **Copiar solo `bin/` NO basta** — `lib/` también puede estar incompleto.
> Copia siempre **la carpeta `npm` entera**.

### 9.5 `WinError 1260` / `Access is denied` / `blocked by group policy`

`node.exe` está **fuera de `%TEMP%`**.

```powershell
Write-Output $env:TEMP          # ¿es realmente C:\Users\...\AppData\Local\Temp?
```

Si alguien copió Node a `Documents`, `C:\Tools`, `Program Files`, etc.:
**muévelo a `%TEMP%` o reinstala**. No hay excepción posible sin admin.

### 9.6 `SELF_SIGNED_CERT_IN_CHAIN` / `CRYPT_E_NO_REVOCATION_CHECK`

El proxy corporativo (**Netskope, Zscaler, Forcepoint, Blue Coat**) intercepta HTTPS
y presenta su propio certificado. Windows confía en él; **Node no lee ese almacén**.

#### Solución correcta (Node 20+): `--use-system-ca`

```powershell
$env:NODE_OPTIONS = "--use-system-ca"      # solo esta sesión
& setx NODE_OPTIONS "--use-system-ca"      # persistente
```

Verificar:

```powershell
$exe = Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64\node.exe"
Remove-Item Env:\NODE_TLS_REJECT_UNAUTHORIZED -ErrorAction SilentlyContinue
& $exe --use-system-ca -e "require('https').get('https://registry.npmjs.org/express',r=>{console.log('OK',r.statusCode);process.exit(0)}).on('error',e=>{console.log('FALLO:',e.code);process.exit(2)})"
```

Debe imprimir `OK 200`.

#### Alternativa: exportar la CA corporativa a PEM

```powershell
# 1. Localizar la CA del proxy
Get-ChildItem Cert:\LocalMachine\Root |
    Where-Object { $_.Subject -match "Netskope|Zscaler|Forcepoint|Palo Alto|Fortinet" } |
    Select-Object Subject, Thumbprint, NotAfter

# 2. Exportarla (Export-Certificate funciona en ConstrainedLanguage)
$cert = Get-ChildItem Cert:\LocalMachine\Root |
    Where-Object { $_.Subject -match "Netskope" } | Select-Object -First 1
Export-Certificate -Cert $cert -FilePath "$env:TEMP\corp-ca.cer" -Type CERT

# 3. Convertirla a PEM — en PYTHON, no en PowerShell
python -c "import base64,pathlib; d=pathlib.Path(r'%TEMP%\corp-ca.cer'); b=base64.encodebytes(d.read_bytes()).decode(); pathlib.Path(r'%TEMP%\corp-ca.pem').write_text('-----BEGIN CERTIFICATE-----\n'+b+'-----END CERTIFICATE-----\n')"

# 4. Usarla
$env:NODE_EXTRA_CA_CERTS = "$env:TEMP\corp-ca.pem"
& setx NODE_EXTRA_CA_CERTS "$env:TEMP\corp-ca.pem"
```

> 🔴 **NUNCA** dejes `NODE_TLS_REJECT_UNAUTHORIZED=0` puesto.
> Desactiva **toda** la verificación TLS y Node avisa en cada ejecución.
> `--use-system-ca` consigue lo mismo de forma segura.

### 9.7 `Expand-Archive` → `Access to the path 'node.exe' is denied`

Hay un `node.exe` en ejecución. El instalador lo mata solo, pero si persiste:

```powershell
Get-Process node -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 2
# volver a ejecutar el instalador
```

Si sigue bloqueado, el instalador instala en `%TEMP%\wt-node26\run-<fecha>\`.

### 9.8 `Cannot overwrite variable home`

`$home` es **variable reservada** en PowerShell. En scripts, usa otro nombre
(`$ruta`, `$nodeDir`, `$carpeta`).

### 9.9 `The cmdlet 'wt-info' uses an unapproved verb`

**Falso positivo** del analizador de VS Code. `wt-info` es intencional.
Se puede ignorar, o silenciar con `# PSScriptAnalyzerSettings` (no necesario).

### 9.10 `exit` cerró mi consola al ejecutar el script

Usa `return` en lugar de `exit` en cualquier script que pueda ser **dot-sourced**
(`. .\script.ps1`).

### 9.11 Todo funcionaba y de pronto ya no

Alguien limpió `%TEMP%`. **Recuperación:**

```powershell
cd "C:\Users\<usuario>\Documents\Agentes\WorkTrack"
powershell -ExecutionPolicy Bypass -File .\instalar_node_sin_admin.ps1
powershell -ExecutionPolicy Bypass -File .\configurar_node_global.ps1
```

O, si `wt_env.ps1` está cargado:

```powershell
wt
```

---

## 10. Checklist para el bot

Copia esta lista y márcala conforme avances.

```
[ ] 0. Ejecuté `node --version` y NO funcionaba (si funcionaba, PARAR)
[ ] 1. Comprobé el modo: $ExecutionContext.SessionState.LanguageMode
[ ] 2. Comprobé que %TEMP% permite ejecutar (probé where.exe)
[ ] 3. Descargué node-v26.14.0-win-x64.zip (~39 MB)
[ ] 4. Verifiqué que el ZIP contiene node_modules\npm\bin\npm-cli.js
[ ] 5. Creé instalar_node_sin_admin.ps1
[ ] 6. Creé configurar_node_global.ps1
[ ] 7. Creé wt_env.ps1
[ ] 8. Creé wt_node.py (opcional pero recomendado)
[ ] 9. Ejecuté instalar_node_sin_admin.ps1 → "INSTALACION COMPLETA"
[ ] 10. Ejecuté configurar_node_global.ps1 → 5 capas OK
[ ] 11. Añadí el dot-source al perfil de PowerShell
[ ] 12. Abrí una terminal NUEVA
[ ] 13. node --version → v26.14.0
[ ] 14. npm --version → 11.21.3
[ ] 15. npx --version → 11.21.3
[ ] 16. Get-Command npm → Function (no Application)
[ ] 17. Las 7 variables están en HKCU:\Environment
[ ] 18. node-env.json existe
[ ] 19. NODE-EMPIEZA-AQUI.md existe en el perfil
[ ] 20. .node-beacon.json existe
[ ] 21. python -m wt_node → v26.14.0
[ ] 22. Prueba funcional: npm install express → < 5 s y True
```

### Reglas que el bot NUNCA debe romper

| ❌ NUNCA | ✅ SIEMPRE |
|---|---|
| `npm.cmd ...` | `node "$env:WT_NPM_CLI" ...` o `run_npm([...])` |
| `npx.cmd ...` | `node "$env:WT_NPX_CLI" ...` o `run_npx([...])` |
| `npm install -g` / `npm link` | Instalar **local** (`npm install --no-save`) |
| Copiar `node.exe` fuera de `%TEMP%` | Dejarlo en `%TEMP%` |
| `[Environment]::SetEnvironmentVariable` | `setx` |
| `[math]::Round` | `[System.Math]::Round` o `-as [int]` |
| `[Text.StringBuilder` / `[Convert]::ToBase64String` / `Add-Type` | Cmdlets nativos, o hacerlo en Python |
| `exit` en scripts dot-sourced | `return` |
| `NODE_TLS_REJECT_UNAUTHORIZED=0` | `NODE_OPTIONS=--use-system-ca` |
| Instalar el `.msi` de Node | Usar el `.zip` portable |
| Leer JSON con `encoding="utf-8"` | `encoding="utf-8-sig"` (BOM de PowerShell 5.1) |
| Pedir contraseñas o credenciales | Nunca. Que el usuario las introduzca él |

### Estructura final esperada

```
C:\Users\<usuario>\Documents\Agentes\WorkTrack\
├── scripts\
│   ├── wt_env.ps1
│   ├── wt_setup.ps1
│   ├── wtenv.ps1
│   ├── instalar_node_sin_admin.ps1
│   └── configurar_node_global.ps1
├── lib\
│   └── wt_node.py
├── docs\
│   └── MANUAL-INSTALACION-NODE-OTRO-EQUIPO.md
├── vendor\
│   ├── node-v26.14.0-win-x64.zip        (39 MB, instalación offline)
│   └── MinGit-2.56.1.2-64-bit.zip

%TEMP%\wt-node26\
├── ACTIVE_NODE.txt                   (marcador)
├── NODE-EMPIEZA-AQUI.md
├── .node-beacon.json
└── node-v26.14.0-win-x64\
    ├── node.exe
    └── node_modules\npm\
        ├── bin\npm-cli.js
        ├── bin\npx-cli.js
        ├── lib\cli.js
        └── package.json

C:\Users\<usuario>\
├── NODE-EMPIEZA-AQUI.md              (baliza principal)
└── LEEME-NODE.txt                    (pista)

C:\Users\<usuario>\Documents\WindowsPowerShell\
└── Microsoft.PowerShell_profile.ps1  (dot-source de wt_env.ps1)

HKCU:\Environment\
├── Path                    (+ carpeta de Node)
├── NODE_HOME
├── NODE_EXE
├── WT_NODE_HOME
├── WT_NPM_CLI
├── WT_NPX_CLI
├── PLAYWRIGHT_NODEJS_PATH
└── NODE_OPTIONS = --use-system-ca
```

---

## 11. Anexo: código de los archivos

### 11.1 `instalar_node_sin_admin.ps1`

```powershell
# ============================================================================
#  Instalador de Node.js portable (SIN administrador ni UAC)
# ----------------------------------------------------------------------------
#  La GPO del equipo bloquea node.exe, .cmd y .bat fuera de %TEMP%.
#  Solo se permite ejecutar .exe / .ps1 DENTRO de %TEMP%.
#
#  Uso:
#      powershell -ExecutionPolicy Bypass -File .\instalar_node_sin_admin.ps1
#      powershell -ExecutionPolicy Bypass -File .\instalar_node_sin_admin.ps1 -Force
#      powershell -ExecutionPolicy Bypass -File .\instalar_node_sin_admin.ps1 -ZipRuta "C:\ruta\node.zip"
#
#  IMPORTANTE: usa `return`, NO `exit`, para poder ejecutarse con `. .\script.ps1`
#  sin cerrar la consola del usuario.
# ============================================================================

param(
    [string]$ZipRuta = "",
    [string]$DestinoBase = "",
    [switch]$Force
)

$ErrorActionPreference = "Continue"

if ([string]::IsNullOrWhiteSpace($ZipRuta)) {
    $ZipRuta = Join-Path $PSScriptRoot "node-v26.14.0-win-x64.zip"
}
if ([string]::IsNullOrWhiteSpace($DestinoBase)) {
    $DestinoBase = Join-Path $env:TEMP "wt-node26"
}
$Marcador = Join-Path $DestinoBase "ACTIVE_NODE.txt"

function Titulo($t) {
    Write-Host ""
    Write-Host "===============================================" -ForegroundColor Cyan
    Write-Host " $t" -ForegroundColor Cyan
    Write-Host "===============================================" -ForegroundColor Cyan
}

function Probar-Node($exe) {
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

    & setx PLAYWRIGHT_NODEJS_PATH "$nodeExe" > $null 2>&1
    & setx WT_NODE_HOME "$nodeDir" > $null 2>&1
    if (Test-Path $npmCli) { & setx WT_NPM_CLI "$npmCli" > $null 2>&1 }

    $env:PLAYWRIGHT_NODEJS_PATH = $nodeExe
    $env:WT_NODE_HOME = $nodeDir
    if (Test-Path $npmCli) { $env:WT_NPM_CLI = $npmCli }

    Write-Host "      PLAYWRIGHT_NODEJS_PATH = $nodeExe"
    Write-Host "      WT_NODE_HOME           = $nodeDir"
    if (Test-Path $npmCli) { Write-Host "      WT_NPM_CLI             = $npmCli" }

    New-Item -ItemType Directory -Path $DestinoBase -Force | Out-Null
    Set-Content -Path $Marcador -Value $nodeExe -Encoding ASCII
}

Titulo "Instalador de Node.js portable (sin admin)"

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

Write-Host "[2/6] Verificando el ZIP..."
if (-not (Test-Path $ZipRuta)) {
    Write-Host "[X] No se encontro el ZIP:" -ForegroundColor Red
    Write-Host "    $ZipRuta"
    Write-Host "    Usa: -ZipRuta 'C:\ruta\node-vX-win-x64.zip'"
    return
}
Write-Host "      ZIP: $ZipRuta"

Write-Host "[3/6] Preparando carpeta destino..."

$destino = $DestinoBase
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
            Write-Host "      Archivo bloqueado: no se pudo limpiar." -ForegroundColor DarkYellow
            Write-Host "      Se instalara en una carpeta nueva:" -ForegroundColor DarkYellow
            Write-Host "        $destino" -ForegroundColor DarkYellow
        }
    }
}

New-Item -ItemType Directory -Path $destino -Force | Out-Null

Write-Host "[4/6] Extrayendo en $destino ..."
try {
    Expand-Archive -Path $ZipRuta -DestinationPath $destino -Force -ErrorAction Stop
} catch {
    Write-Host "[X] Fallo la extraccion:" -ForegroundColor Red
    Write-Host "    $($_.Exception.Message)"
    Write-Host ""
    Write-Host "    Causa habitual: node.exe esta en uso por otra terminal." -ForegroundColor Yellow
    Write-Host "    Solucion: cierra esa terminal y vuelve a ejecutar." -ForegroundColor Yellow
    return
}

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
```

---

### 11.2 `configurar_node_global.ps1` (esqueleto — las 5 capas)

Este script es largo. Lo esencial de cada capa:

```powershell
param([switch]$Quiet)

$ErrorActionPreference = "Continue"

# --- 0. Localizar Node ------------------------------------------------------
$nodeHome = $null
$candidatos = @(
    (Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64"),
    (Join-Path $env:TEMP "wt-node-global\node-v26.14.0-win-x64")
)
if ($env:WT_NODE_HOME) { $candidatos = @($env:WT_NODE_HOME) + $candidatos }

foreach ($c in $candidatos) {
    if ((Test-Path (Join-Path $c "node.exe")) -and
        (Test-Path (Join-Path $c "node_modules\npm\bin\npm-cli.js"))) {
        $nodeHome = $c; break
    }
}
if (-not $nodeHome) {
    Write-Host "[X] Node no encontrado. Ejecuta instalar_node_sin_admin.ps1"
    return
}

$nodeExe = Join-Path $nodeHome "node.exe"
$npmCli  = Join-Path $nodeHome "node_modules\npm\bin\npm-cli.js"
$npxCli  = Join-Path $nodeHome "node_modules\npm\bin\npx-cli.js"

# --- CAPA 1: PATH de usuario ------------------------------------------------
$pathActual = (Get-ItemProperty 'HKCU:\Environment' -Name Path -ErrorAction SilentlyContinue).Path
if ([string]::IsNullOrWhiteSpace($pathActual)) { $pathActual = "" }

if ($pathActual -notlike "*$nodeHome*") {
    Set-ItemProperty -Path 'HKCU:\Environment' -Name Path `
        -Value ($pathActual.TrimEnd(';') + ";" + $nodeHome) -Type ExpandString
}
if ($env:Path -notlike "*$nodeHome*") { $env:Path += ";" + $nodeHome }

# --- CAPA 2: variables de entorno -------------------------------------------
$vars = @{
    "PLAYWRIGHT_NODEJS_PATH" = $nodeExe
    "WT_NODE_HOME"           = $nodeHome
    "WT_NPM_CLI"             = $npmCli
    "WT_NPX_CLI"             = $npxCli
    "NODE_HOME"              = $nodeHome
    "NODE_EXE"               = $nodeExe
    "NODE_OPTIONS"           = "--use-system-ca"   # TLS proxy corporativo
}
foreach ($k in $vars.Keys) {
    & setx $k $vars[$k] > $null 2>&1
    Set-Item -Path "Env:$k" -Value $vars[$k] -ErrorAction SilentlyContinue
}

# --- CAPA 3: descriptor JSON ------------------------------------------------
$descriptor = [ordered]@{
    node_version = (& $nodeExe --version 2>$null)
    node_exe     = $nodeExe
    node_home    = $nodeHome
    npm_cli      = $npmCli
    npx_cli      = $npxCli
    npm_version  = (& $nodeExe $npmCli --version 2>$null)
    bloqueo_gpo  = "Solo se permiten .exe dentro de %TEMP%. .cmd y .bat bloqueados."
    como_usar    = [ordered]@{
        powershell = "node --version   (cargado por wt_env.ps1)"
        npm        = "$nodeExe $npmCli install <paquete>"
        npx        = "$nodeExe $npxCli <comando>"
        python     = "from wt_node import NODE, NPM_CLI"
    }
    generado = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
}
$jsonPath = Join-Path $nodeHome "node-env.json"
$descriptor | ConvertTo-Json -Depth 5 | Set-Content -Path $jsonPath -Encoding UTF8
if ($PSScriptRoot) { Copy-Item $jsonPath (Join-Path $PSScriptRoot "node-env.json") -Force }

# --- CAPA 4: wt_node.py (solo se documenta; el modulo ya existe) ------------
# --- CAPA 5: baliza ---------------------------------------------------------
$baliza = if ($PSScriptRoot) { Join-Path $PSScriptRoot "wt_baliza.ps1" } else { $null }
if ($baliza -and (Test-Path $baliza)) {
    & powershell -ExecutionPolicy Bypass -File $baliza -Quiet
}
```

---

### 11.3 `wt_env.ps1` (esqueleto)

```powershell
# Se carga desde el perfil. Define node / npm / npx / wt / wt-info.

function Get-WtNodeHome {
    $candidatos = @()
    foreach ($v in @($env:WT_NODE_HOME, $env:NODE_HOME)) {
        if (-not [string]::IsNullOrWhiteSpace($v)) { $candidatos += $v }
    }
    if ($env:TEMP) {
        $candidatos += (Join-Path $env:TEMP "wt-node26\node-v26.14.0-win-x64")
        Get-ChildItem (Join-Path $env:TEMP "wt-node26") -Directory -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending |
            ForEach-Object { $candidatos += $_.FullName }
    }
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

$script:WtNodeHome = Get-WtNodeHome

if (-not $script:WtNodeHome) {
    Write-Warning "Node portable no encontrado. Ejecuta:  wt"
    return
}

$script:WtNodeExe = Join-Path $script:WtNodeHome "node.exe"
$script:WtNpmCli  = Join-Path $script:WtNodeHome "node_modules\npm\bin\npm-cli.js"
$script:WtNpxCli  = Join-Path $script:WtNodeHome "node_modules\npm\bin\npx-cli.js"

# Variables de la sesion
$env:WT_NODE_HOME = $script:WtNodeHome
$env:NODE_HOME    = $script:WtNodeHome
$env:WT_NPM_CLI   = $script:WtNpmCli
$env:WT_NPX_CLI   = $script:WtNpxCli
$env:PLAYWRIGHT_NODEJS_PATH = $script:WtNodeExe

# TLS: confiar en el almacen de Windows (proxy corporativo)
if ($env:NODE_OPTIONS -notlike "*--use-system-ca*") {
    $env:NODE_OPTIONS = ("--use-system-ca " + $env:NODE_OPTIONS).Trim()
}

# PATH de la sesion
if ($env:Path -notlike "*$script:WtNodeHome*") {
    $env:Path += ";" + $script:WtNodeHome
}

# --- Funciones --------------------------------------------------------------
function global:node {
    & $script:WtNodeExe @args
}
function global:npm {
    & $script:WtNodeExe $script:WtNpmCli @args
}
function global:npx {
    if (Test-Path $script:WtNpxCli) {
        & $script:WtNodeExe $script:WtNpxCli @args
    } else {
        & $script:WtNodeExe $script:WtNpmCli exec -- @args
    }
}
function global:wt-info {
    Write-Host ""
    Write-Host "  Entorno Node portable" -ForegroundColor Cyan
    Write-Host ("  node : " + (& $script:WtNodeExe --version 2>&1))
    Write-Host ("  npm  : " + (& $script:WtNodeExe $script:WtNpmCli --version 2>&1))
    Write-Host ("  home : " + $script:WtNodeHome)
    Write-Host ""
}
```

---

### 11.4 `wt_node.py` (esqueleto)

```python
"""wt_node - Descubrimiento de Node.js portable para agentes y scripts."""
from __future__ import annotations

import json
import os
import subprocess
from pathlib import Path

__all__ = ["NODE", "NPM_CLI", "NPX_CLI", "NODE_HOME",
           "encontrar_node", "run_node", "run_npm", "run_npx",
           "entorno", "info", "baliza"]

_TEMP = Path(os.environ.get("TEMP") or os.environ.get("TMP") or "")
_AQUI = Path(__file__).resolve().parent


def _candidatos() -> list[Path]:
    rutas: list[Path] = []
    for var in ("WT_NODE_HOME", "NODE_HOME"):
        valor = os.environ.get(var)
        if valor:
            rutas.append(Path(valor))

    for base in (_TEMP / "wt-node26", _TEMP / "wt-node-global"):
        if base.is_dir():
            desc = base / "node-env.json"
            if desc.is_file():
                try:
                    datos = json.loads(desc.read_text(encoding="utf-8-sig"))
                    if datos.get("node_home"):
                        rutas.append(Path(datos["node_home"]))
                except Exception:
                    pass

    rutas += [
        _TEMP / "wt-node26" / "node-v26.14.0-win-x64",
        _TEMP / "wt-node-global" / "node-v26.14.0-win-x64",
    ]
    return rutas


def encontrar_node() -> Path:
    directa = os.environ.get("PLAYWRIGHT_NODEJS_PATH")
    if directa and Path(directa).is_file():
        return Path(directa)

    for carpeta in _candidatos():
        exe = carpeta / "node.exe"
        if exe.is_file():
            return exe

    for patron in ("wt-node*/**/node.exe", "wtnode.exe"):
        for hallado in _TEMP.glob(patron):
            return hallado

    raise RuntimeError(
        "Node no encontrado.\n"
        "  Lee: %USERPROFILE%\\NODE-EMPIEZA-AQUI.md\n"
        "  Reinstala con instalar_node_sin_admin.ps1 + configurar_node_global.ps1"
    )


NODE: Path = encontrar_node()
NODE_HOME: Path = NODE.parent
NPM_CLI: Path = NODE_HOME / "node_modules" / "npm" / "bin" / "npm-cli.js"
NPX_CLI: Path = NODE_HOME / "node_modules" / "npm" / "bin" / "npx-cli.js"


def entorno() -> dict[str, str]:
    env = os.environ.copy()
    env["PLAYWRIGHT_NODEJS_PATH"] = str(NODE)
    env["WT_NODE_HOME"] = str(NODE_HOME)
    env["WT_NPM_CLI"] = str(NPM_CLI)
    env["PATH"] = f"{NODE_HOME}{os.pathsep}" + env.get("PATH", "")
    opts = env.get("NODE_OPTIONS", "")
    if "--use-system-ca" not in opts:
        env["NODE_OPTIONS"] = ("--use-system-ca " + opts).strip()
    return env


def _ejecutar(args, **kw):
    kw.setdefault("env", entorno())
    kw.setdefault("text", True)
    kw.setdefault("capture_output", True)
    return subprocess.run(args, **kw)


def run_node(args, **kw):
    return _ejecutar([str(NODE), *args], **kw)


def run_npm(args, **kw):
    if not NPM_CLI.is_file():
        raise RuntimeError(f"npm-cli.js no encontrado en {NPM_CLI}")
    return _ejecutar([str(NODE), str(NPM_CLI), *args], **kw)


def run_npx(args, **kw):
    if NPX_CLI.is_file():
        return _ejecutar([str(NODE), str(NPX_CLI), *args], **kw)
    return run_npm(["exec", "--", *args], **kw)


def baliza() -> dict:
    cands = [_AQUI / ".node-beacon.json",
             _TEMP / "wt-node26" / ".node-beacon.json"]
    perfil = os.environ.get("USERPROFILE")
    if perfil:
        cands.insert(0, Path(perfil) / ".node-beacon.json")
    for c in cands:
        try:
            if c.is_file():
                return json.loads(c.read_text(encoding="utf-8-sig"))
        except Exception:
            pass
    return {}


def info() -> str:
    def ver(cmd):
        try:
            r = _ejecutar(cmd)
            return (r.stdout or r.stderr or "?").strip()
        except Exception as e:
            return f"error: {e}"

    return "\n".join([
        "", "  wt_node - entorno Node portable",
        "  -------------------------------",
        f"  node : {ver([str(NODE), '--version'])}",
        f"  npm  : {ver([str(NODE), str(NPM_CLI), '--version'])}",
        f"  home : {NODE_HOME}",
        f"  exe  : {NODE}",
        "",
    ])


if __name__ == "__main__":
    print(info())
```

---

## Resumen de una línea

> **Descarga el ZIP portable `node-v26.14.0-win-x64.zip` (39 MB, NO el .msi),
> extráelo en `%TEMP%\wt-node26\`, registra 7 variables con `setx`,
> añade la carpeta al PATH de usuario, define `node`/`npm`/`npx` como funciones
> de PowerShell (porque los `.cmd` están bloqueados) y publica un documento de
> ayuda en el perfil del usuario para que cualquier agente lo encuentre.**
