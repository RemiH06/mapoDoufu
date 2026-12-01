-- Sesión 29b: zona común (zona.py). Metrópolis de México 2020 (SEDATU, CONAPO e
-- INEGI) con sus municipios, y las colonias del índice de marginación urbana 2020
-- de CONAPO (docs/fuentes/zonas.md).
CREATE TABLE IF NOT EXISTS metropolis (
    clave       TEXT PRIMARY KEY,   -- 14.1.01: estado, tipo (1 ZM, 2 municipal, 3 conurbada), número
    nombre      TEXT NOT NULL,
    tipo        TEXT NOT NULL,
    cvegeos     TEXT[] NOT NULL,
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS colonias (
    cve_col     TEXT PRIMARY KEY,   -- 14098_0135
    nombre      TEXT NOT NULL,
    nombre_norm TEXT NOT NULL,      -- minúsculas y sin acentos, para buscar
    cve_ent     TEXT NOT NULL,
    cve_mun     TEXT NOT NULL,
    nom_mun     TEXT,
    clasif      TEXT,               -- Colonia, Fraccionamiento, Barrio...
    pobtot      DOUBLE PRECISION,   -- estimada por CONAPO
    geom        geometry(MultiPolygon, 4326) NOT NULL,
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_colonias_geom ON colonias USING GIST (geom);
CREATE INDEX IF NOT EXISTS idx_colonias_mun ON colonias (cve_ent, cve_mun);
-- Polígonos de código postal de SEPOMEX (Correos de México, datos.gob.mx), uno
-- por estado. No se usa el CP de CONAPO: junta varios en una colonia.
CREATE TABLE IF NOT EXISTS codigos_postales (
    cp          TEXT PRIMARY KEY,
    cve_ent     TEXT NOT NULL,
    geom        geometry(MultiPolygon, 4326) NOT NULL,
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_cp_geom ON codigos_postales USING GIST (geom);

-- Sesión 29h: las variables de cada municipio y colonia para buscar zonas parecidas
-- (similares.py, `cli similares`). Se calcula de las demás tablas: se puede borrar.
CREATE TABLE IF NOT EXISTS similares_zonas (
    nivel       TEXT NOT NULL,      -- municipio | colonia
    clave       TEXT NOT NULL,      -- clave de zona: mun:14039, col:14098_0135
    nombre      TEXT NOT NULL,
    detalle     TEXT,
    cve_ent     TEXT NOT NULL,
    mun         TEXT NOT NULL,      -- cve_ent || cve_mun
    pobtot      INTEGER,
    valores     JSONB NOT NULL,     -- {variable: valor o null}
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (nivel, clave)
);
