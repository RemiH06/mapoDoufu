CREATE EXTENSION IF NOT EXISTS postgis;
-- accesibilidad.py la usa; antes solo la creaba una migración de mapo y una base
-- limpia (la del CI) no la tenía.
CREATE EXTENSION IF NOT EXISTS unaccent;

CREATE TABLE IF NOT EXISTS entidades (
    cve_ent      TEXT PRIMARY KEY,
    nombre       TEXT NOT NULL,
    geom         geometry(MultiPolygon, 4326),
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_entidades_geom ON entidades USING GIST (geom);

CREATE TABLE IF NOT EXISTS municipios (
    cvegeo       TEXT PRIMARY KEY,
    cve_ent      TEXT NOT NULL,
    cve_mun      TEXT NOT NULL,
    nombre       TEXT NOT NULL,
    pob_total    INTEGER,
    geom         geometry(MultiPolygon, 4326),
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (cve_ent, cve_mun)
);
CREATE INDEX IF NOT EXISTS idx_municipios_ent  ON municipios (cve_ent);
CREATE INDEX IF NOT EXISTS idx_municipios_geom ON municipios USING GIST (geom);

CREATE TABLE IF NOT EXISTS agebs (
    cvegeo       TEXT PRIMARY KEY,
    cve_ent      TEXT NOT NULL,
    cve_mun      TEXT NOT NULL,
    cve_loc      TEXT,
    cve_ageb     TEXT NOT NULL,
    ambito       TEXT,
    geom         geometry(MultiPolygon, 4326),
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_agebs_mun  ON agebs (cve_ent, cve_mun);
-- Sesión 29e: el dibujo, simplificado como cobertura (geo_downloader.simplificar_cobertura).
ALTER TABLE agebs      ADD COLUMN IF NOT EXISTS geom_mapa geometry(MultiPolygon, 4326);
ALTER TABLE municipios ADD COLUMN IF NOT EXISTS geom_mapa geometry(MultiPolygon, 4326);
CREATE INDEX IF NOT EXISTS idx_agebs_geom ON agebs USING GIST (geom);

-- Localidades del ITER 2020, urbanas y rurales, con su punto (iter_downloader.py).
CREATE TABLE IF NOT EXISTS localidades (
    id           BIGINT GENERATED ALWAYS AS IDENTITY UNIQUE,
    cvegeo       TEXT PRIMARY KEY,
    cve_ent      TEXT NOT NULL,
    cve_mun      TEXT NOT NULL,
    cve_loc      TEXT NOT NULL,
    nombre       TEXT NOT NULL,
    nom_mun      TEXT,
    tamloc       SMALLINT,
    ambito       TEXT,
    altitud      INTEGER,
    pobtot       INTEGER,
    datos        JSONB NOT NULL,
    geom         geometry(Point, 4326) NOT NULL,
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_localidades_geom ON localidades USING GIST (geom);
CREATE INDEX IF NOT EXISTS idx_localidades_mun  ON localidades (cve_ent, cve_mun);
