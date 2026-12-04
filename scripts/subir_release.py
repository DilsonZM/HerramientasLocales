"""
subir_release.py - Crea la GitHub Release y sube los ZIPs como assets.

Ventajas frente a la version PowerShell:
  - No sufre las restricciones de ConstrainedLanguage
  - Sube archivos grandes con streaming (no carga 90 MB en memoria)
  - Reanuda si un asset ya existe

REQUISITO: variable de entorno GITHUB_TOKEN.

Uso:
    python scripts/subir_release.py
    python scripts/subir_release.py --tag v1.0.0
    python scripts/subir_release.py --check        # solo verifica, no sube
"""
from __future__ import annotations

import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
VENDOR = RAIZ / "vendor"

OWNER = "DilsonZM"
REPO = "HerramientasLocales"
TAG = "v1.0.0"
TITULO = "Node v26.14.0 + MinGit 2.56.1 portable (Windows GPO)"

ASSETS = [
    "node-v26.14.0-win-x64.zip",
    "MinGit-2.56.1.2-64-bit.zip",
]

CUERPO = """## Herramientas portables para Windows con GPO restrictiva

Binarios listos para usar con los scripts de este repositorio.
Node y Git **no** se versionan en el codigo: van aqui como assets.

| Asset | Version | Uso |
|---|---|---|
| `node-v26.14.0-win-x64.zip` | Node.js **v26.14.0** (npm 11.21.3) | Extraer en `%TEMP%\\wt-node26\\` |
| `MinGit-2.56.1.2-64-bit.zip` | Git **2.56.1** | Extraer en `%TEMP%\\wt-git\\` |

### Instalacion automatica

```powershell
cd C:\\Users\\<usuario>\\Documents\\Agentes\\WorkTrack
powershell -ExecutionPolicy Bypass -File .\\scripts\\instalar_node_sin_admin.ps1
powershell -ExecutionPolicy Bypass -File .\\scripts\\configurar_node_global.ps1
powershell -ExecutionPolicy Bypass -File .\\scripts\\instalar_git_sin_admin.ps1
```

Los scripts detectan el ZIP en `vendor\\` o en `%TEMP%`.

Ver `docs/MANUAL-INSTALACION-NODE-OTRO-EQUIPO.md` para el paso a paso completo.
"""

API = "https://api.github.com"


def token() -> str:
    t = os.environ.get("GITHUB_TOKEN", "").strip()
    if not t:
        print()
        print("  [X] Falta GITHUB_TOKEN en esta sesion.")
        print()
        print('      $env:GITHUB_TOKEN = "ghp_TU_TOKEN"')
        print()
        sys.exit(1)
    return t


def cabeceras(t: str, json_body: bool = True) -> dict:
    h = {
        "Authorization": f"Bearer {t}",
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
        "User-Agent": "wt-subir-release",
    }
    if json_body:
        h["Content-Type"] = "application/json"
    return h


def pedir(metodo: str, url: str, t: str, cuerpo: dict | None = None) -> dict:
    datos = json.dumps(cuerpo).encode() if cuerpo is not None else None
    req = urllib.request.Request(url, data=datos, headers=cabeceras(t), method=metodo)
    with urllib.request.urlopen(req, timeout=60) as r:
        texto = r.read().decode()
        return json.loads(texto) if texto.strip() else {}


def subir_asset(url_upload: str, ruta: Path, t: str) -> dict:
    """Sube un archivo con streaming (sin cargarlo entero en memoria)."""
    tam = ruta.stat().st_size
    url = f"{url_upload}?name={urllib.parse.quote(ruta.name)}"

    h = cabeceras(t, json_body=False)
    h["Content-Type"] = "application/zip"
    h["Content-Length"] = str(tam)

    with open(ruta, "rb") as f:
        req = urllib.request.Request(url, data=f, headers=h, method="POST")
        with urllib.request.urlopen(req, timeout=900) as r:
            return json.loads(r.read().decode())


def main() -> int:
    solo_check = "--check" in sys.argv
    tag = TAG
    for i, a in enumerate(sys.argv):
        if a == "--tag" and i + 1 < len(sys.argv):
            tag = sys.argv[i + 1]

    t = token()

    print()
    print("  ===============================================")
    print("   GitHub Release con los binarios portables")
    print("  ===============================================")
    print(f"  Repo  : {OWNER}/{REPO}")
    print(f"  Tag   : {tag}")
    print(f"  Modo  : {'SOLO COMPROBAR' if solo_check else 'SUBIR'}")
    print()

    # --- 1. Verificar token y repo ---------------------------------------
    print("[1/5] Verificando token...")
    try:
        u = pedir("GET", f"{API}/user", t)
        print(f"      Autenticado como: {u['login']}")
    except urllib.error.HTTPError as e:
        print(f"      [X] Token invalido ({e.code}): {e.reason}")
        return 1

    print("[2/5] Verificando repositorio...")
    try:
        repo = pedir("GET", f"{API}/repos/{OWNER}/{REPO}", t)
        print(f"      OK: {repo['full_name']} (privado={repo['private']})")
    except urllib.error.HTTPError as e:
        print(f"      [X] Repo no accesible ({e.code}): {e.reason}")
        return 1

    # --- 2. Localizar los ZIPs -------------------------------------------
    print("[3/5] Localizando binarios...")
    archivos = []
    for nombre in ASSETS:
        ruta = VENDOR / nombre
        if ruta.is_file():
            mb = ruta.stat().st_size / (1024 * 1024)
            print(f"      [OK] {nombre}  ({mb:.1f} MB)")
            archivos.append(ruta)
        else:
            print(f"      [!!] No encontrado: {ruta}")

    if not archivos:
        print()
        print("  [X] No hay ningun ZIP que subir.")
        print(f"      Colocalos en: {VENDOR}")
        return 1

    if solo_check:
        print()
        print("  Comprobacion completada. Nada subido (--check).")
        print()
        return 0

    # --- 3. Crear o reutilizar la release --------------------------------
    print("[4/5] Creando/verificando la release...")
    release = None
    try:
        release = pedir("GET", f"{API}/repos/{OWNER}/{REPO}/releases/tags/{tag}", t)
        print(f"      Ya existe (id={release['id']})")
    except urllib.error.HTTPError as e:
        if e.code != 404:
            print(f"      [X] Error consultando: {e.code}")
            return 1
        try:
            release = pedir(
                "POST",
                f"{API}/repos/{OWNER}/{REPO}/releases",
                t,
                {
                    "tag_name": tag,
                    "name": TITULO,
                    "body": CUERPO,
                    "draft": False,
                    "prerelease": False,
                },
            )
            print(f"      Release {tag} creada (id={release['id']})")
        except urllib.error.HTTPError as e2:
            print(f"      [X] No se pudo crear ({e2.code}): {e2.reason}")
            print(f"          {e2.read().decode()[:300]}")
            return 1

    # --- 4. Subir los assets ---------------------------------------------
    print("[5/5] Subiendo assets...")
    existentes = {a["name"] for a in release.get("assets", [])}
    url_upload = release["upload_url"].split("{")[0]

    for ruta in archivos:
        if ruta.name in existentes:
            print(f"      [=] Ya existe: {ruta.name}")
            continue
        mb = ruta.stat().st_size / (1024 * 1024)
        print(f"      Subiendo {ruta.name} ({mb:.1f} MB)...", end="", flush=True)
        try:
            asset = subir_asset(url_upload, ruta, t)
            print(f" OK ({asset['size']:,} bytes)")
        except urllib.error.HTTPError as e:
            print(f" FALLO ({e.code}) {e.reason}")
            print(f"        {e.read().decode()[:200]}")

    # --- Resumen ---------------------------------------------------------
    print()
    try:
        final = pedir("GET", f"{API}/repos/{OWNER}/{REPO}/releases/{release['id']}/assets", t)
        print("  Assets en la release:")
        for a in final:
            print(f"    {a['name']:<35} {a['size']:>12,} bytes")
    except Exception:
        pass

    print()
    print("  ===============================================")
    print("   LISTO")
    print("  ===============================================")
    print(f"  Release : https://github.com/{OWNER}/{REPO}/releases/tag/{tag}")
    print(f"  Codigo  : https://github.com/{OWNER}/{REPO}")
    print()
    print("  Recuerda quitar el token de la sesion:")
    print("    Remove-Item Env:\\GITHUB_TOKEN")
    print()
    return 0


if __name__ == "__main__":
    sys.exit(main())
