"""El papel "Clima y ambiente" de /perfil (ambiente_era5.py y ambiente_agua.py), contra la
base de test con renglones puestos a mano alrededor de un círculo en (-105, 20)."""

from mapo_core import ambiente_agua as agua
from mapo_core import ambiente_era5 as era5
from mapo_core import husos

CIRCULO = {"tipo": "circulo", "lon": -105.0, "lat": 20.0, "radio_m": 1000}


def test_direccion_de_donde_viene_el_viento():
    assert era5.direccion(1.0, 0.0) == 270  # sopla hacia el este: viene del oeste
    assert era5.direccion(0.0, -1.0) == 0  # sopla hacia el sur: viene del norte
    assert era5._rumbo(250) == "del oeste"


def test_la_mediana_dice_si_cae_en_un_limite():
    m = agua.mediana([(10.0, "<"), (10.0, "<"), (240.0, None)])
    assert m == {"valor": 10.0, "limite": True, "signo": "<", "muestras": 3, "limites": 2}
    assert agua.mediana([(5.0, None), (30.0, ""), (240.0, "<")])["limite"] is False


async def _mensual(conn, clave, anio, mes, temp, lluvia, nivel="municipio"):
    await conn.execute(
        "INSERT INTO fuente_era5_mensual (nivel, clave, variable, anio, mes, valor, celdas) VALUES"
        " (%s, %s, 'temperatura', %s, %s, %s, 1), (%s, %s, 'precipitacion', %s, %s, %s, 1)",
        (nivel, clave, anio, mes, temp, nivel, clave, anio, mes, lluvia))


async def test_climograma_solo_con_anios_completos(conn):
    for mes in range(1, 13):
        await _mensual(conn, "99001", 2000, mes, 20.0, 10.0)
        await _mensual(conn, "99001", 2001, mes, 22.0, 30.0)
    await _mensual(conn, "99001", 2002, 1, 40.0, 0.0)  # año a medias: no entra
    f = await era5.fuente(conn, "municipios", ["99001"], ["99"])
    assert f == {"nivel": "municipio", "claves": ["99001"]}
    m = await era5.mensual(conn, f)
    assert (m["desde"], m["hasta"]) == (2000, 2001)
    assert m["meses"][0] == {"mes": 1, "temperatura": 21.0, "precipitacion": 20}
    assert [a["dif_precipitacion"] for a in m["anios"]] == [-50, 50]
    assert "el más seco, 2000 (-50 %" in m["hechos"][1]
    # Sin ERA5 de todos sus municipios, la zona usa su estado.
    assert (await era5.fuente(conn, "municipios", ["99001", "99002"], ["99"]))["nivel"] == "estado"


async def test_sesgo_contra_la_normal_del_sina_sin_confundir_estados(conn):
    await conn.execute("INSERT INTO entidades (cve_ent, nombre) VALUES ('98', 'Prueba Sur'), ('97', 'Prueba')")
    await conn.execute(
        "INSERT INTO fuente_sina (tema, nivel, clave, nombre, variable, valor, atributos) VALUES"
        " ('precipitacion_normal', 'estado', 'Prueba', 'Prueba', 'anual', 1000, '{}'),"
        " ('precipitacion_normal', 'estado', 'Prueba Sur', 'Prueba Sur', 'anual', 500, '{}')")
    for mes in range(1, 13):
        await _mensual(conn, "98", 2000, mes, 20.0, 50.0, nivel="estado")
    s = await era5.sesgo(conn, ["98"])
    assert s == [{"cve_ent": "98", "estado": "Prueba Sur", "normal_mm": 500, "era5_mm": 600, "razon": 1.2}]


async def test_temperatura_por_hora_local(conn):
    for hora_utc in range(24):
        await conn.execute(
            "INSERT INTO fuente_era5_hora (nivel, clave, variable, mes, hora_utc, valor, anios, celdas) VALUES"
            " ('estado', '96', 'temperatura', 5, %s, %s, 10, 1)", (hora_utc, 30.0 if hora_utc == 22 else 15.0))
    t = await era5.temperatura_hora(conn, {"nivel": "estado", "claves": ["96"]}, ["96"])
    assert t["horas"][4][16] == 30.0  # 22 UTC son las 16 h del centro
    assert t["hechos"] == ["En mayo, de 15 °C a las 0 h a 30 °C a las 16 h."]
    assert t["horas"][0][0] is None


async def test_viento_por_hora_local(conn):
    for hora_utc in range(24):
        await conn.execute(
            "INSERT INTO fuente_era5_hora (nivel, clave, variable, mes, hora_utc, valor, anios, celdas) VALUES"
            " ('estado', '96', 'viento_u', 4, %s, %s, 10, 1), ('estado', '96', 'viento_v', 4, %s, 0, 10, 1)",
            (hora_utc, 3.0 if hora_utc == 21 else 0.5, hora_utc))
    v = await era5.viento(conn, {"nivel": "estado", "claves": ["96"]}, ["96"])
    assert v["horas"][3][15] == {"de": 270, "ms": 3.0}  # 21 UTC son las 15 h del centro
    assert v["hechos"] == ["En abril, el más fuerte a las 15 h: del oeste, a 3.0 m/s o más."]
    assert v["horas"][0][0] is None


async def test_clima_a_cada_hora_con_el_verano_de_la_frontera(conn):
    for mes, hora_utc, u in ((6, 16, 4.0), (6, 17, 1.0), (12, 17, 0.0), (6, 15, 2.0)):
        await conn.execute(
            "INSERT INTO fuente_era5_hora (nivel, clave, variable, mes, hora_utc, valor, anios, celdas) VALUES"
            " ('estado', '02', 'viento_u', %s, %s, %s, 10, 1), ('estado', '02', 'viento_v', %s, %s, -1.0, 10, 1)",
            (mes, hora_utc, u, mes, hora_utc))
    await conn.execute(
        "INSERT INTO fuente_era5_hora (nivel, clave, variable, mes, hora_utc, valor, anios, celdas) VALUES"
        " ('estado', '02', 'temperatura', 12, 23, 24.26, 10, 1), ('estado', '02', 'temperatura', 7, 22, 30, 10, 1),"
        " ('estado', '02', 'nubes', 12, 23, 61.6, 10, 1)")
    zona = husos.de_zona(["02"], ["02004"])
    v = await era5.clima_hora(conn, {"nivel": "estado", "claves": ["02"]}, zona)
    # En junio Tijuana va a UTC-7: las 9 h son las 16 UTC, no las 17.
    assert v["horas"]["jun_09"] == {"de": 284, "rumbo": "del oeste", "ms": 4.1}
    assert v["horas"]["jun_08"] == {"de": 297, "rumbo": "del noroeste", "ms": 2.2}
    # En diciembre, a UTC-8: las 9 h son las 17 UTC.
    assert v["horas"]["dic_09"] == {"de": 0, "rumbo": "del norte", "ms": 1.0}
    # La temperatura y las nubes, sin viento; lo que falta no se escribe, y solo junio y diciembre.
    assert v["horas"]["dic_15"] == {"t": 24.3, "nubes": 62}
    assert not any(k.startswith("jul") for k in v["horas"])
    assert "jun_12" not in v["horas"] and v["anios"] == 10
    assert husos.de_zona(["08"], ["08037"]) == "America/Ciudad_Juarez"
    assert husos.de_zona(["14"], ["14039"]) == "America/Mexico_City"


async def test_aire_avisa_y_calla_segun_las_horas_fuera_de_rango(conn):
    await conn.execute(
        "INSERT INTO fuente_sinaica_estaciones (id, nombre, parametros, geom) VALUES"
        " (9001, 'Dentro', '{PM2.5}', ST_SetSRID(ST_MakePoint(-105, 20), 4326)),"
        " (9002, 'Lejos', '{PM2.5}', ST_SetSRID(ST_MakePoint(-104, 20), 4326))")
    for dia in range(1, 11):
        for estacion, parametro, fuera in ((9001, "PM2.5", 2), (9001, "PM10", 10), (9002, "PM2.5", 0)):
            await conn.execute(
                "INSERT INTO fuente_sinaica_diario (estacion_id, parametro, fecha, unidad, horas, promedio, horas_cero,"
                " horas_fuera) VALUES (%s, %s, %s, 'µg/m³', 20, %s, 0, %s)",
                (estacion, parametro, f"2024-01-{dia:02d}", 10.0 + dia, fuera))
    # El año en curso no cuenta: el último completo es 2024.
    await conn.execute(
        "INSERT INTO fuente_sinaica_diario (estacion_id, parametro, fecha, unidad, horas, promedio, horas_cero,"
        " horas_fuera) VALUES (9001, 'PM2.5', '2025-01-01', 'µg/m³', 20, 1, 0, 0),"
        " (9001, 'PM10', '2025-01-01', 'µg/m³', 20, 1, 0, 0)")
    a = await agua.aire(conn, CIRCULO, ["14"])
    assert [e["nombre"] for e in a["estaciones"]] == ["Dentro"]
    pm25, pm10 = a["estaciones"][0]["parametros"]["PM2.5"], a["estaciones"][0]["parametros"]["PM10"]
    assert (pm25["anio"], pm25["promedio"], pm25["peor_dia"], pm25["fuera_pct"]) == (2024, 15.5, 20.0, 9.1)
    assert "léase con cuidado" in pm25["aviso"]
    assert pm10["promedio"] is None and pm10["aviso"].startswith("Sin cifra")
    assert (await agua.aire(conn, CIRCULO, ["09"]))["cdmx"] is True


async def test_renameca_con_limites_y_cloracion_por_municipio(conn):
    await conn.execute(
        "INSERT INTO fuente_renameca_historico_sitios (clave, nombre, geom) VALUES"
        " ('S1', 'Sitio', ST_SetSRID(ST_MakePoint(-105, 20), 4326))")
    for anio, valor, censura in ((2013, 240.0, ""), (2013, 10.0, "<"), (2013, 10.0, "<"), (2022, 30.0, "")):
        await conn.execute(
            "INSERT INTO fuente_renameca_resultados (clave_sitio, clave_monitoreo, anio, parametro, valor, censura)"
            " VALUES ('S1', %s, %s, 'COLI_FEC', %s, %s)", (f"M{anio}{valor}", anio, valor, censura))
    r = await agua.renameca(conn, CIRCULO)
    assert r["sitios"] == 1
    coli = r["parametros"][0]
    assert coli["clave"] == "COLI_FEC"
    assert coli["anios"][0] == {"anio": 2013, "valor": 10.0, "limite": True, "signo": "<", "muestras": 3, "limites": 2}
    await conn.execute(
        "INSERT INTO fuente_sina (tema, nivel, clave, nombre, anio, variable, valor, atributos) VALUES"
        " ('cloracion', 'municipio', '99001', 'Prueba', 2010, 'eficiencia_cloracion_pct', 80, '{}'),"
        " ('cloracion', 'municipio', '99001', 'Prueba', 2023, 'eficiencia_cloracion_pct', 95, '{}')")
    assert await agua.cloracion(conn, ["99001"]) == [{"cvegeo": "99001", "nombre": "Prueba", "2010": 80, "2023": 95}]


def test_resumen_de_un_raster_continuo_y_categorico():
    import numpy as np

    from mapo_core import inegi_climas

    assert inegi_climas.resumen(np.array([19.0, 21.0, 20.0]), None) == {
        "valor": 20.0, "minimo": 19.0, "maximo": 21.0, "clases": None, "celdas": 3}
    meses = inegi_climas.VARIABLES["mes_calido"][1]
    assert inegi_climas.resumen(np.array([5, 5, 5, 6]), meses)["clases"] == {"mayo": 75.0, "junio": 25.0}
    assert inegi_climas.resumen(np.array([]), None) is None


def test_tendencia_solo_si_el_indice_pasa_lo_suficiente():
    from mapo_core.ambiente_inegi import tendencia

    assert tendencia("tr20", 0.9, 0.9, True) is None  # casi nunca hay noches de 20 °C
    assert tendencia("su25", 361.0, -1.4, True) is None  # casi todos los días pasan de 25 °C
    assert tendencia("su25", 298.0, -52.0, False) == "no significativa"
    assert tendencia("cdd", 101.0, -5.5, True) == "significativa"
    assert tendencia("prcptot", 30.0, 5.0, True) is None


async def test_normales_de_varios_municipios_pesadas_por_pixeles(conn):
    from mapo_core.ambiente_inegi import normales

    await conn.execute(
        "INSERT INTO fuente_inegi_climas (nivel, clave, variable, valor, minimo, maximo, clases, celdas) VALUES"
        " ('municipio', '99001', 'temperatura_media', 20, 19, 21, NULL, 300),"
        " ('municipio', '99002', 'temperatura_media', 24, 23, 26, NULL, 100),"
        " ('municipio', '99001', 'mes_calido', NULL, NULL, NULL, '{\"mayo\": 100}', 300),"
        " ('municipio', '99002', 'mes_calido', NULL, NULL, NULL, '{\"junio\": 100}', 100)")
    n = await normales(conn, {"nivel": "municipio", "claves": ["99001", "99002"]})
    assert n["temperatura_media"] == {"valor": 21.0, "minimo": 19.0, "maximo": 26.0}
    assert n["mes_calido"] == {"clases": [["mayo", 75.0], ["junio", 25.0]]}


async def test_extremos_de_las_estaciones_cercanas_de_registro_mas_largo(conn):
    from mapo_core.ambiente_inegi import extremos

    for estacion, inicio, lon in (("E1", 1930, -105.0), ("E2", 1980, -105.01), ("E3", 1920, -104.5)):
        await conn.execute(
            "INSERT INTO fuente_inegi_extremos (estacion, nombre, inicio, fin, anios, indice, promedio, tendencia_anual,"
            " cambio_periodo, significativa, geom) VALUES (%s, %s, %s, 2010, 40, 'su25', 300, -0.5, -40, false,"
            " ST_SetSRID(ST_MakePoint(%s, 20), 4326))", (estacion, f"Estación {estacion}", inicio, lon))
    e = await extremos(conn, CIRCULO)
    assert [s["nombre"] for s in e] == ["Estación E1", "Estación E2"]  # E3 queda a 50 km
    assert e[0]["indices"]["su25"] == {"promedio": 300, "cambio": -40, "tendencia": "no significativa"}


async def test_censos_economicos_por_sectores_con_reservados(conn, pool_de_una_conexion):
    from mapo_core import censos_economicos

    await conn.execute(
        "INSERT INTO fuente_ce2024_municipal (cve_ent, cve_mun, sector, nombre, ue, personal, vacb) VALUES"
        " ('99', '001', '46', 'Comercio al por menor', 100, 300, 50),"
        " ('99', '002', '46', 'Comercio al por menor', 50, NULL, NULL),"
        " ('99', '001', 'total', 'Todos los sectores', 400, 1000, 500),"
        " ('99', '002', 'total', 'Todos los sectores', 200, 500, 100),"
        " ('99', '001', '72', 'Alojamiento', 30, 90, 20)")
    uno = await censos_economicos.por_sectores(pool_de_una_conexion, "99", ["001"], ["46", "72"])
    assert [s["sector"] for s in uno["sectores"]] == ["46", "72"]
    assert uno["sectores"][0] | {} == {"sector": "46", "nombre": "Comercio al por menor", "unidades": 100,
                                       "personal": 300, "valor_agregado": 50, "pct_personal": 30.0,
                                       "reservados": 0, "municipios": 1}
    dos = await censos_economicos.por_sectores(pool_de_una_conexion, "99", ["001", "002"], ["46"])
    assert dos["sectores"][0]["personal"] is None and dos["sectores"][0]["reservados"] == 1
    assert await censos_economicos.por_sectores(pool_de_una_conexion, "99", ["001"], ["11"]) is None
