"""
Arranque comun de Playwright para este equipo (Windows con GPO restrictiva).

IMPORTANTE: en este equipo `node.exe` esta bloqueado por politica de grupo
excepto dentro de %TEMP%. Este modulo prepara lo necesario para poder usar
Playwright con el Microsoft Edge del sistema.

Uso:
    from wt_browser import navegador

    with navegador() as b:
        page = b.new_page()
        page.goto("https://app.hambings.com.co")
"""
from __future__ import annotations

import os
import shutil
import sys
from contextlib import contextmanager
from pathlib import Path

EDGE_POSIBLES = [
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
]

# Node portable instalado por instalar_node_sin_admin.ps1 (vive en %TEMP%)
# La GPO bloquea node.exe en cualquier otra ruta.
_TEMP = Path(os.environ.get("TEMP", ""))
NODE_CANDIDATOS = [
    _TEMP / "wt-node26" / "node-v26.14.0-win-x64" / "node.exe",
    _TEMP / "wt-node-global" / "node-v26.14.0-win-x64" / "node.exe",
    _TEMP / "wtnode.exe",
]


def _ruta_node_global() -> Path | None:
    """Devuelve la primera ruta de Node valida dentro de %TEMP%."""
    for ruta in NODE_CANDIDATOS:
        if ruta.is_file():
            return ruta
    # Busqueda generica por si cambia el nombre de la carpeta
    for patron in ("wt-node*/**/node.exe", "wt-node*/node.exe"):
        for encontrado in _TEMP.glob(patron):
            return encontrado
    return None


def _preparar_node() -> None:
    """Garantiza un node.exe ejecutable y exporta PLAYWRIGHT_NODEJS_PATH.

    Estrategia:
      1. Si la variable de entorno ya apunta a un archivo valido, se respeta.
      2. Si existe la instalacion portable global en %TEMP%, se usa esa.
      3. Si no, se copia el node que trae Playwright a %TEMP%.
    """
    actual = os.environ.get("PLAYWRIGHT_NODEJS_PATH")
    if actual and Path(actual).is_file():
        return

    global_ = _ruta_node_global()
    if global_:
        os.environ["PLAYWRIGHT_NODEJS_PATH"] = str(global_)
        return

    import playwright  # noqa: F401  (necesario para localizar el paquete)

    driver = Path(playwright.__file__).parent / "driver" / "node.exe"
    if not driver.is_file():
        raise RuntimeError(f"No se encontro el node de Playwright en {driver}")

    destino = _TEMP / "wtnode.exe"
    if not destino.is_file():
        shutil.copy2(driver, destino)

    os.environ["PLAYWRIGHT_NODEJS_PATH"] = str(destino)


def ruta_edge() -> str:
    """Devuelve la ruta del Edge del sistema, o lanza error si no existe."""
    for ruta in EDGE_POSIBLES:
        if Path(ruta).is_file():
            return ruta
    raise RuntimeError(
        "No se encontro Microsoft Edge. Instalalo o define EDGE_PATH."
    )


@contextmanager
def navegador(headless: bool = True, edge: str | None = None):
    """Context manager que entrega un navegador Chromium ya listo.

    Args:
        headless: True para no mostrar ventana (util en tests/CI).
                  False para ver la automatizacion en pantalla.
        edge: ruta explicita al ejecutable de Edge.
    """
    _preparar_node()
    from playwright.sync_api import sync_playwright

    with sync_playwright() as p:
        browser = p.chromium.launch(
            executable_path=edge or ruta_edge(),
            headless=headless,
            args=["--no-sandbox", "--disable-gpu"],
        )
        try:
            yield browser
        finally:
            browser.close()


if __name__ == "__main__":
    # Autodiagnostico rapido
    print("Python           :", sys.version.split()[0])
    _preparar_node()
    print("PLAYWRIGHT_NODEJS:", os.environ.get("PLAYWRIGHT_NODEJS_PATH"))
    print("Edge             :", ruta_edge())
    with navegador() as b:
        pg = b.new_page()
        pg.goto("https://example.com", timeout=30000)
        print("Prueba OK ->", pg.title())
