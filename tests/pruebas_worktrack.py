"""
Pruebas de humo (smoke tests) con Playwright sobre WorkTrack.

Uso:
    # Ejecutar todas
    python -m pytest pruebas_worktrack.py -v --html=reporte.html --self-contained-html

    # Solo una
    python -m pytest pruebas_worktrack.py -v -k login

NOTA: la app requiere login. Para tests autenticados necesitas una sesion
guardada (ver guardar_sesion.py) o hacer el login manual en modo headed.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

import pytest

# Los modulos viven en <proyecto>\lib\ ; esta prueba en <proyecto>\tests\
_RAIZ = Path(__file__).resolve().parent.parent
_LIB = _RAIZ / "lib"
if str(_LIB) not in sys.path:
    sys.path.insert(0, str(_LIB))

from wt_browser import navegador

BASE = "https://app.hambings.com.co"


# --------------------------------------------------------------------------
# Fixtures
# --------------------------------------------------------------------------
@pytest.fixture(scope="module")
def browser():
    with navegador(headless=True) as b:
        yield b


@pytest.fixture()
def page(browser):
    pg = browser.new_page()
    yield pg
    pg.close()


def ir_a_login(page) -> bool:
    """Navega al login y espera a que React hidrate.

    Devuelve True si aparecio el formulario.
    Devuelve False si el sistema ya tenia sesion (redirige a /dashboard).

    La app es una SPA: `domcontentloaded` llega antes que el formulario,
    por eso hay que esperar al selector, no a la carga del documento.
    """
    page.goto(f"{BASE}/login", wait_until="domcontentloaded", timeout=45000)
    try:
        page.wait_for_selector("#email", state="visible", timeout=15000)
        return True
    except Exception:
        return False


# --------------------------------------------------------------------------
# Pruebas
# --------------------------------------------------------------------------
def test_login_carga(page):
    """La pantalla de login responde y muestra los campos esperados."""
    assert ir_a_login(page), (
        f"No se mostro el formulario de login. URL actual: {page.url}"
    )
    assert "WorkTrack" in page.title()
    assert page.locator("#password").is_visible(), "Falta el campo contrasena"
    assert page.get_by_role("button", name=re.compile("Iniciar")).is_visible()


def test_login_rechaza_credenciales_invalidas(page):
    """Credenciales incorrectas no deben permitir el acceso."""
    if not ir_a_login(page):
        pytest.skip("Sesion activa: no aplica la prueba de credenciales")

    page.locator("#email").fill("noexiste@ejemplo.invalid")
    page.locator("#password").fill("ClaveIncorrecta123!")
    page.get_by_role("button", name=re.compile("Iniciar")).click()

    # Si el login fallara mal, la URL cambiaria a /dashboard
    page.wait_for_timeout(4000)
    assert "/dashboard" not in page.url, "El sistema acepto credenciales invalidas"


def test_ruta_protegida_redirige_a_login(page):
    """Una ruta privada sin sesion debe redirigir al login."""
    page.goto(f"{BASE}/my-clients", wait_until="domcontentloaded", timeout=45000)
    page.wait_for_timeout(3500)
    assert "/login" in page.url, f"Ruta privada accesible sin sesion: {page.url}"


def test_login_tiene_recuperacion_de_clave(page):
    """Debe existir el enlace de recuperacion de contrasena."""
    if not ir_a_login(page):
        pytest.skip("Sesion activa: no aplica la prueba de recuperacion")

    enlace = page.get_by_role("link", name=re.compile("Olvidaste", re.I))
    assert enlace.count() > 0, "Falta el enlace de recuperacion de contrasena"
    assert enlace.first.is_visible()


def test_respuesta_servidor_ok(page):
    """El sitio responde con estado HTTP correcto."""
    resp = page.goto(f"{BASE}/login", wait_until="domcontentloaded", timeout=45000)
    assert resp is not None
    assert resp.status < 400, f"El servidor respondio {resp.status}"


def test_spa_monta_contenido(page):
    """La SPA monta React y renderiza contenido real (no solo HTML vacio)."""
    page.goto(f"{BASE}/login", wait_until="domcontentloaded", timeout=45000)
    page.wait_for_timeout(5000)
    texto = page.locator("body").inner_text()
    assert len(texto.strip()) > 80, (
        f"La pagina no renderizo contenido (posible fallo de JS). Texto: {texto[:100]!r}"
    )
    assert any(
        palabra in texto.lower()
        for palabra in ["worktrack", "bienvenido", "correo", "contraseña", "sesión"]
    ), f"No se reconocio contenido esperado. Texto: {texto[:200]!r}"
