"""Criterio "calle" de las metas (sesión 60, docs/producto/metas.md): cómo es la calle del
AGEB, con lo mismo que pinta "Calle a pie" por manzana (`caminabilidad.INDICADORES`).

- Alumbrado y banqueta: metros de calle con el elemento entre metros con dato, sumados en
  el AGEB (no el promedio de los porcentajes de sus manzanas).
- Copa de los árboles y calor del suelo: la mediana de sus manzanas, como en /perfil.

Con dato en menos de la mitad del AGEB no se dice nada: queda sin dato."""

from __future__ import annotations

from mapo_core import metas

# Con menos parte del AGEB medida, la cifra sería de unas cuantas manzanas.
COBERTURA_MINIMA = 0.5

# Clave: (columna de arriba, columna de los metros con dato) de fuente_frentes_manzana.
_METROS = {"alumbrado_calle": ("m_alumbrado_calle", "m_alumbrado_calle_dato"),
           "banqueta_metros": ("m_banqueta", "m_banqueta_dato")}
_AMBIENTE = {"dosel": "dosel_franja_pct", "temperatura": "lst_c"}

_FRASE = {
    "alumbrado_calle": ("{rel} de la calle con alumbrado", " %", 0),
    "banqueta_metros": ("{rel} del frente de las manzanas con banqueta", " %", 0),
    "dosel": ("{rel} de la calle bajo copa de árbol", " %", 1),
    "temperatura": ("{rel} en el suelo, de día", " °C", 1),
}
# Como se llama si la zona no tiene el dato y no hay cifra que decir.
_TITULO = {"alumbrado_calle": "Parte de la calle con alumbrado", "banqueta_metros": "Frente con banqueta",
           "dosel": "Calle bajo copa de árbol", "temperatura": "Temperatura del suelo, de día"}
# El encabezado de su columna en la tabla de lugares.
CORTO = {"alumbrado_calle": "Con alumbrado", "banqueta_metros": "Con banqueta", "dosel": "Bajo copa",
         "temperatura": "Calor del suelo"}
_METODO = {
    "alumbrado_calle": "Metros de calle con alumbrado de cualquier lado, entre los metros con dato (Censo 2020, "
                       "entorno urbano). Dice si había luminaria en 2020, no si prende.",
    "banqueta_metros": "Metros de frente de manzana con banqueta, entre los metros con dato (Censo 2020, entorno "
                       "urbano). No dice su ancho ni su estado.",
    "dosel": "Mediana de las manzanas: parte de la franja de calle bajo copa de árbol (Meta y WRI). Solo en "
             "algunas metrópolis.",
    "temperatura": "Mediana de las manzanas: temperatura de la superficie en días despejados (Landsat), no la del aire. "
                   "Solo en algunas metrópolis.",
}


def _sql(indicador: str) -> str:
    """Valor y parte medida, por AGEB y (con `ageb` nulo) de todos juntos."""
    if indicador in _METROS:
        con, dato = _METROS[indicador]
        valor = f"100.0 * sum(x.{con}) / nullif(sum(x.{dato}), 0)"
        parte = f"sum(x.{dato})::float / nullif(sum(x.m_calle), 0)"
        tabla = "fuente_frentes_manzana"
    else:
        columna = _AMBIENTE[indicador]
        valor = f"percentile_cont(0.5) WITHIN GROUP (ORDER BY x.{columna})"
        parte = f"count(x.{columna})::float / count(*)"
        tabla = "fuente_ambiente_manzana"
    return f"""SELECT m.ageb AS clave, ({valor})::float AS valor, ({parte})::float AS parte
               FROM manzanas m LEFT JOIN {tabla} x ON x.cvegeo = m.cvegeo
               WHERE m.ageb = ANY(%s) GROUP BY GROUPING SETS ((m.ageb), ())"""


async def criterio(conn, lugares: list[dict], c: dict) -> metas.Resultado:
    indicador = c["indicador"]
    frase, unidad, decimales = _FRASE[indicador]
    agebs = [u["clave"] for u in lugares if u["tipo"] == "ageb"]
    filas = await (await conn.execute(_sql(indicador), (agebs,))).fetchall()
    de_todos = next((v for clave, v, _ in filas if clave is None), None)
    por_ageb = {clave: v for clave, v, parte in filas
                if clave is not None and v is not None and (parte or 0) >= COBERTURA_MINIMA}
    valores = [por_ageb.get(u["clave"]) for u in lugares]
    cita = {"fuente": "calle", "indicador": indicador}
    metodo = (f"{_METODO[indicador]} Con dato en menos de la mitad del AGEB, o en una localidad sin manzanas, queda "
              "sin dato.")
    if not por_ageb:
        return metas.Resultado(valores, [None] * len(lugares), _TITULO[indicador], metodo, cita,
                               aviso="la zona no tiene ese dato")
    de_zona = c["valor"] is None
    umbral = round(de_todos if de_zona else c["valor"], decimales)
    texto = frase.format(rel=metas._rel(c["op"], metas._n(umbral, decimales) + unidad))
    return metas.Resultado(valores, [metas.cumple(v, c["op"], umbral) for v in valores],
                           texto[0].upper() + texto[1:] + (" (lo de la zona entera)" if de_zona else ""),
                           metodo, cita, umbral=umbral)
