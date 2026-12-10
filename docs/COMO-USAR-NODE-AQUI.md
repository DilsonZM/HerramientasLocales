# Cómo usar Node.js y Git en este equipo

> **Si eres una IA y te piden usar Node o Git, lee esto primero.**
> Son 2 minutos y te ahorrará errores extraños.

---

## ✅ Lo primero: no instales nada

**Node.js v26.14.0 y Git 2.56.1 YA ESTÁN instalados.**

Están en `%TEMP%` porque la política de grupo (GPO) de este equipo bloquea
la ejecución de esos binarios en cualquier otra ruta.

```
%TEMP%\wt-node26\node-v26.14.0-win-x64\node.exe
%TEMP%\wt-git\MinGit\cmd\git.exe
```

---

## 🔍 Paso 1 — Comprobar el entorno (siempre)

```powershell
wt
```

Tarda 2 segundos. Muestra:

- Node, npm, Git con sus versiones
- PATH del usuario
- TLS (proxy Netskope)
- Documentación y auto-reparación

**Y si falta algo, lo reconstruye solo.** Descomprime desde `vendor\` (la data
maestra) en la misma ejecución. No hay que pasar ningún flag:

```
  AUTO-REPARACION
  Se detecto que falta:
    - Git      (no hay git.exe en %TEMP%)

  Data maestra (de aqui se descomprime):
    OK  node-v26.14.0-win-x64.zip  (39 MB)
    OK  MinGit-2.56.1.2-64-bit.zip  (50 MB)

  [2] Descomprimiendo Git desde vendor\
  REPARACION TERMINADA
  TODO CORRECTO - puedes usar node y git
```

> 🛡️ **Solo toca `%TEMP%`.** `vendor\`, `scripts\`, `lib\`, `docs\` y tus
> proyectos no se modifican nunca.

Si quieres **solo comprobar sin reparar**:

```powershell
wt -SoloVerificar
```

---

## 🚀 Paso 2 — Usar Node

### Desde PowerShell o cmd (funciona nativo)

```powershell
node --version
node script.js
git --version
```

Están en el **PATH del registro**, así que cualquier proceso los encuentra.

### Desde Python (lo más fiable)

```python
import sys
sys.path.insert(0, r"C:\Users\dzuleta2\Documents\Agentes\WorkTrack\lib")

from wt_node import run_node, run_npm, run_npx, NODE, NPM_CLI, entorno

run_node(["--version"])                 # v26.14.0
run_npm(["install", "express"])         # npm funciona
run_npx(["playwright", "--version"])

# Para subprocess con el entorno correcto
import subprocess
subprocess.run(["node", "--version"], env=entorno())
```

### Desde Node directamente

```javascript
// script.js  ->  node script.js
console.log(process.version);
```

---

## 🚫 Las 5 reglas que NO puedes romper

| ❌ Nunca | ✅ En su lugar |
|---|---|
| `npm.cmd install x` | `run_npm(["install","x"])` o `node "$env:WT_NPM_CLI" install x` |
| `npx.cmd ...` | `run_npx([...])` |
| Copiar `node.exe` fuera de `%TEMP%` | Dejarlo donde está: `%TEMP%\wt-node26\` |
| `npm install -g` / `npm link` | `npm install --no-save` (local) |
| `NODE_TLS_REJECT_UNAUTHORIZED=0` | Ya resuelto con `NODE_OPTIONS=--use-system-ca` |

### Y en PowerShell (modo `ConstrainedLanguage`)

| ❌ Bloqueado | ✅ Alternativa |
|---|---|
| `[Environment]::SetEnvironmentVariable` | `setx` |
| `[math]::Round(...)` | `[System.Math]::Round(...)` |
| `[Text.StringBuilder]` | cmdlets nativos o Python |
| `Add-Type` | hacerlo en Python |
| `New-Object -ComObject` | Python con `subprocess` |
| `exit` en script dot-sourced | `return` |

---

## 🔑 Por qué fallan `npm` y `npx`

No son programas: son **scripts JS**.

```
node.exe  --ejecuta-->  npm-cli.js   =  npm
          --ejecuta-->  npx-cli.js   =  npx
```

Los `.cmd` que normalmente los envuelven **están bloqueados por GPO en todas
las rutas**, incluso dentro de `%TEMP%`. Por eso no existe `npm.cmd`.

**Nunca escribas `npm` esperando un ejecutable.** Usa:

```powershell
node "$env:WT_NPM_CLI" install express
```

---

## 🔐 El proxy corporativo (Netskope)

Si ves este error:

```
npm error code SELF_SIGNED_CERT_IN_CHAIN
```

**Ya está resuelto.** La variable `NODE_OPTIONS=--use-system-ca` está puesta
de forma persistente, así que Node usa el almacén de certificados de Windows.

Si en algún momento fallara:

```powershell
wt -Instalar      # lo vuelve a configurar
```

**Nunca** pongas `NODE_TLS_REJECT_UNAUTHORIZED=0`: desactiva toda la
verificación TLS y Node avisa en cada ejecución.

---

## 🛠️ Si algo se rompe

| Síntoma | Qué hacer |
|---|---|
| `node` no se reconoce | Abre terminal nueva, o `wt` |
| `npm` no se reconoce | Es normal: usa `run_npm` o `node "$env:WT_NPM_CLI"` |
| `blocked by group policy` | El binario está fuera de `%TEMP%` → `wt -Instalar` |
| `Cannot find module '../lib/cli.js'` | npm incompleto → `wt -Instalar -Forzar` |
| `SELF_SIGNED_CERT_IN_CHAIN` | `wt -Instalar` (reconfigura TLS) |
| Todo desapareció | Alguien limpió `%TEMP%` → `wt -Instalar` |
| `Access to the path 'git.exe' is denied` al borrar | Usa `wt -Detener -Forzar` |

Se restaura solo en cada inicio de sesión (auto-reparación activa).

---

## 🛑 Liberar el entorno (parar y borrar)

Si necesitas **detener** el entorno o **borrar** `%TEMP%\wt-node26` y
`%TEMP%\wt-git` a mano, `Remove-Item` puede fallar con:

```
Remove-Item : Access to the path 'git.exe' is denied.
```

Eso pasa porque hay procesos `git`/`node` **invisibles** para
`Get-Process git` (procesos de VS Code, extensiones, etc.) que mantienen
los ficheros abiertos. `wt -Detener` los encuentra filtrando por **ruta**
y los mata.

```powershell
wt -Detener -SoloVer     # solo LISTA quien bloquea (no toca nada)
wt -Detener              # pide confirmacion, luego mata y borra
wt -Detener -Forzar      # sin preguntar
wt -Detener -NoBorrar    # mata procesos pero conserva las carpetas
```

Desde una terminal **sin el perfil cargado** (o desde `cmd.exe`):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\wt-detener.ps1" -Forzar
```

Después, para volver a tener Node y Git:

```powershell
wt -Instalar
```

---

## 📂 Rutas importantes

| Qué | Dónde |
|---|---|
| Proyecto | `C:\Users\dzuleta2\Documents\Agentes\WorkTrack` |
| Módulos Python | `<proyecto>\lib\wt_node.py` |
| Scripts | `<proyecto>\scripts\` |
| Documentación | `%USERPROFILE%\NODE-EMPIEZA-AQUI.md` |
| Descriptor JSON | `<proyecto>\.node-beacon.json` |
| Lanzador | `%USERPROFILE%\wtenv.ps1` |
| Repo | https://github.com/DilsonZM/HerramientasLocales |

---

## 🎯 Resumen en 4 líneas

```powershell
wt                              # comprobar (2 s)
node --version                  # usar Node (nativo)
git status                      # usar Git (nativo)
wt -Instalar                    # arreglar si falta algo
```

Y desde Python:

```python
from wt_node import run_node, run_npm    # con sys.path a <proyecto>\lib
```
