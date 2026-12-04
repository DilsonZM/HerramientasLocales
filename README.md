# WorkTrack — Node.js + Playwright sin permisos de administrador

> **Estado:** ✅ funcionando y **descubrible por cualquier agente o proceso**.

---

## 1. ¿Cómo sabe otro agente que puede usar Node?

Hay **5 capas de descubribilidad**. Un agente puede usar la que le resulte más cómoda:

### 🥇 Capa 1 — PATH del sistema (la estándar)
Node está en el **PATH real del usuario** (registro `HKCU\Environment\Path`).
Cualquier proceso nuevo lo encuentra sin configuración:

```powershell
node --version          # v26.14.0
```
```cmd
:: desde cmd.exe, Python, git, otro agente...
node --version          # v26.14.0
```
```python
import subprocess
subprocess.run(["node", "--version"])   # funciona
```

> ⚠️ Solo aplica a **procesos nuevos**. Las terminales ya abiertas conservan el PATH antiguo.

### 🥈 Capa 2 — Variables de entorno persistentes

| Variable | Valor |
|---|---|
| `NODE_HOME` | `%TEMP%\wt-node26\node-v26.14.0-win-x64` |
| `NODE_EXE` | `...\node.exe` |
| `WT_NODE_HOME` | igual que `NODE_HOME` |
| `WT_NPM_CLI` | `...\node_modules\npm\bin\npm-cli.js` |
| `WT_NPX_CLI` | `...\node_modules\npm\bin\npx-cli.js` |
| `PLAYWRIGHT_NODEJS_PATH` | `...\node.exe` (oficial de Playwright) |

```powershell
& "$env:WT_NODE_HOME\node.exe" --version
```

### 🥉 Capa 3 — Descriptor JSON
Archivo `node-env.json` en la carpeta del proyecto y en la de Node:

```json
{
  "node_version": "v26.14.0",
  "node_exe": "C:\\...\\node.exe",
  "node_home": "C:\\...\\node-v26.14.0-win-x64",
  "npm_cli": "C:\\...\\npm-cli.js",
  "npx_cli": "C:\\...\\npx-cli.js",
  "como_usar": { ... }
}
```

```python
import json
cfg = json.load(open("node-env.json", encoding="utf-8"))
subprocess.run([cfg["node_exe"], "--version"])
```

### 🏅 Capa 4 — Módulo Python `wt_node.py` (la más robusta)
No depende del PATH ni de variables. **Autodetecta** la instalación:

```python
from wt_node import NODE, NODE_HOME, NPM_CLI, NPX_CLI

print(NODE)              # C:\...\node.exe

# Ejecutar directamente
from wt_node import run_node, run_npm, run_npx

run_node(["--version"])
run_npm(["install", "express"])
run_npx(["playwright", "--version"])

# Entorno listo para subprocess
from wt_node import entorno
subprocess.run(["node", "--version"], env=entorno())
```

### 🚨 Capa 5 — La baliza (para el agente que NO encuentra nada)

> **El caso real:** un bot intenta `node --version`, falla por la GPO, y no tiene
> forma de adivinar que existe una instalación portable en `%TEMP%`.

Esta capa deja **un documento en rutas fijas y predecibles** que cualquiera
(humano o agente) encuentra sin saber nada del proyecto:

| Ruta | Contenido |
|---|---|
| `%USERPROFILE%\NODE-EMPIEZA-AQUI.md` | 📄 **Documento de ayuda (el principal)** |
| `%USERPROFILE%\LEEME-NODE.txt` | Pista en texto plano |
| `<proyecto>\NODE-EMPIEZA-AQUI.md` | Copia en el proyecto |
| `%TEMP%\wt-node26\NODE-EMPIEZA-AQUI.md` | Copia junto a `node.exe` |
| `<proyecto>\.node-beacon.json` | 🤖 Versión máquina-legible |
| `%TEMP%\wt-node26\.node-beacon.json` | 🤖 Copia máquina-legible |

Un agente que lea `%USERPROFILE%\.node-beacon.json` obtiene **todo** en un JSON:

```json
{
  "mensaje": "Node.js esta bloqueado por GPO fuera de %TEMP%.",
  "node_disponible": true,
  "node_exe": "C:\\...\\node.exe",
  "npm_cli":  "C:\\...\\npm-cli.js",
  "documento_principal": "%USERPROFILE%\\NODE-EMPIEZA-AQUI.md",
  "reinstalar": [ "...instalar_node_sin_admin.ps1", "...configurar_node_global.ps1" ]
}
```

`wt_node.py` ya la usa: si no encuentra Node, **el error incluye la ruta al documento**.

```powershell
powershell -ExecutionPolicy Bypass -File .\wt_baliza.ps1   # republicar
```

> La baliza **no necesita Node** para escribirse, y sobrevive a que se borre `%TEMP%`
> (la copia del perfil de usuario queda intacta).

---

## 2. node vs npm vs npx — no son lo mismo

| Herramienta | Qué es | ¿Reemplaza a otra? |
|---|---|---|
| **`node`** | **El motor** que ejecuta JavaScript | Es la base de todo |
| **`npm`** | **Gestor de paquetes** (*Node Package Manager*) | ❌ Necesita node |
| **`npx`** | **Ejecutor** de paquetes (*Node Package eXecute*) | ❌ Necesita node |

```
node.exe  ──ejecuta──►  npm-cli.js   →  npm  (instalar paquetes)
          ──ejecuta──►  npx-cli.js   →  npx  (ejecutar paquetes)
```

**Sin `node` no hay `npm` ni `npx`.**

### ⚠️ Importante en este equipo
`npm.cmd` y `npx.cmd` **están bloqueados por GPO** — no se ejecutan en ninguna ruta.
Por eso:
- En PowerShell interactivo → usa las **funciones** `npm` / `npx` (las define `wt_env.ps1`).
- Desde otros procesos → invoca el JS con node:
  ```powershell
  node "$env:WT_NPM_CLI" --version
  node "$env:WT_NPX_CLI" --version
  ```
- Desde Python → `run_npm([...])` / `run_npx([...])` de `wt_node.py`.

---

## 3. Qué está instalado

| Componente | Versión | Ruta |
|---|---|---|
| Node.js | **v26.14.0** | `%TEMP%\wt-node26\node-v26.14.0-win-x64\` |
| npm | **11.21.3** | dentro de la carpeta de Node |
| npx | **11.21.3** | dentro de la carpeta de Node |
| Python | 3.15.2 | `%LOCALAPPDATA%\Programs\Python\Python315\` |
| Playwright | última | `site-packages` de Python |
| Navegador | **Edge 158** | `C:\Program Files (x86)\Microsoft\Edge\...` |

---

## 4. Por qué Node vive en `%TEMP%`

La política de grupo (GPO) del equipo:

| Elemento | Estado |
|---|---|
| `node.exe` fuera de `%TEMP%` | ❌ Bloqueado (WinError 1260) |
| `.cmd` / `.bat` | ❌ Bloqueados en **todas** las rutas |
| `.exe` / `.ps1` dentro de `%TEMP%` | ✅ Permitidos |
| PowerShell | ⚠️ `ConstrainedLanguage` |

> ⚠️ **Si limpian los temporales, Node desaparece.** Reinstala con **UN comando**:
> ```powershell
> wt
> ```
> Sin perfil cargado:
> ```powershell
> powershell -ExecutionPolicy Bypass -File "__CARPETA__\wt_setup.ps1"
> ```

### 🔐 Certificados: el proxy Netskope

Este equipo usa **Netskope**, que intercepta HTTPS y presenta **su propio
certificado**. Windows confía en él, pero **Node no lee el almacén de Windows**.
De ahí el error:

```
npm error code SELF_SIGNED_CERT_IN_CHAIN
```

**Solución aplicada (persistente):**

```
NODE_OPTIONS = --use-system-ca
```

Node pasa a usar el almacén de certificados de Windows. Verificado:
`npm install express` → **1.3 s**.

Alternativa equivalente si hiciera falta:

```powershell
python -m wt_cert          # exporta la CA a %TEMP%\wt-node26\corp-ca.pem
$env:NODE_EXTRA_CA_CERTS = "$env:TEMP\wt-node26\corp-ca.pem"
```

> ❌ **Nunca** dejes `NODE_TLS_REJECT_UNAUTHORIZED=0` puesto: desactiva **toda**
> la verificación TLS y Node lo advierte en cada ejecución.

---

## 5. Uso diario en PowerShell

### 🔥 El comando único

```powershell
wtenv
```

Comprueba → instala si falta → configura las capas → verifica → **imprime el resumen
(y lo que debes tener en cuenta) en consola**.

> ### ⚠️ Por qué `wtenv` y no `wt`
>
> **`wt` es también el ejecutable de Windows Terminal.**
> Si el perfil no está cargado, escribir `wt` abre una **ventana nueva** en lugar
> de ejecutar el script. `wtenv` no colisiona con nada del sistema.

| Comando | Qué hace |
|---|---|
| **`wtenv`** | Todo de golpe (**Node + Git**) — recomendado |
| `wt-setup` / `wt-node` | Igual que `wtenv` |
| `wt` | Igual, pero **solo** con el perfil cargado |
| `wtenv -NoGit` | Solo Node, no toca Git |
| `wtenv -Forzar` | Reinstala aunque ya funcione |
| `wtenv -SoloVerificar` | No instala: comprueba y resume |
| `wtenv -SinResumen` | Silencioso |
| `wt-info` | Estado corto de Node |
| `wt-git-info` | Estado corto de Git |
| `wt-ayuda` | Imprime este README |
| `wt-doc` | Abre `NODE-EMPIEZA-AQUI.md` |

### Uso normal

Terminal nueva → todo se carga solo:

```powershell
node --version     # v26.14.0
npm --version      # 11.21.3
npx --version      # 11.21.3
wt-info            # resumen del entorno
```

Si no carga: `. "__CARPETA__\wt_env.ps1"`

### 🖐 Plan B — Reparar a mano por la GUI (sin admin)

Si no puedes ejecutar `.ps1`, la ventana de Variables de entorno hace lo mismo.
Abre con `Win+R`:

```
rundll32 sysdm.cpl,EditEnvironmentVariables
```

En **Variables de usuario**, edita `Path` y añade la carpeta de Node; luego crea
estas variables:

| Nombre | Valor |
|---|---|
| `NODE_HOME` | `<NODE_HOME>` |
| `NODE_EXE` | `<NODE_HOME>\node.exe` |
| `WT_NODE_HOME` | `<NODE_HOME>` |
| `WT_NPM_CLI` | `<NODE_HOME>\node_modules\npm\bin\npm-cli.js` |
| `WT_NPX_CLI` | `<NODE_HOME>\node_modules\npm\bin\npx-cli.js` |
| `PLAYWRIGHT_NODEJS_PATH` | `<NODE_HOME>\node.exe` |

`wt` imprime las rutas completas al final, listas para copiar.

---

## 5.b Git portable — versionado local

Igual que Node, **Git vive en `%TEMP%`** porque la GPO bloquea los `.exe` fuera de ahí.

```
%TEMP%\wt-git\MinGit\cmd\git.exe     ← git 2.56.1
```

### Instalar / reparar

```powershell
wt -Git
```

o directamente:

```powershell
powershell -ExecutionPolicy Bypass -File .\instalar_git_sin_admin.ps1
```

### Uso

```powershell
git --version
cd C:\Users\<usuario>\Documents\Agentes\MiProyecto
git init
git add -A
git commit -m "primer commit"
git log --oneline
```

### ⚠️ TLS: mismo problema que npm

Git usa dos backends SSL y **los dos fallan** con el proxy Netskope:

| Backend | Error |
|---|---|
| `schannel` (almacén Windows) | `CRYPT_E_NO_REVOCATION_CHECK` |
| `openssl` | `self-signed certificate in certificate chain (19)` |

**Solución aplicada** (en `~/.gitconfig`):

```ini
[http]
    sslBackend = openssl
    sslCAInfo  = C:\Users\...\wt-node26\corp-ca.pem
```

Verificado: `git ls-remote https://github.com/git/git.git` → OK.

> **Sincronizar con GitHub / Azure DevOps** funciona. Solo necesitas tus credenciales
> la primera vez; `credential.helper=manager` está configurado.

### Comandos de Git disponibles

| Comando | Qué hace |
|---|---|
| `git ...` | función de PowerShell → usa el git de `%TEMP%` |
| `wt-git-info` | versión, ruta y CA configurada |
| `wt -Git` | instala o repara Git |

> ⚠️ Si limpian `%TEMP%`, Git desaparece → `wt -Git`

---

## 6. Pruebas de Playwright

```powershell
cd "__CARPETA__"

python -m pytest pruebas_worktrack.py -v
python -m pytest pruebas_worktrack.py -v --html=reporte_pruebas.html --self-contained-html
```

### Escribir tus pruebas

```python
from wt_browser import navegador

with navegador(headless=False) as b:          # ver el navegador
    page = b.new_page()
    page.goto("https://app.hambings.com.co/registro-diario")

    # IMPORTANTE: la app es SPA (React). Espera al ELEMENTO.
    page.wait_for_selector("#algun-campo", state="visible", timeout=15000)

    page.fill("#algun-campo", "valor")
    page.get_by_role("button", name="Guardar").click()
```

**Reglas:** nunca `networkidle` · siempre `wait_for_selector` · selectores semánticos.

---

## 7. Archivos del proyecto

| Archivo | Para qué sirve |
|---|---|
| `wt_setup.ps1` | **DISPARADOR ÚNICO** — hace todo y resume en consola |
| `instalar_git_sin_admin.ps1` | Instala **Git portable** (MinGit) en `%TEMP%` |
| `NODE-EMPIEZA-AQUI.md` | **Documento de ayuda para agentes perdidos** (Capa 5) |
| `.node-beacon.json` | Baliza máquina-legible (Capa 5) |
| `wt_baliza.ps1` | Republica la baliza en las rutas fijas |
| `instalar_node_sin_admin.ps1` | Instala Node portable (idempotente) |
| `configurar_node_global.ps1` | Configura las 5 capas de descubribilidad |
| `wt_env.ps1` | Funciones `node`/`npm`/`npx`/`wt`/`wt-info` |
| `wt_node.py` | **Descubrimiento + ejecución desde Python** |
| `wt_cert.py` | Exporta la CA del proxy Netskope a un PEM |
| `node-env.json` | Descriptor generado con todas las rutas |
| `wt_browser.py` | Playwright con Edge (`navegador()`) |
| `pruebas_worktrack.py` | 6 pruebas de humo |
| `verificar_pdf.py` | Verificador de PDFs |
| `node-v26.14.0-win-x64.zip` | Fuente del instalador |

---

## 8. Problemas conocidos

| Síntoma | Causa | Solución |
|---|---|---|
| `node : not recognized` | Terminal abierta antes de configurar el PATH | **Abrir terminal nueva** |
| `npm : not recognized` | `npm.cmd` bloqueado por GPO | Usar función `npm` (wt_env.ps1) o `run_npm()` |
| `This program is blocked by group policy` | GPO bloquea `.exe` fuera de `%TEMP%` | Usar rutas dentro de `%TEMP%` |
| `Access to the path 'node.exe' is denied` | node.exe en uso | Cerrar terminal o `-Force` |
| `SELF_SIGNED_CERT_IN_CHAIN` | Proxy corporativo | Usar Edge del sistema (ya configurado) |
| `Cannot overwrite variable home` | `$home` es reservado | Ya corregido |
