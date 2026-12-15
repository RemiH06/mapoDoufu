"""Lo que se le puede pedir a una meta o a un cruce (metas.py): catálogos cerrados y
rangos. Nada de lo que manda el navegador llega sin pasar por `validar`."""

from __future__ import annotations

import math
import re

from mapo_core import accesibilidad, riesgos, rubros, zonas

# Las plantillas llevan hasta 5; un cruce de dos mapas junta los de los dos.
MAX_CRITERIOS = 12
TIPOS = ("censo", "densidad", "servicio", "alcance", "riesgo", "competencia", "gente", "giro", "calle")
OPS = (">=", "<=", ">", "<")
RADIOS_M = (250, 500, 1_000, 2_000, 5_000)

# Cómo es la calle del AGEB (metas_calle.py): clave de `caminabilidad.INDICADORES` y
# rango de lo que se puede escribir.
CALLE = {"alumbrado_calle": (0, 100), "banqueta_metros": (0, 100), "dosel": (0, 100), "temperatura": (0, 80)}

# Proporciones del censo (por AGEB) y del ITER (por localidad): las variables se
# llaman igual en los dos. "A+B" se suma, y si una está reservada no hay dato. `complemento` es "no tiene": 100 menos la proporción.
PROPORCIONES = {
    "p_0a5": ("P_0A2+P_3A5", "POBTOT", False, "de la gente tiene de 0 a 5 años"),
    "p_6a11": ("P_6A11", "POBTOT", False, "de la gente tiene de 6 a 11 años"),
    "p_12a17": ("P_12A14+P_15A17", "POBTOT", False, "de la gente tiene de 12 a 17 años"),
    "p_18a24": ("P_18A24", "POBTOT", False, "de la gente tiene de 18 a 24 años"),
    "p_60ymas": ("P_60YMAS", "POBTOT", False, "de la gente tiene 60 años o más"),
    "pcon_disc": ("PCON_DISC", "POBTOT", False, "de la gente tiene alguna discapacidad"),
    "psinder": ("PSINDER", "POBTOT", False, "de la gente no está afiliada a ningún servicio de salud"),
    "pdesocup": ("PDESOCUP", "PEA", False, "de la población económicamente activa está desocupada"),
    "pocupada": ("POCUPADA", "P_12YMAS", False, "de la gente de 12 años o más trabaja"),
    "sin_auto": ("VPH_AUTOM", "TVIVPARHAB", True, "de las viviendas habitadas no tiene automóvil"),
    "sin_agua": ("VPH_AGUAFV", "TVIVPARHAB", False, "de las viviendas habitadas no tiene agua entubada"),
    "sin_internet": ("VPH_INTER", "TVIVPARHAB", True, "de las viviendas habitadas no tiene internet"),
    "sin_drenaje": ("VPH_NODREN", "TVIVPARHAB", False, "de las viviendas habitadas no tiene drenaje"),
}


class ConsultaInvalida(ValueError):
    pass


def _numero(c: dict, clave: str, minimo: float, maximo: float) -> float:
    v = c.get(clave)
    if isinstance(v, bool) or not isinstance(v, (int, float)) or not math.isfinite(v) or not minimo <= v <= maximo:
        raise ConsultaInvalida(f"{clave} va de {minimo:g} a {maximo:g}")
    return float(v)


def validar(criterios: list[dict]) -> list[dict]:
    """Los criterios como los entiende `evaluar`, o ConsultaInvalida."""
    if not 1 <= len(criterios) <= MAX_CRITERIOS:
        raise ConsultaInvalida(f"de 1 a {MAX_CRITERIOS} criterios")
    salida, ids = [], set()
    for c in criterios:
        cid, tipo, op = c.get("id"), c.get("tipo"), c.get("op", ">=")
        if not isinstance(cid, str) or not re.fullmatch(r"[a-z_]{1,20}", cid) or cid in ids:
            raise ConsultaInvalida("cada criterio lleva un id distinto de letras minúsculas")
        ids.add(cid)
        if tipo not in TIPOS:
            raise ConsultaInvalida(f"tipo es uno de {', '.join(TIPOS)}")
        if op not in OPS:
            raise ConsultaInvalida(f"op es uno de {' '.join(OPS)}")
        v = {"id": cid, "tipo": tipo, "op": op}
        if tipo == "censo":
            if c.get("proporcion") not in PROPORCIONES:
                raise ConsultaInvalida(f"proporcion es una de {', '.join(PROPORCIONES)}")
            v["proporcion"] = c["proporcion"]
            v["valor"] = None if c.get("valor") is None else _numero(c, "valor", 0, 100)
        elif tipo == "calle":
            if c.get("indicador") not in CALLE:
                raise ConsultaInvalida(f"indicador es uno de {', '.join(CALLE)}")
            v["indicador"] = c["indicador"]
            v["valor"] = None if c.get("valor") is None else _numero(c, "valor", *CALLE[c["indicador"]])
        elif tipo == "densidad":
            v["valor"] = None if c.get("valor") is None else _numero(c, "valor", 0, 200_000)
        elif tipo == "servicio":
            if c.get("servicio") not in accesibilidad.SERVICIOS:
                raise ConsultaInvalida("servicio desconocido")
            s = accesibilidad.SERVICIOS[c["servicio"]]
            modo = c.get("modo", "pie")
            if modo not in s.modos:
                raise ConsultaInvalida(f"{s.titulo} se calcula {', '.join(accesibilidad.MODOS[m] for m in s.modos)}")
            v |= {"servicio": c["servicio"], "modo": modo, "valor": _numero(c, "valor", 1, accesibilidad.MAX_MINUTOS)}
        elif tipo == "alcance":
            modo = c.get("modo", "auto")
            if modo not in ("auto", "recta"):
                raise ConsultaInvalida("el alcance es en auto o en línea recta")
            v |= {"modo": modo, "lat": _numero(c, "lat", 14, 33.5), "lon": _numero(c, "lon", -119, -85),
                  "valor": _numero(c, "valor", 1, 120) if modo == "auto" else _numero(c, "valor", 0.1, 100),
                  "punto": _nombre_punto(c.get("punto"))}
        elif tipo == "riesgo":
            peligros = c.get("peligros")
            if not isinstance(peligros, list) or not peligros or not set(peligros) <= set(riesgos.PELIGROS_CERCA):
                raise ConsultaInvalida(f"peligros es una lista de {', '.join(riesgos.PELIGROS_CERCA)}")
            if c.get("cerca_m") not in riesgos.CERCAS_M:
                raise ConsultaInvalida(f"cerca_m es uno de {riesgos.CERCAS_M}")
            v |= {"peligros": list(dict.fromkeys(peligros)), "cerca_m": c["cerca_m"]}
        elif tipo == "gente":
            if c.get("indicador") not in zonas.INDICADORES:
                raise ConsultaInvalida(f"indicador es uno de {', '.join(zonas.INDICADORES)}")
            v["indicador"] = c["indicador"]
            v["valor"] = None if c.get("valor") is None else _numero(c, "valor", 0, 10_000_000)
        elif tipo == "giro":
            rubro, sector = c.get("rubro"), c.get("sector")
            if (rubro is None) == (sector is None):
                raise ConsultaInvalida("giro lleva un rubro o un sector")
            if (rubro is not None and rubro not in rubros.rubros()) or (
                    sector is not None and sector not in rubros.sectores()):
                raise ConsultaInvalida("rubro o sector desconocido")
            v |= {"rubro": rubro, "sector": sector, "solo_publicos": c.get("solo_publicos") is True,
                  "valor": None if c.get("valor") is None else _numero(c, "valor", 0, 1_000)}
        else:
            giro = c.get("giro")
            if not isinstance(giro, str) or not 1 <= len(giro.strip()) <= 60:
                raise ConsultaInvalida("el giro es un texto de hasta 60 caracteres")
            if c.get("radio_m") not in RADIOS_M:
                raise ConsultaInvalida(f"radio_m es uno de {RADIOS_M}")
            v |= {"giro": giro.strip(), "radio_m": c["radio_m"], "valor": _numero(c, "valor", 0, 10_000)}
        salida.append(v)
    return salida


def _nombre_punto(nombre) -> str:
    # Lo pone la plantilla ("del restaurante"); se recorta y se limpia por si acaso.
    if not isinstance(nombre, str) or not nombre.strip():
        return "del punto"
    return re.sub(r"[^\w\s.,áéíóúüñÁÉÍÓÚÜÑ-]", "", nombre.strip())[:40]
