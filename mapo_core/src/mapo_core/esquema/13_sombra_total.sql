-- Sesión 41: sombra de árboles y relieve sobre la banqueta (docs/producto/caminabilidad.md,
-- "Sombra con árboles y relieve"). La de los edificios solos sigue en fuente_sombra_manzana.

-- Por manzana, en las metrópolis con rásteres (scripts/caminabilidad/arboles_relieve.py):
-- % de la franja de 4 m bajo copa de árbol (Meta y WRI, 1 m) y % a la sombra de los árboles,
-- del relieve (Copernicus GLO-30, hasta 10 km) y de todo junto (suelo, edificios y copa), el 21
-- de junio y el 21 de diciembre a las 9, 12 y 15 h. NULL sin banqueta.
CREATE TABLE IF NOT EXISTS fuente_sombra_total_manzana (
    cvegeo                TEXT PRIMARY KEY,
    metropoli             TEXT NOT NULL,
    px_banqueta           INTEGER NOT NULL,
    copa_pct              REAL,
    sombra_arboles_jun_09 REAL, sombra_arboles_jun_12 REAL, sombra_arboles_jun_15 REAL,
    sombra_arboles_dic_09 REAL, sombra_arboles_dic_12 REAL, sombra_arboles_dic_15 REAL,
    sombra_relieve_jun_09 REAL, sombra_relieve_jun_12 REAL, sombra_relieve_jun_15 REAL,
    sombra_relieve_dic_09 REAL, sombra_relieve_dic_12 REAL, sombra_relieve_dic_15 REAL,
    sombra_total_jun_09   REAL, sombra_total_jun_12   REAL, sombra_total_jun_15   REAL,
    sombra_total_dic_09   REAL, sombra_total_dic_12   REAL, sombra_total_dic_15   REAL,
    actualizado           TIMESTAMPTZ NOT NULL DEFAULT now()
);
