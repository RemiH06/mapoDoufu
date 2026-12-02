"""Encuesta Intercensal 2025 (INEGI): bloques de vivienda y de movilidad por municipio.

Datos abiertos de "Principales resultados por localidad de 50 000 y más
habitantes": total nacional, 32 estados, 2,478 municipios y 265 localidades
grandes. Es muestra (levantada del 6 de octubre al 14 de noviembre de 2025), así
que cada indicador viene con cinco renglones: valor, error estándar, límites del
intervalo y coeficiente de variación. Se guardan juntos, para que nadie lea el
valor sin su precisión. Ver docs/fuentes/eic2025.md.

Se cargan dos bloques: vivienda (de `VIVPARHAB` al final: tenencia, escrituras,
materiales, servicios, bienes) y movilidad cotidiana (de `PCN_PASIS_ENT` a
`PCN_POCUP_OMED`: dónde, cuánto tarda y en qué se traslada a la escuela y al
trabajo), cada uno en su tabla. `MI` (muestra insuficiente) y `NA`
(no aplica) quedan como valor nulo con su nota, nunca como cero.
"""

from __future__ import annotations

import csv
import io
import re
import zipfile

import httpx

from mapo_core.db import get_pool

URL = "https://www.inegi.org.mx/contenidos/programas/eic/2025/datosabiertos/conjunto_de_datos_eic2025_105_csv.zip"
CSV = "conjunto_de_datos/conjunto_datos_eic2025_105.csv"
PRIMER_INDICADOR = "VIVPARHAB"
# Tabla de cada bloque: (primer indicador, último o None para ir hasta el final).
BLOQUES = {
    "fuente_eic2025_vivienda": (PRIMER_INDICADOR, None),
    "fuente_eic2025_movilidad": ("PCN_PASIS_ENT", "PCN_POCUP_OMED"),
}
FECHA_REFERENCIA = "2025-10-15"
_ESTIMADORES = {
    "Valor": "valor",
    "Error estándar": "error_estandar",
    "Límite inferior de confianza": "lim_inf",
    "Límite superior de confianza": "lim_sup",
    "Coeficiente de variación": "cv",
}
_NOTAS = {"MI", "NA"}


class ArchivoInvalido(Exception):
    pass


def _nivel(cve_ent: str, cve_mun: str, cve_loc: str) -> str:
    if cve_ent == "00":
        return "nacional"
    if cve_mun == "000":
        return "estado"
    return "municipio" if cve_loc == "0000" else "localidad"


def _nombre(r: list[str], ix: dict[str, int]) -> str:
    if r[ix["CVE_LOC"]] != "0000":
        nombre = r[ix["NOM_LOC"]]
    elif r[ix["CVE_MUN"]] != "000":
        nombre = r[ix["NOM_MUN"]]
    else:
        nombre = r[ix["NOM_ENT"]]
    # El asterisco marca municipio censado (*) o con muestra insuficiente (**).
    return re.sub(r"\s*\*+$", "", nombre)


def _numero(texto: str) -> float | None:
    texto = texto.strip()
    if texto == "" or texto in _NOTAS:
        return None
    return float(texto)


def leer(zip_bytes: bytes, desde: str = PRIMER_INDICADOR, hasta: str | None = None) -> list[dict]:
    """Una fila por zona e indicador de `desde` a `hasta` (incluido), con los cinco
    estimadores juntos."""
    with zipfile.ZipFile(io.BytesIO(zip_bytes)) as z:
        texto = z.read(CSV).decode("latin-1")
    lector = csv.reader(io.StringIO(texto))
    encabezado = next(lector)
    faltan = [c for c in (desde, hasta, "ESTIMADOR") if c and c not in encabezado]
    if faltan:
        raise ArchivoInvalido(f"El CSV no trae las columnas esperadas ({', '.join(faltan)}).")
    ix = {c: i for i, c in enumerate(encabezado)}
    indicadores = encabezado[ix[desde]:ix[hasta] + 1 if hasta else None]

    zonas: dict[str, dict] = {}
    for r in lector:
        if not r:
            continue
        estimador = _ESTIMADORES.get(r[ix["ESTIMADOR"]])
        if estimador is None:
            raise ArchivoInvalido(f"Estimador desconocido: {r[ix['ESTIMADOR']]!r}.")
        cvegeo = r[ix["CVEGEO"]]
        zona = zonas.setdefault(cvegeo, {
            "cvegeo": cvegeo,
            "cve_ent": r[ix["CVE_ENT"]],
            "cve_mun": r[ix["CVE_MUN"]],
            "cve_loc": r[ix["CVE_LOC"]],
            "nombre": _nombre(r, ix),
            "indicadores": {},
        })
        for ind in indicadores:
            celda = r[ix[ind]].strip()
            datos = zona["indicadores"].setdefault(ind, {"nota": None})
            datos[estimador] = _numero(celda)
            if estimador == "valor" and celda in _NOTAS:
                datos["nota"] = celda

    filas = []
    for zona in zonas.values():
        nivel = _nivel(zona["cve_ent"], zona["cve_mun"], zona["cve_loc"])
        for ind, datos in zona["indicadores"].items():
            filas.append({
                **{k: zona[k] for k in ("cvegeo", "cve_ent", "cve_mun", "cve_loc", "nombre")},
                "nivel": nivel,
                "indicador": ind,
                **{c: datos.get(c) for c in _ESTIMADORES.values()},
                "nota": datos["nota"],
            })
    estados = {f["cve_ent"] for f in filas if f["nivel"] == "estado"}
    if len(estados) != 32 or not any(f["nivel"] == "nacional" for f in filas):
        raise ArchivoInvalido(f"Se esperaban el total nacional y 32 estados; llegaron {len(estados)} estados.")
    return filas


async def descargar(archivo: bytes | None = None) -> dict[str, dict[str, int]]:
    """Baja el ZIP (o usa el dado) y reemplaza las dos tablas en una transacción.
    Regresa, por tabla, cuántas zonas quedaron por nivel."""
    if archivo is None:
        async with httpx.AsyncClient(timeout=600.0, follow_redirects=True) as cliente:
            r = await cliente.get(URL)
            r.raise_for_status()
            if not r.headers.get("content-type", "").startswith("application/"):
                raise ArchivoInvalido(f"{URL} no regresó un ZIP (INEGI responde 200 con HTML si no existe).")
            archivo = r.content
    bloques = {tabla: leer(archivo, desde, hasta) for tabla, (desde, hasta) in BLOQUES.items()}

    columnas = ["cvegeo", "nivel", "cve_ent", "cve_mun", "cve_loc", "nombre", "indicador",
                "valor", "error_estandar", "lim_inf", "lim_sup", "cv", "nota"]
    pool = await get_pool()
    async with pool.connection() as conn, conn.transaction():
        for tabla, filas in bloques.items():
            await conn.execute(f"DELETE FROM {tabla}")
            async with conn.cursor().copy(f"COPY {tabla} ({', '.join(columnas)}) FROM STDIN") as copia:
                for f in filas:
                    await copia.write_row([f[c] for c in columnas])

    resumen: dict[str, dict[str, int]] = {}
    for tabla, filas in bloques.items():
        zonas: dict[str, set] = {}
        for f in filas:
            zonas.setdefault(f["nivel"], set()).add(f["cvegeo"])
        resumen[tabla] = {nivel: len(c) for nivel, c in zonas.items()}
    return resumen


async def tenencia(conn, municipios: list[dict]) -> list[dict]:
    """Para `/perfil`: propias y rentadas por municipio, hasta 12 municipios."""
    if len(municipios) > 12:
        return []
    cur = await conn.execute(
        """SELECT cve_ent || cve_mun, indicador, valor FROM fuente_eic2025_vivienda
           WHERE nivel = 'municipio' AND cve_ent || cve_mun = ANY(%s)
             AND indicador IN ('PCN_VPH_PROPIA', 'PCN_VPH_ALQUI')""",
        ([m["cvegeo"] for m in municipios],))
    valor = {(mun, ind): v for mun, ind, v in await cur.fetchall()}
    return [{"nombre": m["nombre"], "propias": valor.get((m["cvegeo"], "PCN_VPH_PROPIA")),
             "rentadas": valor.get((m["cvegeo"], "PCN_VPH_ALQUI"))}
            for m in municipios if (m["cvegeo"], "PCN_VPH_PROPIA") in valor]


# Movilidad de la Intercensal 2025: las columnas del perfil y los indicadores que suman.
MOVILIDAD = {
    "trabajo_mas_1h": ("PCN_POCUP_2HOR", "PCN_POCUP_2HYM"),
    "trabajo_camion": ("PCN_POCUP_TROL",),
    "trabajo_auto": ("PCN_POCUP_AUTO",),
    "trabajo_pie": ("PCN_POCUP_CAM",),
    "escuela_pie": ("PCN_PASIS_CAM",),
}


async def movilidad(conn, municipios: list[dict]) -> list[dict]:
    """Para `/perfil`: cómo y en cuánto llega la gente al trabajo y a la escuela, por
    municipio, hasta 12 municipios. Una suma con una parte sin dato (`MI`) es
    sin dato, nunca la parte que sí hay."""
    if len(municipios) > 12:
        return []
    indicadores = sorted({i for v in MOVILIDAD.values() for i in v})
    cur = await conn.execute(
        """SELECT cve_ent || cve_mun, indicador, valor, cv FROM fuente_eic2025_movilidad
           WHERE nivel = 'municipio' AND cve_ent || cve_mun = ANY(%s) AND indicador = ANY(%s)""",
        ([m["cvegeo"] for m in municipios], indicadores))
    datos = {(mun, ind): {"valor": v, "cv": cv} for mun, ind, v, cv in await cur.fetchall()}
    salida = []
    for m in municipios:
        if not any(k[0] == m["cvegeo"] for k in datos):
            continue
        fila = {"nombre": m["nombre"]}
        for clave, partes in MOVILIDAD.items():
            valores = [datos.get((m["cvegeo"], p), {}).get("valor") for p in partes]
            fila[clave] = None if None in valores else round(sum(valores), 1)
        # El CV más alto de las partes: avisa cuando la cifra es poco precisa.
        cvs = [datos.get((m["cvegeo"], p), {}).get("cv") for p in MOVILIDAD["trabajo_mas_1h"]]
        fila["cv_mas_1h"] = max((c for c in cvs if c is not None), default=None)
        salida.append(fila)
    return salida
