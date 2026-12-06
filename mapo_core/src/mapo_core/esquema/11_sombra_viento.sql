-- Sesión 37: sombra de edificios por manzana y viento por AGEB (docs/producto/caminabilidad.md).

-- Altura de Open Buildings 2.5D (Google, 2023, 4 m) y sombra de los edificios sobre la franja
-- de 4 m alrededor de cada manzana, en las metrópolis con rásteres
-- (scripts/caminabilidad/edificios.py). Porcentajes; NULL sin píxeles.
CREATE TABLE IF NOT EXISTS fuente_sombra_manzana (
    cvegeo          TEXT PRIMARY KEY,
    metropoli       TEXT NOT NULL,
    px_banqueta     INTEGER NOT NULL,
    edificio_pct    REAL,
    altura_media_m  REAL,
    altura_max_m    REAL,
    sombra_jun_09   REAL,
    sombra_jun_12   REAL,
    sombra_jun_15   REAL,
    sombra_dic_09   REAL,
    sombra_dic_12   REAL,
    sombra_dic_15   REAL,
    actualizado     TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Velocidad media del viento a 10 m del Global Wind Atlas 4.0 (DTU, unos 270 m) por AGEB
-- urbana: la media de los píxeles con el centro dentro o, si no hay, el del centro de la AGEB.
CREATE TABLE IF NOT EXISTS fuente_viento_ageb (
    cvegeo      TEXT PRIMARY KEY,
    cve_ent     TEXT NOT NULL,
    cve_mun     TEXT NOT NULL,
    viento_ms   REAL,
    px          SMALLINT NOT NULL,
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_viento_mun ON fuente_viento_ageb (cve_ent, cve_mun);
