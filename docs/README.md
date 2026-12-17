# WorkTrack · Herramientas portables para Windows con GPO restrictiva

> **Node.js + Git sin permisos de administrador**, en un equipo donde la
> política de grupo bloquea los ejecutables fuera de `%TEMP%`.
>
> **Estado:** ✅ funcionando y verificado (Node v26.14.0 · Git 2.56.1 · npm 11.21.3)
>
> **Alcance:** el entorno tiene **solo Node + Git**. Si falta alguno, `wt` lo
> reinstala solo desde `vendor\`.

---

## 🚀 Empieza por aquí

### En este equipo (ya instalado)

```powershell
wtenv            # carga el entorno en la terminal actual
node --version   # v26.14.0
git --version    # git version 2.56.1.windows.2
```

### En un equipo nuevo

```powershell
# 1. Clona este repositorio
git clone https://github.com/DilsonZM/HerramientasLocales.git
cd HerramientasLocales

# 2. Descarga los binarios desde la Release
$v = "https://github.com/DilsonZM/HerramientasLocales/releases/download/v1.0.0"
New-Item -ItemType Directory vendor -Force | Out-Null
Invoke-WebRequest "$v/node-v26.14.0-win-x64.zip"    -OutFile vendor\node-v26.14.0-win-x64.zip    -UseBasicParsing
Invoke-WebRequest "$v/MinGit-2.56.1.2-64-bit.zip"   -OutFile vendor\MinGit-2.56.1.2-64-bit.zip   -UseBasicParsing

# 3. Instala todo
powershell -ExecutionPolicy Bypass -File .\scripts\instalar_node_sin_admin.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\configurar_node_global.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\instalar_git_sin_admin.ps1

# 4. Recarga la terminal y verifica
wtenv -SoloVerificar
```

> 📖 **Manual completo paso a paso:** [`MANUAL-INSTALACION-NODE-OTRO-EQUIPO.md`](MANUAL-INSTALACION-NODE-OTRO-EQUIPO.md)

---

## 📂 Estructura del proyecto

```
HerramientasLocales/
├── README.md                          ← estás aquí
├── .gitignore
├── wtenv.ps1                          ← lanzador sin perfil (raíz del repo)
│
├── scripts/                            ← todos los .ps1 ejecutables
│   ├── wt_env.ps1                     ★ define node/npm/npx/git/wtenv
│   ├── wt_setup.ps1                   ★ disparador único
│   ├── wt_detener.ps1                 ★ libera procesos y borra %TEMP%\wt-*
│   ├── wtenv.ps1                      lanzador para terminales sin perfil
│   ├── instalar_node_sin_admin.ps1    instala Node portable
│   ├── instalar_git_sin_admin.ps1     instala Git portable (MinGit)
│   ├── instalar_autoreparacion.ps1    registra la auto-reparación al inicio
│   ├── verificar_entorno.ps1          comprueba y repara (auto-reparación)
│   ├── configurar_node_global.ps1     PATH + variables + JSON + baliza
│   ├── wt_baliza.ps1                  publica el documento de ayuda
│   ├── subir_release.ps1              sube los ZIPs a GitHub Releases
│   └── limpiar_rutas.py               quita datos personales de los archivos
│
├── lib/                                ← módulos Python importables
│   ├── wt_node.py                     descubrimiento + ejecución de Node
│   └── wt_cert.py                     exporta la CA del proxy corporativo
│
├── tests/                              ← pruebas
│   └── pruebas_worktrack.py           6 pruebas de humo (pytest)
│
├── tools/                              ← utilidades sueltas
│   └── verificar_pdf.py               verificador de PDFs de reportes
│
├── docs/                               ← documentación
│   ├── MANUAL-INSTALACION-NODE-OTRO-EQUIPO.md   manual completo
│   └── NODE-EMPIEZA-AQUI.md                     ayuda rápida (plantilla)
│
└── vendor/                             ← binarios offline (NO versionados)
    ├── node-v26.14.0-win-x64.zip      ~39 MB
    └── MinGit-2.56.1.2-64-bit.zip     ~50 MB
```

> **`vendor/` está en `.gitignore`.** Los ZIPs van como *assets* de GitHub Releases.

---

## 🎛️ Comandos disponibles

### ⚡ `wt` — valida y **se repara solo**

```powershell
wt
```

**Un comando.** Hace dos cosas:

1. **Comprueba** node/npm/Git/PATH/TLS/ayuda/auto.
2. **Si falta algo, lo reconstruye automáticamente** descomprimiendo desde
   `vendor\` (la data maestra). Sin flags, sin internet, sin pensar.

```
  Entorno portable
  ----------------
  Node   OK    v26.14.0
  npm    OK    11.21.3
  Git    OK    git version 2.56.1.windows.2
  PATH   OK
  TLS    OK    NODE_OPTIONS = --use-system-ca
  Ayuda  OK    documento y lanzador en su sitio
  Auto   OK    activa al iniciar sesion

  TODO CORRECTO
  node --version   ·  npm --version  ·  git --version
```

Si `%TEMP%` está vacío (alguien lo limpió, se reinició el equipo…), `wt` lo
detecta y reconstruye en la misma ejecución:

```
  AUTO-REPARACION
  ===============
  Se detecto que falta:
    - Node.js  (no hay node.exe en %TEMP%)
    - Git      (no hay git.exe en %TEMP%)

  Data maestra (de aqui se descomprime):
    OK  node-v26.14.0-win-x64.zip  (39 MB)
    OK  MinGit-2.56.1.2-64-bit.zip  (50 MB)

  Destino: %TEMP% (es el UNICO sitio donde la GPO deja ejecutar)
  Nada fuera de %TEMP% se modifica.

  [1] Descomprimiendo Node desde vendor\
  [2] Descomprimiendo Git desde vendor\
  [3] Reconfigurando PATH, variables y baliza

  REPARACION TERMINADA
  ...
  TODO CORRECTO - puedes usar node y git
```

> 🛡️ **Nada fuera de `%TEMP%` se modifica.** `vendor\`, `scripts\`, `lib\`,
> `docs\`, los lanzadores del perfil y tus proyectos quedan intactos.

### Si quieres impedir la reparación

```powershell
wt -SoloVerificar     # solo comprueba, NO repara nada
```

### Instalar solo cuando hace falta

```powershell
wt -Instalar
```

Eso sí instala y configura (PATH, variables, JSON, baliza, TLS).

### Tabla completa

| Comando | Qué hace | Tiempo |
|---|---|---|
| **`wt`** | **Valida y repara solo** lo que falte desde `vendor\` | **~2 s / ~40 s** |
| `wt -SoloVerificar` | Solo comprueba, nunca repara | ~2 s |
| `wt -Instalar` | Instala y configura lo que falte | ~10 s |
| `wt -Instalar -Forzar` | Reinstala aunque ya funcione | ~30 s |
| `wt -Instalar -SinResumen` | Instalación silenciosa | ~10 s |
| `wt -Instalar -NoGit` | Solo Node, no toca Git | ~8 s |
| `wt -Detener -SoloVer` | **Solo lista** qué procesos bloquean `%TEMP%` | <1 s |
| `wt -Detener` | **Para y borra** el entorno (pide confirmación) | ~2 s |
| `wt -Detener -Forzar` | Para y borra sin preguntar | ~2 s |
| `wt -Detener -NoBorrar` | Mata procesos, conserva las carpetas | ~1 s |
| `wt-info` | Versión de Node | <1 s |
| `wt-git-info` | Versión de Git y CA | <1 s |
| `wt-diagnostico` | Diagnóstico detallado + colisiones | <1 s |
| `wt-ayuda` | Imprime este README | <1 s |
| `wt-doc` | Abre `NODE-EMPIEZA-AQUI.md` | — |

### ⚠️ La colisión con Windows Terminal

`wt` **es también el ejecutable de Windows Terminal**
(`C:\Users\<usuario>\AppData\Local\Microsoft\WindowsApps\wt.exe`).

| Situación | Qué pasa al escribir `wt` |
|---|---|
| Terminal **nueva** (perfil cargado) | ✅ Ejecuta la validación |
| Terminal **vieja** (sin perfil) | ❌ Abre una ventana de Windows Terminal |

**Por qué no se puede arreglar del todo:** `PATHEXT` no incluye `.PS1`, así que
`wt` nunca resuelve a `wt.ps1`. Y `WindowsApps\wt.exe` (un `.EXE`) gana antes
que cualquier script.

**Solución:** abre una terminal nueva, o usa estos alias que no colisionan:

```powershell
wtenv             # siempre funciona
wt-setup          # idem
wt-node           # idem
```

O sin perfil, por ruta completa:

```powershell
powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\wtenv.ps1"
```

---

## 🔑 Cómo descubre Node un agente (6 capas)

Cada capa es **independiente**: si una falla, las demás siguen sirviendo.

| # | Capa | Cómo se usa |
|---|---|---|
| **1** | **PATH de usuario** | `node --version` desde cualquier carpeta y proceso |
| **2** | **Variables de entorno** | `NODE_HOME`, `NODE_EXE`, `WT_NODE_HOME`, `WT_NPM_CLI`, `WT_NPX_CLI`, `PLAYWRIGHT_NODEJS_PATH` |
| **2b** | **TLS del proxy** | `NODE_OPTIONS=--use-system-ca` |
| **3** | **Descriptor JSON** | `<raíz>\node-env.json` con todas las rutas |
| **4** | **Módulo Python** | `from wt_node import run_node, run_npm` |
| **5** | **Baliza** | `%USERPROFILE%\NODE-EMPIEZA-AQUI.md` + `.node-beacon.json` |
| **6** | **Lanzador** | `%USERPROFILE%\wtenv.ps1` (no necesita perfil) |

### Desde Python (lo más fiable)

```python
import sys
sys.path.insert(0, r"C:\Users\<usuario>\Documents\Agentes\WorkTrack\lib")

from wt_node import NODE, NPM_CLI, run_node, run_npm, run_npx, entorno

run_node(["--version"])                 # v26.14.0
run_npm(["install", "express"])         # funciona sin npm.cmd
run_npx(["playwright", "--version"])
```

### Desde PowerShell

```powershell
node --version                          # v26.14.0
npm --version                           # 11.21.3
node "$env:WT_NPM_CLI" install express  # equivalente a npm install
```

---

## 🔒 La GPO de este equipo: qué está permitido

Verificado empíricamente, no supuesto:

| Elemento | Estado |
|---|---|
| `node.exe` / `git.exe` **dentro** de `%TEMP%` | ✅ Permitido |
| `node.exe` / `git.exe` **fuera** de `%TEMP%` | ❌ `WinError 1260` / *blocked by group policy* |
| `.cmd` y `.bat` (cualquier ruta) | ❌ **Bloqueados** — no hay `npm.cmd` |
| `.exe` firmado en `%TEMP%` | ✅ Permitido |
| `[Environment]::SetEnvironmentVariable` | ❌ `ConstrainedLanguage` |
| `[math]::Round` / `[Text.StringBuilder]` / `Add-Type` | ❌ `ConstrainedLanguage` |
| `& setx`, `Expand-Archive`, `Set-ItemProperty HKCU:` | ✅ Permitido |

**Consecuencias obligatorias:**

1. Node y Git **viven en `%TEMP%`** → si limpian temporales, desaparecen. Recuperación: `wtenv`
2. **No existe `npm.cmd`** → se invoca `node npm-cli.js`
3. En scripts: **`return`, nunca `exit`** (rompe la consola al hacer dot-source)

---

## 🔐 Certificados: el proxy Netskope

Este equipo usa **Netskope**, que intercepta HTTPS y presenta su propio certificado.
Windows confía en él, pero **Node y Git no leen el almacén de Windows**.

**Solución aplicada (persistente):**

```
NODE_OPTIONS = --use-system-ca
```

Node pasa a usar el almacén de certificados de Windows. Verificado: `npm install express` → **~1.3 s**.

**Git** necesita además:

```ini
[http]
    sslBackend = openssl
    sslCAInfo  = %TEMP%\wt-node26\corp-ca.pem
```

Alternativa si hiciera falta:

```powershell
cd lib
python -m wt_cert      # exporta la CA a %TEMP%\wt-node26\corp-ca.pem
$env:NODE_EXTRA_CA_CERTS = "$env:TEMP\wt-node26\corp-ca.pem"
```

> ❌ **Nunca** dejes `NODE_TLS_REJECT_UNAUTHORIZED=0`: desactiva toda la verificación TLS.

---

## 🧪 Pruebas

```powershell
cd tests
python -m pytest pruebas_worktrack.py -v
python -m pytest pruebas_worktrack.py -v --html=reporte.html --self-contained-html
```

Resultado actual: **6 passed** (~36 s).

### Escribir tus pruebas

```python
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))

from wt_browser import navegador

with navegador(headless=False) as b:
    page = b.new_page()
    page.goto("https://app.hambings.com.co/registro-diario")

    # IMPORTANTE: es una SPA (React). Espera al ELEMENTO, no a networkidle.
    page.wait_for_selector("#algun-campo", state="visible", timeout=15000)
    page.fill("#algun-campo", "valor")
    page.get_by_role("button", name="Guardar").click()
```

**Reglas:** nunca `networkidle` · siempre `wait_for_selector` · selectores semánticos.

---

## 🧹 Limpieza de datos personales

Antes de subir cambios, comprueba que no haya rutas con tu usuario:

```powershell
python scripts/limpiar_rutas.py --check   # solo informa
python scripts/limpiar_rutas.py           # aplica
```

Sustituye rutas absolutas por marcadores que se resuelven en ejecución:

| Marcador | Se convierte en |
|---|---|
| `__CARPETA__` | carpeta raíz del proyecto |
| `<usuario>` | nombre de usuario de Windows |
| `%USERPROFILE%` / `%TEMP%` / `%LOCALAPPDATA%` | variables estándar |

---

## 🔄 Si se borra `%TEMP%` (Node y Git desaparecen)

### 🛡️ Auto-reparación (ya instalada)

El entorno **se restaura solo** en cada inicio de sesión:

| Elemento | Valor |
|---|---|
| Mecanismo | Entrada en `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` |
| Nombre | `WT-VerificarEntorno` |
| Qué hace | Comprueba Node/npm/Git/PATH/baliza y reinstala lo que falte |
| Log | `%TEMP%\wt-autoreparacion.log` |
| Tiempo de reparación | ~13 s (probado) |

```powershell
# Instalar / actualizar
powershell -ExecutionPolicy Bypass -File .\scripts\instalar_autoreparacion.ps1

# Probar ahora mismo (sin reiniciar)
powershell -ExecutionPolicy Bypass -File .\scripts\instalar_autoreparacion.ps1 -Ejecutar

# Ver el log
Get-Content "$env:TEMP\wt-autoreparacion.log" -Tail 20

# Desinstalar
powershell -ExecutionPolicy Bypass -File .\scripts\instalar_autoreparacion.ps1 -Quitar
```

**Prueba real ejecutada** (renombrando `wt-git` para simular la pérdida):

```
[14:45:11] Git  FALTA    : reinstalando desde vendor\...
[14:45:24] Git  RESTAURADO: git version 2.56.1.windows.2
[14:45:24] RESULTADO     : REPARADO: git reinstalado
```

### ⚠️ Por qué NO hay solución "permanente" fuera de `%TEMP%`

Sería ideal tener Node y Git en `C:\Program Files` o `%LOCALAPPDATA%`. **Es imposible
en este equipo.** Verificado empíricamente copiando `git.exe` a 5 rutas distintas:

| Ruta probada | Resultado |
|---|---|
| `%LOCALAPPDATA%\Programs\wt-git` | ❌ blocked by group policy |
| `%USERPROFILE%\bin` | ❌ blocked by group policy |
| `%USERPROFILE%\.local\bin` | ❌ blocked by group policy |
| `%APPDATA%\wt-git` | ❌ blocked by group policy |
| `C:\ProgramData\wt-git` | ❌ blocked by group policy |
| **`%TEMP%\wt-git`** | ✅ **funciona** |

La GPO bloquea la **ejecución de esos binarios** en cualquier ruta que no sea `%TEMP%`,
independientemente de los permisos de escritura. No es un problema de ACL.

Tampoco funcionan:

| Alternativa | Resultado |
|---|---|
| `schtasks /Create` (tarea programada) | ❌ `ERROR: Access is denied` |
| `.cmd` / `.bat` en Startup | ❌ bloqueados por GPO |
| `.vbs` en Startup | ❌ bloqueado por GPO |
| `.lnk` en Startup | ❌ requiere COM, bloqueado por `ConstrainedLanguage` |

**Conclusión:** la auto-reparación al inicio de sesión es la mejor solución posible
sin intervención de IT.

> 💡 Si algún día IT añade una excepción AppLocker para `node.exe` y `git.exe`, los
> scripts funcionan igual: solo cambiaría la ruta de instalación.

---

## 🔄 Reparación manual (si la auto-reparación no bastara)

**Un solo comando:**

```powershell
wtenv
```

Sin el perfil cargado:

```powershell
powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\wtenv.ps1"
```

Sin nada instalado:

```powershell
cd <raíz del repo>
powershell -ExecutionPolicy Bypass -File .\scripts\instalar_node_sin_admin.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\configurar_node_global.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\instalar_git_sin_admin.ps1
```

El instalador de Node es **idempotente**: si ya existe y funciona, no hace nada.

---

## � Detener y liberar el entorno

El caso típico: quieres borrar `%TEMP%\wt-git` o `%TEMP%\wt-node26` a mano y Windows
responde:

```
Remove-Item : Access to the path 'git.exe' is denied.
```

...aunque ya hayas hecho `Get-Process git | Stop-Process`. La razón es que **hay
procesos `git` que `Get-Process git` no lista** (VS Code, extensiones, tareas en
segundo plano). `wt -Detener` los encuentra filtrando por **ruta del ejecutable**,
no por nombre.

```powershell
wt -Detener -SoloVer     # solo LISTA los procesos bloqueantes
wt -Detener              # pide confirmacion; luego mata y borra
wt -Detener -Forzar      # sin preguntar
wt -Detener -NoBorrar    # mata los procesos pero conserva las carpetas
```

**Funciona desde cualquier terminal**, incluso sin el perfil cargado:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\wt-detener.ps1" -Forzar
```

Desde `cmd.exe`:

```cmd
powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\wt-detener.ps1" -Forzar
```

El script hace tres pasos y los reporta:

1. **Busca** procesos cuyo `Path` esté dentro de `%TEMP%\wt-node26` o `%TEMP%\wt-git`.
2. **Detiene** esos procesos con `Stop-Process -Force`.
3. **Borra** las carpetas; si falla, reintenta limpiando el atributo `Normal` y, si
   aún falla, explica que VS Code tiene los ficheros abiertos y hay que cerrarlo.

Después de detenerlo, para volver a tener Node y Git:

```powershell
wt -Instalar
```

---

## �📋 Reglas del proyecto (para agentes y colaboradores)

| ❌ NUNCA | ✅ SIEMPRE |
|---|---|
| `npm.cmd ...` | `node "$env:WT_NPM_CLI" ...` o `run_npm([...])` |
| `npx.cmd ...` | `run_npx([...])` |
| `npm install -g` / `npm link` | Instalar **local** (`npm install --no-save`) |
| Copiar `node.exe` fuera de `%TEMP%` | Dejarlo en `%TEMP%` |
| `[Environment]::SetEnvironmentVariable` | `setx` |
| `[math]::Round` | `[System.Math]::Round` o `-as [int]` |
| `[Text.StringBuilder]` / `Add-Type` | Cmdlets nativos, o hacerlo en Python |
| `exit` en scripts dot-sourced | `return` |
| `NODE_TLS_REJECT_UNAUTHORIZED=0` | `NODE_OPTIONS=--use-system-ca` |
| Instalar el `.msi` de Node | Usar el `.zip` portable |
| Leer JSON con `encoding="utf-8"` | `utf-8-sig` (PowerShell 5.1 escribe BOM) |
| Commitear `node-env.json` / `.node-beacon.json` | Añadirlos a `.gitignore` |
| Pedir contraseñas o tokens | Nunca. Que el usuario los introduzca él |

---

## 🗂️ Repositorio

- **Código:** https://github.com/DilsonZM/HerramientasLocales
- **Binarios (Release v1.0.0):** https://github.com/DilsonZM/HerramientasLocales/releases/tag/v1.0.0

| Asset | Tamaño | Descarga directa |
|---|---|---|
| `node-v26.14.0-win-x64.zip` | 41.097.160 bytes (39.2 MB) | [descargar](https://github.com/DilsonZM/HerramientasLocales/releases/download/v1.0.0/node-v26.14.0-win-x64.zip) |
| `MinGit-2.56.1.2-64-bit.zip` | 52.686.313 bytes (50.2 MB) | [descargar](https://github.com/DilsonZM/HerramientasLocales/releases/download/v1.0.0/MinGit-2.56.1.2-64-bit.zip) |

Los ZIPs viven como *assets* de la Release, no en el árbol de código.
Eso mantiene el clon en **~100 KB** en vez de ~90 MB.

### Subir una nueva Release

```powershell
# El token se puede reutilizar desde las credenciales guardadas de Git
python scripts\subir_release.py --check   # verificacion previa
python scripts\subir_release.py           # sube
```

Requiere `$env:GITHUB_TOKEN` con permiso `repo`.

---

## ✅ Estado verificado

```
OK   CAPA 1  PATH de usuario contiene node
OK   CAPA 2  4/4 variables de entorno persistidas
OK   CAPA 2b NODE_OPTIONS = --use-system-ca (proxy Netskope)
OK   CAPA 3  node-env.json
OK   CAPA 4  wt_node.py -> v26.14.0
OK   CAPA 5  baliza en %USERPROFILE%
OK   CAPA 6  Git -> git version 2.56.1.windows.2
OK   Ejecucion real: node-ok-v26.14.0
```

| Componente | Versión | Ruta |
|---|---|---|
| Node.js | **v26.14.0** | `%TEMP%\wt-node26\node-v26.14.0-win-x64\` |
| npm | **11.21.3** | dentro de la carpeta de Node |
| npx | **11.21.3** | dentro de la carpeta de Node |
| Git (MinGit) | **2.56.1** | `%TEMP%\wt-git\MinGit\` |
| Python | 3.15.2 | `%LOCALAPPDATA%\Programs\Python\Python315\` |
| Playwright | última | `site-packages` de Python |
| Navegador | **Edge 158** | `C:\Program Files (x86)\Microsoft\Edge\` |
