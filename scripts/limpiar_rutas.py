"""
limpiar_rutas.py - Sustituye rutas absolutas con nombre de usuario por marcadores.

Uso:
    python limpiar_rutas.py             # aplica cambios
    python limpiar_rutas.py --check     # solo informa, no modifica

Marcadores:
    __CARPETA__     -> se sustituye en tiempo de ejecucion por la carpeta real
    <usuario>       -> el nombre de usuario de Windows
    %USERPROFILE%   -> variable de entorno estandar
    %TEMP%          -> variable de entorno estandar
    %LOCALAPPDATA%  -> variable de entorno estandar
"""
from __future__ import annotations

import os
import re
import sys
from pathlib import Path

AQUI = Path(__file__).resolve().parent
RAIZ = AQUI.parent   # <proyecto>\scripts -> <proyecto>

# Archivos versionados que DEBEN quedar sin datos personales (rutas relativas a RAIZ)
OBJETIVO = [
    "docs/NODE-EMPIEZA-AQUI.md",
    "docs/README.md",
    "docs/MANUAL-INSTALACION-NODE-OTRO-EQUIPO.md",
    "scripts/wt_baliza.ps1",
    "scripts/wt_env.ps1",
    "scripts/wt_setup.ps1",
    "scripts/wtenv.ps1",
    "scripts/configurar_node_global.ps1",
    "scripts/instalar_git_sin_admin.ps1",
    "scripts/instalar_node_sin_admin.ps1",
    "scripts/subir_release.ps1",
    "scripts/limpiar_rutas.py",
    "lib/wt_node.py",
    "lib/wt_cert.py",
    "lib/wt_browser.py",
    "tests/pruebas_worktrack.py",
    "tools/verificar_pdf.py",
]

# Archivos GENERADOS: no se tocan (estan en .gitignore)
GENERADOS = {".node-beacon.json", "node-env.json", "LEEME-NODE.txt"}


def reglas(usuario: str, carpeta: str) -> list[tuple[str, str]]:
    """Pares (patron_regex, reemplazo) a aplicar."""
    u = re.escape(usuario)
    c = re.escape(carpeta)
    c_fwd = re.escape(carpeta.replace("\\", "/"))
    return [
        # Rutas completas a la carpeta del proyecto -> __CARPETA__
        (rf"C:\\\\Users\\\\{u}\\\\Documents\\\\Agentes\\\\WorkTrack", "__CARPETA__"),
        (rf"C:/Users/{u}/Documents/Agentes/WorkTrack", "__CARPETA__"),
        # Rutas a %TEMP% y %LOCALAPPDATA%
        (rf"C:\\\\Users\\\\{u}\\\\AppData\\\\Local\\\\Temp", "%TEMP%"),
        (rf"C:\\\\Users\\\\{u}\\\\AppData\\\\Local", "%LOCALAPPDATA%"),
        (rf"C:/Users/{u}/AppData/Local/Temp", "%TEMP%"),
        (rf"C:/Users/{u}/AppData/Local", "%LOCALAPPDATA%"),
        # Perfil del usuario
        (rf"C:\\\\Users\\\\{u}\\\\NODE-EMPIEZA-AQUI", r"%USERPROFILE%\\NODE-EMPIEZA-AQUI"),
        (rf"C:\\\\Users\\\\{u}\\\\LEEME-NODE", r"%USERPROFILE%\\LEEME-NODE"),
        (rf"C:\\\\Users\\\\{u}\\\\Documents", r"%USERPROFILE%\\Documents"),
        (rf"C:\\\\Users\\\\{u}", "%USERPROFILE%"),
        (rf"C:/Users/{u}", "%USERPROFILE%"),
        # Variable de Windows con el nombre de usuario
        (rf"Variables de usuario de {u}", "Variables de usuario de <usuario>"),
        # Cualquier resto suelto
        (rf"\b{u}\b", "<usuario>"),
    ]


def limpiar_texto(texto: str, usuario: str, carpeta: str) -> tuple[str, int]:
    total = 0
    for patron, repl in reglas(usuario, carpeta):
        texto, n = re.subn(patron, repl, texto)
        total += n
    return texto, total


def main() -> int:
    solo_check = "--check" in sys.argv
    usuario = os.environ.get("USERNAME") or os.environ.get("USER") or ""
    carpeta = str(RAIZ)

    print()
    print("  limpiar_rutas - quitar datos personales de los archivos versionados")
    print("  ------------------------------------------------------------------")
    print(f"  usuario : {usuario}")
    print(f"  carpeta : {carpeta}")
    print(f"  modo    : {'SOLO COMPROBAR' if solo_check else 'APLICAR'}")
    print()

    total_global = 0
    for nombre in OBJETIVO:
        f = RAIZ / nombre
        if not f.is_file():
            continue
        original = f.read_text(encoding="utf-8")
        limpio, n = limpiar_texto(original, usuario, carpeta)
        if n > 0:
            estado = "OK" if solo_check else "LIMPIADO"
            print(f"  [{estado:8}] {nombre:42} {n:3} sustituciones")
            if not solo_check:
                f.write_text(limpio, encoding="utf-8")
            total_global += n

    print()
    print(f"  TOTAL: {total_global} sustituciones")
    if total_global == 0:
        print("  Todo limpio: no hay datos personales en los archivos versionados.")
    print()
    return 0


if __name__ == "__main__":
    sys.exit(main())
