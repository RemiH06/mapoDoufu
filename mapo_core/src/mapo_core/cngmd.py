"""Censo Nacional de Gobiernos Municipales y Demarcaciones Territoriales 2025 de
INEGI: los instrumentos de planeación territorial de cada municipio en 2024 (sesión
28: plan de desarrollo urbano, atlas de riesgos, programa de movilidad...), y desde
la sesión 32 unas cuantas cifras de catastro, predial y protección civil (padrón,
predial esperado y cobrado, predios actualizados, valor catastral contra comercial,
personal y eventos atendidos). Ver docs/fuentes/cngmd.md.

Cada respuesta se guarda como la da el municipio, con sus códigos de "no se sabe" o
"información no disponible": nunca se vuelven "no".
"""

from __future__ import annotations

import csv
import io
import zipfile
from pathlib import Path

from psycopg_pool import AsyncConnectionPool

URL = ("https://www.inegi.org.mx/contenidos/programas/cngmd/2025/datosabiertos/"
       "conjunto_de_datos_ins_plan_ord_jur_cngmd2025_csv.zip")
RESPUESTAS = {"0": "no aplica", "1": "sí", "2": "no", "9": "no se sabe",
              "97": "sin elementos para responder", "98": "información no disponible"}
# Los que se muestran siempre, aunque la respuesta sea "no".
PRINCIPALES = (1, 9, 10, 8, 15)

# Catastro, predial y protección civil: (zip, tabla, columna, variable, catálogo o None
# si es cifra). Los zips son `conjunto_de_datos_<zip>_cngmd2025_csv.zip`.
AUTORIDAD_PREDIAL = {**RESPUESTAS, "1": "el municipio", "2": "el estado", "3": "no se cobró"}
GOBIERNO = (
    ("proceso_padron", "m2s13p26", "totalca1", "predios_padron", None),
    ("proceso_padron", "m2s13p30", "rensnn1", "actualizacion_masiva", RESPUESTAS),
    ("proceso_padron", "m2s13p32", "totalpo1", "predios_actualizados_pct", None),
    ("imp_predial", "m2s13p53", "autorimp_a", "predial_cobra", AUTORIDAD_PREDIAL),
    ("imp_predial", "m2s13p55", "totalca1", "predial_programado", None),
    ("imp_predial", "m2s13p55", "totalca2", "predial_recaudado", None),
    ("imp_predial", "m2s13p55", "totalpo1", "predial_recaudacion_pct", None),
    ("valua_vincula", "m2s13p64", "totalpo1", "valor_catastral_pct", None),
    ("recu_huma", "m4s9p2", "sexostt", "pc_personal", None),
    ("recu_huma", "m4s9p2", "sexos2", "pc_personal_mujeres", None),
    ("evento_atendido", "m4s13p1", "totalca1", "pc_eventos", None),
    ("servicio_agua_red_publica", "servagua", "pobl_prc", "agua_cobertura_pct", None),
    ("servicio_agua_red_publica", "servagua", "tot_pres", "agua_prestadores", None),
    ("rec_rsu", "servicio", "porc_pbl", "basura_cobertura_pct", None),
    ("rec_rsu", "servicio", "basu_ton", "basura_ton_dia", None),
    ("rec_rsu", "servicio", "vehi_tot", "basura_vehiculos", None),
)
# Tablas con varias filas por municipio (una por planta, punto de descarga, sitio o tipo
# de toma): (zip, tabla, columna, variable, "suma" o "conteo", filtro (columna, valor)).
# Un municipio que no aparece en la tabla no tiene fila: no se dice cero sin saberlo.
AGREGADOS = (
    ("administracion", "servmedi", "num_tom", "tomas_servicio_medido", "suma", None),
    ("administracion", "cuotafij", "num_toma", "tomas_cuota_fija", "suma", None),
    ("tratamiento_aguas_residuales", "plnttrat", "id_tra", "plantas_tratamiento_operando", "conteo", ("tra_oper", "1")),
    # El diccionario dice "gasto potabilizado": es el caudal tratado, en l/s.
    ("tratamiento_aguas_residuales", "plnttrat", "cau_trat", "tratamiento_ls", "suma", ("tra_oper", "1")),
    ("aguas_residuales_sin_tratamiento", "aguaresd", "id_resd", "descargas_sin_tratar", "conteo", None),
    ("aguas_residuales_sin_tratamiento", "aguaresd", "res_caud", "descargas_sin_tratar_ls", "suma", None),
    ("disp_final_rsu", "sdfn", "id_sdfn", "sitios_disposicion_final", "conteo", None),
)
# Las que se suman cuando la zona tiene varios municipios; los porcentajes no, ni el
# predial esperado: trae errores de captura de miles de millones (Santiago, N.L., declara
# 28,939 millones; docs/fuentes/cngmd.md) que se comerían cualquier suma.
SUMABLES = ("predios_padron", "predial_recaudado", "pc_personal", "pc_eventos", "basura_ton_dia",
            "tomas_servicio_medido", "tomas_cuota_fija", "plantas_tratamiento_operando", "tratamiento_ls",
            "descargas_sin_tratar", "descargas_sin_tratar_ls", "sitios_disposicion_final")
# Lo que INEGI escribe en lugar de una cifra (readme de los datos abiertos). `NS` no
# viene en el readme pero sí en el predial (155 municipios): es "no se sabe", como el
# código 9 de los catálogos.
ESTATUS = {"NA": "no aplica", "NSS": "sin elementos para responder", "NS": "no se sabe",
           "ND": "información no disponible", "NP": "no publicable"}


class ArchivoInvalido(Exception):
    pass


def _texto(z: zipfile.ZipFile, sufijo: str) -> str:
    nombre = next((n for n in z.namelist() if n.endswith(sufijo)), None)
    if nombre is None:
        raise ArchivoInvalido(f"falta {sufijo}")
    crudo = z.open(nombre).read()
    try:
        return crudo.decode("utf-8-sig")
    except UnicodeDecodeError:
        return crudo.decode("latin-1")


def leer(ruta: Path) -> list[dict]:
    with zipfile.ZipFile(ruta) as z:
        nombres = {int(f["instmun_a"]): f["descrip"].strip()
                   for f in csv.DictReader(io.StringIO(_texto(z, "instmun_a_cngmd2025.csv")))}
        filas = list(csv.DictReader(io.StringIO(_texto(z, "m2s14p10_cngmd2025.csv"))))
    salida = []
    for f in filas:
        try:
            instrumento = int(f["instmun_a"])
        except (KeyError, ValueError):
            continue
        salida.append({
            "cve_ent": f["cve_ent"].zfill(2), "cve_mun": f["cve_mun"].zfill(3), "instrumento": instrumento,
            "nombre": nombres.get(instrumento, str(instrumento)),
            "existio": RESPUESTAS.get(f.get("rensnn1", "").strip(), f.get("rensnn1", "").strip() or None),
            "publicado": RESPUESTAS.get(f.get("rensnn3", "").strip(), f.get("rensnn3", "").strip() or None),
            "vigencia": (f.get("vigncia1") or "").strip() or None,
        })
    return salida


async def cargar(pool: AsyncConnectionPool, ruta: Path) -> dict:
    filas = leer(ruta)
    if len(filas) < 10_000:
        raise ArchivoInvalido(f"solo {len(filas)} renglones: son 17 instrumentos por municipio")
    columnas = ["cve_ent", "cve_mun", "instrumento", "nombre", "existio", "publicado", "vigencia"]
    async with pool.connection() as conn:
        async with conn.transaction():
            await conn.execute("DELETE FROM fuente_cngmd_planeacion")
            async with conn.cursor() as cur:
                async with cur.copy(f"COPY fuente_cngmd_planeacion ({', '.join(columnas)}) FROM STDIN") as copia:
                    for f in filas:
                        await copia.write_row([f[c] for c in columnas])
    pdu = [f for f in filas if f["instrumento"] == 1]
    return {"municipios": len({(f["cve_ent"], f["cve_mun"]) for f in filas}), "renglones": len(filas),
            "con_plan_desarrollo_urbano": sum(f["existio"] == "sí" for f in pdu),
            "con_atlas_riesgos": sum(f["existio"] == "sí" for f in filas if f["instrumento"] == 9)}


def _celda(texto: str | None, catalogo: dict | None) -> tuple[float | None, str | None]:
    """(valor, respuesta): una cifra va en valor; un código o un estatus, en respuesta."""
    texto = (texto or "").strip()
    if texto in ("", "NULL"):
        return None, None
    if catalogo is not None:
        return None, catalogo.get(texto, texto)
    if texto in ESTATUS:
        return None, ESTATUS[texto]
    try:
        return float(texto), None
    except ValueError:
        raise ArchivoInvalido(f"cifra ilegible: {texto!r}") from None


def _tabla(carpeta: Path, tema: str, tabla: str, columnas: tuple[str, ...]) -> list[dict]:
    ruta = carpeta / f"conjunto_de_datos_{tema}_cngmd2025_csv.zip"
    if not ruta.exists():
        raise ArchivoInvalido(f"falta {ruta.name}")
    with zipfile.ZipFile(ruta) as z:
        filas = list(csv.DictReader(io.StringIO(_texto(z, f"/{tabla}_cngmd2025.csv"))))
    faltan = [col for col in columnas if filas and col not in filas[0]]
    if faltan:
        raise ArchivoInvalido(f"{tabla} no trae la columna {', '.join(faltan)}")
    return filas


def _agregar(filas: list[dict], columna: str, variable: str, operacion: str, filtro) -> list[dict]:
    """Suma o cuenta por municipio. Una suma sin ninguna cifra queda con la respuesta de
    la primera fila (`no se sabe`...), no en cero."""
    por: dict[tuple[str, str], list] = {}
    for f in filas:
        if filtro and f.get(filtro[0], "").strip() != filtro[1]:
            continue
        por.setdefault((f["cve_ent"].zfill(2), f["cve_mun"].zfill(3)), []).append(f[columna])
    salida = []
    for (ent, mun), celdas in por.items():
        if operacion == "conteo":
            valor, respuesta = float(len(celdas)), None
        else:
            leidas = [_celda(t, None) for t in celdas]
            cifras = [v for v, _ in leidas if v is not None]
            valor = sum(cifras) if cifras else None
            respuesta = None if cifras else next((r for _, r in leidas if r), None)
        salida.append({"cve_ent": ent, "cve_mun": mun, "variable": variable, "valor": valor, "respuesta": respuesta})
    return salida


def leer_gobierno(carpeta: Path) -> list[dict]:
    """Una fila por municipio y variable de `GOBIERNO` y de `AGREGADOS`, de los zips de
    `carpeta`."""
    salida = []
    for tema, tabla, columna, variable, operacion, filtro in AGREGADOS:
        salida += _agregar(_tabla(carpeta, tema, tabla, (columna, *(filtro[:1] if filtro else ()))),
                           columna, variable, operacion, filtro)
    for tema, tabla, columna, variable, catalogo in GOBIERNO:
        filas = _tabla(carpeta, tema, tabla, (columna,))
        if len(filas) < 2_400:
            raise ArchivoInvalido(f"{tabla}: solo {len(filas)} municipios")
        for f in filas:
            valor, respuesta = _celda(f[columna], catalogo)
            salida.append({"cve_ent": f["cve_ent"].zfill(2), "cve_mun": f["cve_mun"].zfill(3),
                           "variable": variable, "valor": valor, "respuesta": respuesta})
    return salida


async def cargar_gobierno(pool: AsyncConnectionPool, carpeta: Path) -> dict:
    filas = leer_gobierno(carpeta)
    columnas = ["cve_ent", "cve_mun", "variable", "valor", "respuesta"]
    async with pool.connection() as conn:
        async with conn.transaction():
            await conn.execute("DELETE FROM fuente_cngmd_gobierno")
            async with conn.cursor() as cur:
                async with cur.copy(f"COPY fuente_cngmd_gobierno ({', '.join(columnas)}) FROM STDIN") as copia:
                    for f in filas:
                        await copia.write_row([f[c] for c in columnas])
    resumen = {"municipios": len({(f["cve_ent"], f["cve_mun"]) for f in filas}), "renglones": len(filas)}
    for v in SUMABLES:
        con = [f["valor"] for f in filas if f["variable"] == v and f["valor"] is not None]
        resumen[v] = {"reportaron": len(con), "suma": sum(con)}
    return resumen


async def cargar_ruta(pool: AsyncConnectionPool, ruta: Path) -> dict:
    """Un zip: instrumentos de planeación. Una carpeta: catastro, predial y protección
    civil, y si está en ella, también el zip de planeación."""
    if not ruta.is_dir():
        return await cargar(pool, ruta)
    resumen = {"gobierno": await cargar_gobierno(pool, ruta)}
    if (plan := ruta / Path(URL).name).exists():
        resumen["planeacion"] = await cargar(pool, plan)
    return resumen


def predial_no_cuadra(datos: dict) -> bool:
    """Si lo cobrado entre lo esperado se aleja más de 20 puntos del porcentaje que el
    mismo municipio declaró (156 municipios: Nicolás Romero declara 96 % y sus cifras
    dan 1 %). Las cifras se muestran igual, con el aviso."""
    p, r, pct = (datos.get(v, {}).get("valor") for v in
                 ("predial_programado", "predial_recaudado", "predial_recaudacion_pct"))
    if not p or r is None or pct is None:
        return False
    return abs(100 * r / p - pct) > 20


async def gobierno(conn, muns: list[str]) -> dict | None:
    """Catastro, predial y protección civil de la zona. Un municipio: cada variable con
    su cifra o su respuesta. Varios: la suma de las cifras sumables, diciendo cuántos
    municipios dieron cifra, y quién cobra el predial en cuántos. None si la tabla
    está vacía."""
    cur = await conn.execute(
        """SELECT cve_ent || cve_mun, variable, valor, respuesta FROM fuente_cngmd_gobierno
           WHERE cve_ent || cve_mun = ANY(%s)""", (muns,))
    filas = await cur.fetchall()
    if not filas:
        cur = await conn.execute("SELECT 1 FROM fuente_cngmd_gobierno LIMIT 1")
        return {"anio": 2024, "sin_dato": True} if await cur.fetchone() else None
    if len(muns) == 1:
        datos = {v: {"valor": valor, "respuesta": r} for _, v, valor, r in filas}
        return {"anio": 2024, "varios": False, "datos": datos, "predial_no_cuadra": predial_no_cuadra(datos)}
    sumas = {}
    for v in SUMABLES:
        con = [valor for _, var, valor, _ in filas if var == v and valor is not None]
        sumas[v] = {"valor": sum(con) if con else None, "reportaron": len(con)}
    cobra: dict[str, int] = {}
    for _, v, _, r in filas:
        if v == "predial_cobra" and r:
            cobra[r] = cobra.get(r, 0) + 1
    return {"anio": 2024, "varios": True, "municipios": len(muns), "sumas": sumas, "predial_cobra": cobra}


async def municipio(pool: AsyncConnectionPool, cve_ent: str, cve_mun: str) -> dict | None:
    """Los instrumentos principales con su respuesta y los demás que sí existían.
    None si no está cargado; `sin_dato` si el municipio no aparece."""
    async with pool.connection() as conn:
        cur = await conn.execute(
            """SELECT instrumento, nombre, existio, publicado, vigencia FROM fuente_cngmd_planeacion
               WHERE cve_ent = %s AND cve_mun = %s ORDER BY instrumento""", (cve_ent, cve_mun))
        filas = [dict(zip(("instrumento", "nombre", "existio", "publicado", "vigencia"), f))
                 for f in await cur.fetchall()]
        if not filas:
            cur = await conn.execute("SELECT 1 FROM fuente_cngmd_planeacion LIMIT 1")
            return {"sin_dato": True} if await cur.fetchone() else None
    principales = sorted((f for f in filas if f["instrumento"] in PRINCIPALES),
                         key=lambda f: PRINCIPALES.index(f["instrumento"]))
    otros = [f for f in filas if f["instrumento"] not in PRINCIPALES and f["existio"] == "sí"]
    return {"anio": 2024, "principales": principales, "otros": otros}
