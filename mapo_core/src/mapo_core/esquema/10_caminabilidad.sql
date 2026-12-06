-- Sesión 36: caminabilidad por manzana y AGEB (docs/producto/caminabilidad.md).

-- Características del Entorno Urbano 2020 de INEGI resumidas por manzana (entorno_urbano.py).
-- Cada elemento es el % de los frentes que son calle y traen dato (sí o no) que lo tienen;
-- NULL si ningún frente lo trae. `frentes` son los que son calle; `frentes_sin_dato`, los de
-- esos que INEGI no especificó.
CREATE TABLE IF NOT EXISTS fuente_entorno_manzana (
    cvegeo               TEXT PRIMARY KEY,
    cve_ent              TEXT NOT NULL,
    cve_mun              TEXT NOT NULL,
    ageb                 TEXT NOT NULL,
    frentes              SMALLINT NOT NULL,
    frentes_sin_dato     SMALLINT NOT NULL,
    banqueta             SMALLINT,
    guarnicion           SMALLINT,
    rampa                SMALLINT,
    paso_peatonal        SMALLINT,
    semaforo_peatonal    SMALLINT,
    alumbrado            SMALLINT,
    arboles              SMALLINT,
    restriccion_peatones SMALLINT,
    puesto_semifijo      SMALLINT,
    puesto_ambulante     SMALLINT,
    transporte_colectivo SMALLINT,
    parada               SMALLINT,
    ciclovia             SMALLINT,
    recubrimiento        SMALLINT,
    actualizado          TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_entorno_mun ON fuente_entorno_manzana (cve_ent, cve_mun);

-- Por AGEB urbana (caminabilidad.py): cruces de calles de OSM (los nodos a 12 m o menos
-- cuentan como uno), calles sin salida, perímetro mediano de sus manzanas y la mezcla de
-- los negocios de DENUE (entropía de sus sectores, de 0 a 1).
CREATE TABLE IF NOT EXISTS fuente_caminabilidad_ageb (
    cvegeo              TEXT PRIMARY KEY,
    cve_ent             TEXT NOT NULL,
    cve_mun             TEXT NOT NULL,
    km2                 DOUBLE PRECISION NOT NULL,
    cruces              INTEGER NOT NULL,
    puntas              INTEGER NOT NULL,
    perimetro_manzana_m DOUBLE PRECISION,
    negocios            INTEGER NOT NULL,
    sectores            SMALLINT NOT NULL,
    mezcla              DOUBLE PRECISION,
    actualizado         TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_caminabilidad_mun ON fuente_caminabilidad_ageb (cve_ent, cve_mun);

-- Temperatura de superficie (Landsat, 30 m) y dosel (10 m) por manzana de las metrópolis con
-- rásteres (scripts/caminabilidad/ambiente_manzanas.py). Sin píxel de temperatura, NULL.
CREATE TABLE IF NOT EXISTS fuente_ambiente_manzana (
    cvegeo            TEXT PRIMARY KEY,
    metropoli         TEXT NOT NULL,
    lst_c             REAL,
    px_lst            SMALLINT NOT NULL,
    dosel_franja_pct  REAL,
    dosel_manzana_pct REAL,
    actualizado       TIMESTAMPTZ NOT NULL DEFAULT now()
);
