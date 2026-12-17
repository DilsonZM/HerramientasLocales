"""
wt_cert - Exporta la CA corporativa de Windows para que Node/npm confien en ella.

PROBLEMA
--------
Este equipo usa Netskope (proxy TLS corporativo). Intercepta HTTPS y presenta su
propio certificado. Node NO usa el almacen de certificados de Windows, asi que
rechaza la conexion con:

    SELF_SIGNED_CERT_IN_CHAIN

SOLUCIONES, de mejor a peor
---------------------------
1. NODE_OPTIONS=--use-system-ca     <-- la mejor (Node 20+). Ya configurada.
2. NODE_EXTRA_CA_CERTS=<archivo.pem> <-- alternativa si (1) no bastara.

Este modulo genera el archivo PEM del punto 2 y lo guarda en:
    %TEMP%\\wt-git\\corp-ca.pem

Uso desde Python:
    from wt_cert import exportar_ca, configurar
    exportar_ca()          # escribe corp-ca.pem
    configurar()           # anade NODE_EXTRA_CA_CERTS al os.environ

Uso desde consola:
    python -m wt_cert
"""
from __future__ import annotations

import os
import subprocess
import sys
from pathlib import Path

__all__ = ["exportar_ca", "configurar", "RUTA_PEM", "listar_ca"]

_TEMP = Path(os.environ.get("TEMP") or os.environ.get("TMP") or ".")

# Filtros que identifican CAs corporativas / proxies TLS
_PATRONES = (
    "Netskope", "Zscaler", "Forcepoint", "Blue Coat", "Symantec Web",
    "Palo Alto", "Fortinet", "SonicWall", "Squid", "Smoothwall",
)


def _ps(comando: str) -> str:
    """Ejecuta PowerShell y devuelve stdout como texto."""
    r = subprocess.run(
        ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", comando],
        text=True, capture_output=True,
    )
    return (r.stdout or r.stderr or "").strip()


def listar_ca() -> list[str]:
    """Devuelve los Subject de las CAs corporativas encontradas en el almacen."""
    filtro = " -or ".join([f"$_.Subject -match '{p}'" for p in _PATRONES])
    comando = (
        "$ErrorActionPreference='SilentlyContinue';"
        "Get-ChildItem Cert:\\LocalMachine\\Root | "
        f"Where-Object {{ {filtro} }} | "
        "ForEach-Object { $_.Subject }"
    )
    salida = _ps(comando)
    return [l for l in salida.splitlines() if l.strip()]


# Destino del PEM
# Vive en wt-git\, NO en wt-node26\: el PEM lo necesita GIT (para el proxy
# Netskope). Node ya usa --use-system-ca y no lo requiere. Asi Git es
# autonomo: no depende de que Node este instalado.
_RAIZ = _TEMP / "wt-git"
RUTA_PEM = _RAIZ / "corp-ca.pem"


def exportar_ca(destino: Path | None = None) -> Path:
    """Exporta las CAs corporativas a un PEM. Devuelve la ruta del archivo.

    Usa `Export-Certificate` (cmdlet nativo) para sacar un .cer DER y luego lo
    convierte a PEM en Python con base64. Evita [Convert]::ToBase64String, que
    ConstrainedLanguage bloquea.
    """
    import base64
    import tempfile

    destino = Path(destino) if destino else RUTA_PEM
    destino.parent.mkdir(parents=True, exist_ok=True)

    filtro = " -or ".join([f"$_.Subject -match '{p}'" for p in _PATRONES])
    bloques: list[str] = []

    with tempfile.TemporaryDirectory() as tmp:
        # 1. Localizar los thumbprints de las CAs corporativas
        comando = (
            "$ErrorActionPreference='SilentlyContinue';"
            "Get-ChildItem Cert:\\LocalMachine\\Root | "
            f"Where-Object {{ {filtro} }} | "
            "ForEach-Object { $_.Thumbprint + '|' + $_.Subject }"
        )
        salida = _ps(comando)
        pares = [l.split("|", 1) for l in salida.splitlines() if "|" in l]

        if not pares:
            raise RuntimeError(
                "No se encontro ninguna CA corporativa en el almacen.\n"
                "NO PASA NADA: NODE_OPTIONS=--use-system-ca ya resuelve el proxy."
            )

        # 2. Exportar cada una a .cer con el cmdlet nativo
        for i, (thumb, subject) in enumerate(pares):
            cer = Path(tmp) / f"ca{i}.cer"
            comando = (
                "$ErrorActionPreference='Stop';"
                f"$c = Get-ChildItem Cert:\\LocalMachine\\Root | "
                f"Where-Object {{ $_.Thumbprint -eq '{thumb.strip()}' }};"
                f"Export-Certificate -Cert $c -FilePath '{cer}' -Type CERT | Out-Null"
            )
            _ps(comando)

            if not cer.is_file():
                continue
            der = cer.read_bytes()
            if not der:
                continue
            b64 = base64.encodebytes(der).decode("ascii").strip()
            bloques.append(f"# {subject.strip()}")
            bloques.append("-----BEGIN CERTIFICATE-----")
            bloques.append(b64)
            bloques.append("-----END CERTIFICATE-----")

    if not bloques:
        raise RuntimeError(
            "No se pudo exportar ninguna CA.\n"
            "NO PASA NADA: NODE_OPTIONS=--use-system-ca ya resuelve el proxy."
        )

    destino.write_text("\n".join(bloques) + "\n", encoding="ascii")
    return destino


def configurar(ruta: Path | None = None) -> str:
    """Exporta la CA (si hace falta) y configura el entorno actual.

    Devuelve la ruta del PEM configurado.
    """
    ruta = Path(ruta) if ruta else RUTA_PEM
    if not ruta.is_file():
        ruta = exportar_ca(ruta)
    os.environ["NODE_EXTRA_CA_CERTS"] = str(ruta)
    return str(ruta)


def _main() -> int:
    print()
    print("  wt_cert - CA corporativa para Node")
    print("  ----------------------------------")

    ca = listar_ca()
    if not ca:
        print("  No se encontraron CAs corporativas en el almacen.")
        print("  Usa NODE_OPTIONS=--use-system-ca (ya configurado).")
        return 0

    print(f"  Encontradas {len(ca)} CA(s) corporativa(s):")
    for s in ca:
        print(f"    - {s[:100]}")

    try:
        ruta = exportar_ca()
        print()
        print(f"  Exportadas a: {ruta}")
        print(f"  Tamano      : {ruta.stat().st_size} bytes")
        print()
        print("  Para usarlas en esta sesion:")
        print(f'    $env:NODE_EXTRA_CA_CERTS = "{ruta}"')
        print()
        print("  NOTA: normalmente NO hace falta. --use-system-ca ya funciona.")
        return 0
    except Exception as e:
        print(f"  [X] {e}")
        return 1


if __name__ == "__main__":
    sys.exit(_main())
