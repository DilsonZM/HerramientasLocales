"""
wt_node - Descubrimiento de Node.js portable para agentes y scripts.

Este modulo resuelve: "¿como sabe otro agente donde esta Node?"

Uso basico:
    from wt_node import NODE, NPM_CLI, NPX_CLI, NODE_HOME, info

    print(NODE)          # C:\\...\\node.exe
    subprocess.run([NODE, "--version"])

Uso comodo (funciones listas):
    from wt_node import run_node, run_npm, run_npx

    run_node(["--version"])
    run_npm(["install", "express"])
    run_npx(["playwright", "--version"])

Contexto del equipo:
    La politica de grupo (GPO) bloquea node.exe, .cmd y .bat fuera de %TEMP%,
    por lo que Node se instala de forma portable dentro de %TEMP%.
    Este modulo lo localiza sin depender del PATH.
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

__all__ = [
    "NODE",
    "NPM_CLI",
    "NPX_CLI",
    "NODE_HOME",
    "encontrar_node",
    "info",
    "run_node",
    "run_npm",
    "run_npx",
    "entorno",
    "baliza",
]
_TEMP = Path(os.environ.get("TEMP") or os.environ.get("TMP") or "")
_AQUI = Path(__file__).resolve().parent


def baliza() -> dict:
    """Lee la baliza (.node-beacon.json) y devuelve su contenido.

    La baliza la publica wt_baliza.ps1 en rutas fijas y sirve para que un
    agente que no encuentra Node sepa donde esta todo sin adivinar.
    """
    candidatos = [
        _AQUI / ".node-beacon.json",
        _TEMP / "wt-node26" / ".node-beacon.json",
        _TEMP / "wt-node-global" / ".node-beacon.json",
    ]
    perfil = os.environ.get("USERPROFILE")
    if perfil:
        candidatos.insert(0, Path(perfil) / ".node-beacon.json")

    for c in candidatos:
        try:
            if c.is_file():
                return json.loads(c.read_text(encoding="utf-8-sig"))
        except Exception:
            pass
    return {}


def _ruta_documentacion() -> str | None:
    """Ruta del documento de ayuda que ve un humano o un agente."""
    datos = baliza()
    doc = datos.get("documento_principal")
    if doc and Path(doc).is_file():
        return doc
    for c in (_AQUI / "NODE-EMPIEZA-AQUI.md",
              Path(os.environ.get("USERPROFILE", "")) / "NODE-EMPIEZA-AQUI.md"):
        if c.is_file():
            return str(c)
    return None


def _candidatos() -> list[Path]:
    """Todas las carpetas donde puede estar Node."""
    rutas: list[Path] = []

    # 1. Variables de entorno (mas fiable si estan definidas)
    for var in ("WT_NODE_HOME", "NODE_HOME"):
        valor = os.environ.get(var)
        if valor:
            rutas.append(Path(valor))

    # 2. Descriptor JSON publicado por configurar_node_global.ps1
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

    # 3. Rutas conocidas
    rutas += [
        _TEMP / "wt-node26" / "node-v26.14.0-win-x64",
        _TEMP / "wt-node-global" / "node-v26.14.0-win-x64",
    ]

    # 4. Exe suelto copiado de emergencia
    suelto = _TEMP / "wtnode.exe"
    if suelto.is_file():
        return [suelto.parent]

    return rutas


def encontrar_node() -> Path:
    """Devuelve la ruta a node.exe. Lanza RuntimeError si no lo encuentra."""
    # Variable directa (la usa Playwright)
    directa = os.environ.get("PLAYWRIGHT_NODEJS_PATH")
    if directa and Path(directa).is_file():
        return Path(directa)

    for carpeta in _candidatos():
        exe = carpeta / "node.exe"
        if exe.is_file():
            return exe

    # Busqueda por patron como ultimo recurso
    for patron in ("wt-node*/**/node.exe", "wtnode.exe"):
        for hallado in _TEMP.glob(patron):
            return hallado

    raise RuntimeError(
        "Node no encontrado.\n"
        f"  Lee esto: {_ruta_documentacion() or 'NODE-EMPIEZA-AQUI.md'}\n"
        "  En este equipo Node solo puede ejecutarse dentro de %TEMP%.\n"
        "  Reinstala con:\n"
        "    powershell -ExecutionPolicy Bypass -File .\\instalar_node_sin_admin.ps1\n"
        "    powershell -ExecutionPolicy Bypass -File .\\configurar_node_global.ps1"
    )


NODE: Path = encontrar_node()
NODE_HOME: Path = NODE.parent
NPM_CLI: Path = NODE_HOME / "node_modules" / "npm" / "bin" / "npm-cli.js"
NPX_CLI: Path = NODE_HOME / "node_modules" / "npm" / "bin" / "npx-cli.js"


def entorno() -> dict[str, str]:
    """Variables de entorno necesarias, listas para pasar a subprocess."""
    env = os.environ.copy()
    env["PLAYWRIGHT_NODEJS_PATH"] = str(NODE)
    env["WT_NODE_HOME"] = str(NODE_HOME)
    env["WT_NPM_CLI"] = str(NPM_CLI)
    # Node al frente del PATH para que los hijos lo encuentren
    env["PATH"] = f"{NODE_HOME}{os.pathsep}" + env.get("PATH", "")

    # TLS: el proxy corporativo (Netskope) intercepta HTTPS con su propia CA.
    # --use-system-ca hace que Node confie en el almacen de Windows.
    opts = env.get("NODE_OPTIONS", "")
    if "--use-system-ca" not in opts:
        env["NODE_OPTIONS"] = ("--use-system-ca " + opts).strip()

    return env


def _ejecutar(args: list[str], **kwargs) -> subprocess.CompletedProcess:
    kwargs.setdefault("env", entorno())
    kwargs.setdefault("text", True)
    kwargs.setdefault("capture_output", True)
    return subprocess.run(args, **kwargs)


def run_node(args: list[str], **kwargs) -> subprocess.CompletedProcess:
    """Ejecuta node con los argumentos dados."""
    return _ejecutar([str(NODE), *args], **kwargs)


def run_npm(args: list[str], **kwargs) -> subprocess.CompletedProcess:
    """Ejecuta npm (via node + npm-cli.js, porque npm.cmd esta bloqueado)."""
    if not NPM_CLI.is_file():
        raise RuntimeError(f"npm-cli.js no encontrado en {NPM_CLI}")
    return _ejecutar([str(NODE), str(NPM_CLI), *args], **kwargs)


def run_npx(args: list[str], **kwargs) -> subprocess.CompletedProcess:
    """Ejecuta npx (via node + npx-cli.js)."""
    if NPX_CLI.is_file():
        return _ejecutar([str(NODE), str(NPX_CLI), *args], **kwargs)
    # Fallback: npm exec
    return run_npm(["exec", "--", *args], **kwargs)


def info() -> str:
    """Resumen legible del entorno."""
    def ver(cmd: list[str]) -> str:
        try:
            r = _ejecutar(cmd)
            return (r.stdout or r.stderr or "?").strip()
        except Exception as e:
            return f"error: {e}"

    lineas = [
        "",
        "  wt_node - entorno Node portable",
        "  -------------------------------",
        f"  node   : {ver([str(NODE), '--version'])}",
        f"  npm    : {ver([str(NODE), str(NPM_CLI), '--version'])}",
        f"  home   : {NODE_HOME}",
        f"  exe    : {NODE}",
    ]

    doc = _ruta_documentacion()
    if doc:
        lineas.append(f"  ayuda  : {doc}")
    lineas.append("")
    return "\n".join(lineas)


if __name__ == "__main__":
    print(info())
    # Verificacion rapida
    print("  Verificacion:")
    r = run_node(["-e", "console.log('  node dice: OK ' + process.version)"])
    print(r.stdout.rstrip() or r.stderr)
