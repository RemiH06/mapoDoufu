-- Sesión 29i: logística. Tarifas de CAPUFE por plaza y tramo, casetas de OSM con su
-- plaza si se emparejó (docs/fuentes/casetas.md) y precio de combustible por estado
-- de la CRE (docs/fuentes/combustible.md; cve_ent '00' es el nacional).
CREATE TABLE IF NOT EXISTS fuente_casetas_tarifas (
    plaza_clave   TEXT NOT NULL,    -- la de CAPUFE (119) o n:NOMBRE si no tiene
    plaza_nombre  TEXT NOT NULL,
    tramo         TEXT NOT NULL,
    red           TEXT,             -- RED FONADIN | FIDEICOMISO NO.358 | ...
    sentido       TEXT,             -- D (directo) | I1 | I2 (intermedios) | null
    tarifas       JSONB NOT NULL,   -- {clase: pesos con IVA o null}
    vigente_desde DATE NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_casetas_tarifas_plaza ON fuente_casetas_tarifas (plaza_clave);
CREATE TABLE IF NOT EXISTS fuente_casetas_osm (
    osm_id      TEXT PRIMARY KEY,   -- n123 o w123
    nombre      TEXT,
    operador    TEXT,
    tipo        TEXT NOT NULL,      -- caseta | arco
    plaza_clave TEXT,               -- de CAPUFE; null sin empate
    empate      TEXT,               -- número y nombre | nombre
    fecha       DATE NOT NULL,      -- fecha del pbf
    geom        geometry(Point, 4326) NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_casetas_osm_geom ON fuente_casetas_osm USING gist (geom);
CREATE TABLE IF NOT EXISTS fuente_combustible_precios (
    cve_ent     TEXT NOT NULL,
    producto    TEXT NOT NULL,      -- regular | premium | diesel
    mediana     DOUBLE PRECISION NOT NULL,
    p25         DOUBLE PRECISION NOT NULL,
    p75         DOUBLE PRECISION NOT NULL,
    estaciones  INTEGER NOT NULL,
    fecha       DATE NOT NULL,
    PRIMARY KEY (cve_ent, producto)
);
