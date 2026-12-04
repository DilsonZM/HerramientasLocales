#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
Verificador de reportes de actividades WorkTrack en PDF.

Uso:
    python verificar_pdf.py                       -> usa el PDF de Diciembre por defecto
    python verificar_pdf.py "ruta\\archivo.pdf"

Verifica:
  - Paginas y metadatos
  - "Total horas jornada laboral" y su valor
  - Presencia / ausencia de la columna Horas
  - Clientes y semanas presentes
  - Descripciones truncadas a mitad de palabra
"""
import sys
import re
import unicodedata
from pathlib import Path

try:
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')
except Exception:
    pass

try:
    import pymupdf
except ImportError:
    print("ERROR: falta pymupdf.  Instala con:  python -m pip install pymupdf")
    sys.exit(1)


def solo_ascii(t: str) -> str:
    """Deja solo ASCII: elimina acentos y cualquier caracter raro del PDF."""
    t = unicodedata.normalize('NFD', t)
    t = ''.join(c for c in t if unicodedata.category(c) != 'Mn')
    return t.encode('ascii', errors='ignore').decode('ascii')


def main(ruta: str):
    pdf = pymupdf.open(ruta)
    paginas = [p.get_text() for p in pdf]
    crudo = "\n".join(paginas)

    # Texto normalizado: ASCII + espacios simples + una sola linea
    plano = re.sub(r'\s+', ' ', solo_ascii(crudo))

    print("=" * 74)
    print("ARCHIVO :", Path(ruta).name)
    print("PAGINAS :", len(pdf), "   PRODUCTOR:", pdf.metadata.get('producer', 'n/d'))
    for i, p in enumerate(pdf, 1):
        print(f"   Pag {i}: {p.rect.width:.0f} x {p.rect.height:.0f} pt, {len(p.get_text().splitlines())} lineas")
    print("=" * 74)

    # 1) Total horas
    m = re.search(r'Total horas jornada laboral\s*:?\s*([\d.,]+)\s*h', plano, re.I)
    print(f"[{'OK ' if m else '!! '}] Total horas jornada laboral : {m.group(1) + ' h' if m else 'NO ENCONTRADO'}")

    # 2) Columna Horas
    n_horas = len(re.findall(r'\bHoras\b', plano, re.I))
    print(f"[{'OK ' if n_horas <= 2 else '!! '}] Columna 'Horas' por actividad : {n_horas} mencion(es) (esperado <=2)")
    cols = ", ".join(c for c in ['Periodo', 'Proyecto/Grupo', 'Actividad', 'Cliente'] if c in plano)
    print("[OK ] Columnas de tabla detectadas: " + cols)

    # 3) Clientes
    print("-" * 74)
    for cli in ['SharePoint', 'Karen Moya', 'David Pineda', 'MAGNEX', 'Soporte Transversal']:
        n = plano.count(cli)
        print(f"[{'OK ' if n else '!! '}] cliente '{cli}': {n} apariciones")
    tiene_viejo = 'Desarrollos SharePoint' in plano
    print(f"[{'!! ' if tiene_viejo else 'OK '}] 'Desarrollos SharePoint' eliminado: "
          f"{'SIGUE PRESENTE' if tiene_viejo else 'correcto'}")

    # 4) Semanas (el PDF las rotula como "Diciembre X - Diciembre Y, 2026")
    print("-" * 74)
    semanas = ['Diciembre 1', 'Diciembre 6', 'Diciembre 13', 'Diciembre 20', 'Diciembre 27']
    encontradas = 0
    for s in semanas:
        ok = s in plano
        encontradas += ok
        print(f"[{'OK ' if ok else '!! '}] semana '{s}'")
    print(f"      -> {encontradas}/5 semanas localizadas")

    # 5) Truncamientos: lineas del PDF que terminan en palabra muy corta
    print("-" * 74)
    lineas = [ln.strip() for ln in crudo.splitlines() if len(ln.strip()) >= 45]
    sospechosas = [ln for ln in lineas
                   if re.search(r'\b(de|y|o|en|con|por|para|la|el|los|las|del|al)\s+\w{1,2}$', solo_ascii(ln), re.I)]
    print(f"Lineas largas analizadas: {len(lineas)}")
    if sospechosas:
        print(f"[!! ] Posibles truncamientos: {len(sospechosas)}")
        for s in sospechosas[:8]:
            print("      ...", solo_ascii(s)[-68:])
    else:
        print("[OK ] Sin indicios de palabras cortadas a mitad")

    print("=" * 74)
    pdf.close()


if __name__ == '__main__':
    if len(sys.argv) >= 2:
        ruta = sys.argv[1]
    else:
        ruta = str(Path.home() / 'Downloads' /
                   'REPORTE_ACTIVIDADES_Dilson_Zuleta_Molina_Diciembre_2026.pdf')
        print("(sin argumento -> usando PDF por defecto)\n")
    main(ruta)
