# NODE-EMPIEZA-AQUI

> **Si intentaste ejecutar `node` y fallo, este documento es la respuesta.**
> Lee solo la seccion que corresponda a tu error.

---

## 1. Errores que probablemente viste

| Error que aparece | Significa |
|---|---|
| `WinError 1260` / `Access is denied` / `no se puede ejecutar` | La politica de grupo (GPO) **bloquea `node.exe` fuera de `%TEMP%`** |
| `'node' no se reconoce como nombre de un comando` | El **PATH** no esta cargado en esta sesion |
| `'npm' no se reconoce` o `El sistema no puede ejecutar el archivo .cmd` | **`.cmd` y `.bat` estan bloqueados en TODAS las rutas** |
| `SELF_SIGNED_CERT_IN_CHAIN` | El proxy corporativo (**Netskope**) intercepta HTTPS. **Ya resuelto** (ver seccion 4) |

**No es un problema de tu codigo. Es el equipo.**

---

## 3.b El error `SELF_SIGNED_CERT_IN_CHAIN` (npm install falla)

### Que pasa

Este equipo usa **Netskope**, un proxy que inspecciona HTTPS. Para eso presenta
su **propio certificado** en lugar del de `registry.npmjs.org`. Windows confia en
el (esta en el almacen de CAs del sistema), pero **Node no lee ese almacen**, asi
que rechaza la conexion:

```
npm error code SELF_SIGNED_CERT_IN_CHAIN
npm error request to https://registry.npmjs.org/express failed,
  reason: self-signed certificate in certificate chain
```

### Ya esta arreglado

`NODE_OPTIONS=--use-system-ca` esta configurado de forma persistente.
Eso hace que Node use el almacen de certificados de Windows.

```powershell
$env:NODE_OPTIONS      # --use-system-ca
npm install express    # ~1.3 segundos
```

### Si aun asi falla

**Opcion 1** — exportar la CA corporativa a un PEM (alternativa equivalente):

```powershell
cd "C:\Users\<usuario>\Documents\Agentes\WorkTrack"
python -m wt_cert
$env:NODE_EXTRA_CA_CERTS = "$env:TEMP\wt-node26\corp-ca.pem"
```

**Opcion 2** — desactivar TLS (solo para una prueba puntual, nunca permanente):

```powershell
$env:NODE_TLS_REJECT_UNAUTHORIZED = "0"   # INSEGURO: no verifica NADA
```

> ⚠️ No dejes la opcion 2 puesta. Desactiva toda la verificacion TLS y Node
> avisa con un warning en cada ejecucion. `--use-system-ca` es la forma correcta.

---

## 2. Donde esta Node (rutas reales)

```
Node portable:
  %TEMP%\wt-node26\node-v26.14.0-win-x64\node.exe
  C:\Users\<usuario>\AppData\Local\Temp\wt-node26\node-v26.14.0-win-x64\node.exe

npm (no existe npm.cmd, se invoca como .js):
  <NODE_HOME>\node_modules\npm\bin\npm-cli.js

npx:
  <NODE_HOME>\node_modules\npm\bin\npx-cli.js
```

> `%TEMP%` es **volatil**. Si alguien limpia temporales, Node desaparece.
> La seccion 5 explica como reinstalarlo en 40 segundos.

---

## 3. Uso inmediato (copia y pega)

### Python (la forma mas fiable)

```python
import sys
sys.path.insert(0, r"C:\Users\<usuario>\Documents\Agentes\WorkTrack")

from wt_node import run_node, run_npm, run_npx, NODE

print(NODE)                        # ...\node.exe
run_node(["--version"])            # v26.14.0
run_npm(["install", "express"])    # npm funciona
run_npx(["playwright", "--version"])
```

Una sola linea:

```powershell
python -c "import sys;sys.path.insert(0,r'C:\Users\<usuario>\Documents\Agentes\WorkTrack');from wt_node import run_node;print(run_node(['--version']).stdout)"
```

### PowerShell (terminal nueva)

```powershell
node --version        # v26.14.0
npm --version         # 11.21.3
npx --version         # 11.21.3
wt-info               # resumen del entorno
```

### Variable de entorno

```powershell
& "$env:WT_NODE_HOME\node.exe" --version
& "$env:WT_NODE_HOME\node.exe" "$env:WT_NPM_CLI" --version
```

### Proceso externo (cmd, Node-RED, otra app)

```
node.exe esta en el PATH del usuario -> "node --version" deberia funcionar.
Si no funciona, el proceso se abrio ANTES de configurar el PATH: reinicialo.
```

---

## 4. Reglas del equipo (leelas antes de escribir codigo)

| Regla | Detalle |
|---|---|
| `node.exe` solo corre en `%TEMP%` | En cualquier otra ruta: WinError 1260 |
| `.cmd` y `.bat` prohibidos | Ni siquiera en `%TEMP%`. Usa `node <archivo>.js` |
| `npm link`, `npm -g` | Evitalos: crean `.cmd` |
| PowerShell | Modo `ConstrainedLanguage`. No uses `[Environment]::SetEnvironmentVariable` ni `[math]::Round` |
| `setx` | Es la forma valida de escribir variables de entorno |
| `exit` en scripts dot-sourced | Mata la consola. Usa `return` |
| Python | 3.15.2 (`C:\Users\<usuario>\AppData\Local\Programs\Python\Python315\python.exe`) |
| Navegador Playwright | Edge del sistema, no Chromium (`wt_browser.py` ya lo hace) |

---

## 5. Si Node ya no existe (temporales limpiados)

```powershell
cd "C:\Users\<usuario>\Documents\Agentes\WorkTrack"

powershell -ExecutionPolicy Bypass -File .\instalar_node_sin_admin.ps1
powershell -ExecutionPolicy Bypass -File .\configurar_node_global.ps1
```

El segundo comando **restaura este documento, el JSON y todas las variables**.

Si el instalador no tiene internet, hay un ZIP offline en la carpeta del proyecto:
`node-v26.14.0-win-x64.zip`

---

## 5.b Detener y liberar el entorno (`wt -Detener`)

Sirve cuando quieres **borrar** `%TEMP%\wt-node26` o `%TEMP%\wt-git` y Windows
responde:

```
Remove-Item : Access to the path 'git.exe' is denied.
```

...aunque ya hayas hecho `Get-Process git | Stop-Process`. **Hay procesos `git`
que `Get-Process git` no lista** (los abre VS Code y sus extensiones). El comando
los busca por **ruta del ejecutable**, no por nombre.

```powershell
wt -Detener -SoloVer     # solo LISTA quien bloquea
wt -Detener              # pide confirmacion, mata y borra
wt -Detener -Forzar      # sin preguntar
wt -Detener -NoBorrar    # mata procesos, conserva las carpetas
```

Funciona **desde cualquier terminal**, incluso sin el perfil cargado:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\wt-detener.ps1" -Forzar
```

Para volver a tener Node y Git despues:

```powershell
wt -Instalar
```

---

## 6. Verificar que todo esta bien

```powershell
cd "C:\Users\<usuario>\Documents\Agentes\WorkTrack"
python -m wt_node
```

Salida esperada:

```
  wt_node - entorno Node portable
  -------------------------------
  node   : v26.14.0
  npm    : 11.21.3
```

---

## 7. EL COMANDO UNICO (usa esto primero)

```powershell
wtenv
```

Eso es **todo**. Hace en orden: comprueba → instala si falta → configura PATH +
variables + JSON + baliza → verifica las capas → **imprime este resumen en consola**.

> ### ⚠️ Por que `wtenv` y no `wt`
>
> **`wt` es también el ejecutable de Windows Terminal**
> (`C:\Users\<usuario>\AppData\Local\Microsoft\WindowsApps\wt.exe`).
>
> Si escribes `wt` en una terminal donde el perfil **no** está cargado
> (por ejemplo una abierta antes de instalar), Windows ejecuta **`wt.exe`**
> y te abre una **ventana nueva de Windows Terminal**. No es un error tuyo:
> es una colisión de nombres.
>
> | Comando | Resultado |
> |---|---|
> | `wt` | ⚠️ Funciona **solo** si el perfil está cargado. Si no: abre Windows Terminal |
> | **`wtenv`** | ✅ **Siempre** ejecuta el script (alias sin colisión) |
> | `wt-setup` | ✅ Igual que `wtenv` |
> | `wt-node` | ✅ Igual que `wtenv` |
> | `wt.exe` | ❌ Windows Terminal (no es nuestro script) |

| Comando | Que hace |
|---|---|
| `wtenv` | Todo de golpe (**Node + Git**) — **recomendado** |
| `wt-setup` / `wt-node` | Igual que `wtenv` |
| `wt` | Igual, pero **solo** con el perfil cargado |
| `wtenv -NoGit` | Solo Node, no toca Git |
| `wtenv -Forzar` | Reinstala aunque ya funcione |
| `wtenv -SoloVerificar` | No instala: solo comprueba y resume |
| `wtenv -SinResumen` | Silencioso, sin el resumen final |
| `wt-info` | Estado corto de Node |
| `wt-git-info` | Estado corto de Git |
| `wt-ayuda` | Imprime el README completo |
| `wt-doc` | Abre este documento en el Bloc de notas |

Si el perfil de PowerShell no esta cargado:

```powershell
powershell -ExecutionPolicy Bypass -File "C:\Users\<usuario>\Documents\Agentes\WorkTrack\wt_setup.ps1"
```

---

## 7.b GIT portable (versionado local)

Git tambien esta bloqueado fuera de `%TEMP%`, asi que vive al lado de Node:

```
%TEMP%\wt-git\MinGit\cmd\git.exe     -> git 2.56.1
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

### TLS: el mismo muro de Netskope

Git intenta dos backends SSL y **los dos fallan**:

| Backend | Error |
|---|---|
| `schannel` | `CRYPT_E_NO_REVOCATION_CHECK` |
| `openssl` | `self-signed certificate in certificate chain (19)` |

**Ya resuelto** en `~/.gitconfig`:

```ini
[http]
    sslBackend = openssl
    sslCAInfo  = %TEMP%\wt-node26\corp-ca.pem
```

Verificado: `git ls-remote https://github.com/git/git.git` funciona.

### Si Git desaparece

```powershell
wt
```

---

## 7.c Hacer que VS Code vea Git

VS Code puede no detectar Git aunque funcione en la terminal. **Ya resuelto**
añadiendo a `%APPDATA%\Code\User\settings.json`:

```json
"git.path": "%TEMP%\\wt-git\\MinGit\\cmd\\git.exe",
"git.enabled": true,
```

> Si sale el boton **"Download Git for Windows"** en Source Control, es que
> VS Code se abrio antes de instalar Git. Dos opciones:
> 1. **Recargar VS Code** (`Ctrl+Shift+P` → `Developer: Reload Window`)
> 2. Verificar que `git.path` existe en `settings.json`

---

## 8. PLAN B - Reparar a mano por la GUI (sin admin)

Si no puedes ejecutar `.ps1`, **la GUI de Variables de entorno hace lo mismo**.
Abre con `Win+R`:

```
rundll32 sysdm.cpl,EditEnvironmentVariables
```

(o Inicio → *Editar las variables de entorno del sistema*)

En **Variables de usuario de <usuario>**:

1. Selecciona `Path` → **Editar...** → **Nuevo** → pega:
   ```
   C:\Users\<usuario>\AppData\Local\Temp\wt-node26\node-v26.14.0-win-x64
   ```
2. **Nuevo...** seis veces, con estos pares Nombre / Valor:

| Nombre | Valor |
|---|---|
| `NODE_HOME` | `...\wt-node26\node-v26.14.0-win-x64` |
| `NODE_EXE` | `...\wt-node26\node-v26.14.0-win-x64\node.exe` |
| `WT_NODE_HOME` | `...\wt-node26\node-v26.14.0-win-x64` |
| `WT_NPM_CLI` | `...\node_modules\npm\bin\npm-cli.js` |
| `WT_NPX_CLI` | `...\node_modules\npm\bin\npx-cli.js` |
| `PLAYWRIGHT_NODEJS_PATH` | `...\node.exe` |

> Las rutas completas las imprime `wt` al final, listas para copiar.

3. **Aceptar** todo y **abrir una terminal nueva**.

> La GUI escribe exactamente lo mismo que `wt`. Sirve para desatascar el equipo
> cuando la ejecución de scripts está restringida.

---

## 9. Mapa del proyecto

| Archivo | Para que sirve |
|---|---|
| `NODE-EMPIEZA-AQUI.md` | **Este documento** — el punto de entrada |
| `wt_setup.ps1` | **DISPARADOR UNICO**: hace todo y resume en consola |
| `instalar_git_sin_admin.ps1` | Instala Git portable (MinGit) en `%TEMP%` |
| `.node-beacon.json` | Version maquina-legible (en el perfil del usuario) |
| `node-env.json` | Descriptor generado con todas las rutas |
| `instalar_node_sin_admin.ps1` | Instala Node portable |
| `configurar_node_global.ps1` | Configura PATH, variables, JSON y esta baliza |
| `wt_baliza.ps1` | Reescribe la baliza sin necesitar Node |
| `wt_node.py` | Descubrimiento + ejecucion desde Python |
| `wt_cert.py` | Exporta la CA de Netskope a un PEM (`python -m wt_cert`) |
| `wt_env.ps1` | Funciones `node` / `npm` / `npx` / `wt` / `wt-detener` |
| `wt_detener.ps1` | **Para y libera** el entorno (mata procesos, borra `%TEMP%\wt-*`) |
| `wt-detener.ps1` | Lanzador universal: funciona desde `cmd.exe` sin el perfil |
| `wt_browser.py` | Playwright usando Edge del sistema |
| `pruebas_worktrack.py` | 6 pruebas de humo |
| `verificar_pdf.py` | Verificador de PDFs |
| `README.md` | Documentacion completa |

---

## 10. `git` no se reconoce como comando

Ya está instalado, pero **esta terminal se abrió antes**. Node y Git anaden su
carpeta al PATH del registro, y eso solo lo ven los procesos **nuevos**.

### Solucion inmediata (sin cerrar nada)

```powershell
powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\wtenv.ps1"
```

Eso carga TODO el entorno en la terminal actual, incluso sin perfil.

### Si tampoco asi

```powershell
& "$env:TEMP\wt-git\MinGit\cmd\git.exe" --version
& "$env:TEMP\wt-node26\node-v26.14.0-win-x64\node.exe" --version
```

### Solucion definitiva

Cierra y abre la terminal. Las nuevas sesiones cargan el perfil automaticamente.

### Verificar que el perfil carga bien

```powershell
Get-Command git, node, wtenv | Select-Object Name, CommandType
```

Todos deben salir como `Function` o `Alias` (nunca `Application` para `wtenv`).

---

## 10.b Terminal abierta antes de instalar: `wtenv` no se reconoce

### Por que pasa

`wtenv` es un **alias** que define el perfil de PowerShell. Si la terminal
se abrio antes de existir el perfil, el alias no está en esa sesión.

### Solucion: lanzador por ruta completa

Hay un **script real** en `%USERPROFILE%\wtenv.ps1` que no depende del perfil:

```powershell
powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\wtenv.ps1"
```

Funciona desde **cualquier carpeta**, sin perfil, sin PATH configurado.

### Si cambiaste el proyecto de sitio

```powershell
$env:WT_PROYECTO = "C:\ruta\al\proyecto"
& "$env:USERPROFILE\wtenv.ps1"
```

### Nota tecnica

Las variables internas de `wt_env.ps1` son **globales** (`$global:WtNodeHome`,
etc.) en vez de `$script:`. Asi sobreviven cuando el archivo se carga con
dot-source desde `wtenv.ps1` y el script temporal termina.

---

## 11. Texto para pegarle a un agente

```
En este equipo Node esta bloqueado por GPO fuera de %TEMP%.

Antes de escribir codigo Node, lee:
  C:\Users\<usuario>\NODE-EMPIEZA-AQUI.md

Arreglo en un comando (si algo falta):
  wt

Reglas obligatorias:
- No uses npm.cmd ni npx.cmd (estan bloqueados).
- Para ejecutar Node usa: python -c "import sys;sys.path.insert(0,r'C:\Users\<usuario>\Documents\Agentes\WorkTrack');from wt_node import run_node;print(run_node(['--version']).stdout)"
- Si necesitas npm: run_npm(["install","paquete"]) desde wt_node.
- Instala paquetes dentro de la carpeta del proyecto, nunca global.
```















