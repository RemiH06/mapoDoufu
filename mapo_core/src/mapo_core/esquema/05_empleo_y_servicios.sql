-- Empleo formal del IMSS (sesión 25). Ver docs/fuentes/imss.md. Un renglón por
-- mes, clave de municipio del IMSS y grupo de actividad.
CREATE TABLE IF NOT EXISTS fuente_imss_asegurados (
    periodo             DATE NOT NULL,      -- último día del mes
    cve_ent             TEXT NOT NULL,
    cve_mun             TEXT NOT NULL,      -- '000': sin municipio (CDMX entera, claves sin equivalencia)
    clave_imss          TEXT NOT NULL,      -- cve_municipio del IMSS ('NA' en la CDMX)
    division            TEXT NOT NULL,      -- sector_economico_1; '' asegurados sin empleo
    grupo               TEXT NOT NULL,      -- sector_economico_2
    asegurados          INTEGER NOT NULL,
    sin_empleo          INTEGER NOT NULL,   -- no_trabajadores
    puestos             INTEGER NOT NULL,   -- ta
    permanentes         INTEGER NOT NULL,   -- tpu + tpc
    eventuales          INTEGER NOT NULL,   -- teu + tec
    puestos_con_salario INTEGER NOT NULL,   -- ta_sal
    masa_salarial       DOUBLE PRECISION NOT NULL,  -- masa_sal_ta, pesos diarios
    puestos_rango_tope  INTEGER NOT NULL,   -- ta en rango_uma W25 (más de 24 y hasta 25 UMA)
    actualizado         TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (periodo, cve_ent, clave_imss, division, grupo)
);
CREATE INDEX IF NOT EXISTS idx_imss_mun ON fuente_imss_asegurados (cve_ent, cve_mun, periodo);

-- Establecimientos de salud (CLUES de la DGIS, sesión 26). Ver docs/fuentes/clues.md.
CREATE TABLE IF NOT EXISTS fuente_clues (
    clues           TEXT PRIMARY KEY,
    cve_institucion TEXT NOT NULL,
    institucion     TEXT NOT NULL,
    cve_ent         TEXT NOT NULL,
    cve_mun         TEXT NOT NULL,
    cve_loc         TEXT NOT NULL,
    tipo            TEXT NOT NULL,      -- DE CONSULTA EXTERNA, DE HOSPITALIZACIÓN, DE APOYO, DE ASISTENCIA SOCIAL
    tipologia       TEXT NOT NULL,
    subtipologia    TEXT NOT NULL,
    nombre          TEXT NOT NULL,
    estatus         TEXT NOT NULL,      -- EN OPERACION, FUERA DE OPERACION...
    nivel           TEXT NOT NULL,
    estrato         TEXT NOT NULL,
    unidad_movil    TEXT NOT NULL,      -- '' si es fija
    publica         BOOLEAN NOT NULL,
    lat             DOUBLE PRECISION,
    lon             DOUBLE PRECISION,
    geom            geometry(Point, 4326),
    corte           TEXT NOT NULL,      -- mes del catálogo, AAAA-MM
    actualizado     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_clues_ent ON fuente_clues (cve_ent, tipo);

-- Accesibilidad a servicios (sesión 26). Ver docs/producto/accesibilidad.md. Minutos
-- de cada AGEB urbano o localidad sin AGEB a su servicio más cercano por calle.
CREATE TABLE IF NOT EXISTS accesibilidad_destinos (
    cve_ent   TEXT NOT NULL,
    servicio  TEXT NOT NULL,
    id        TEXT NOT NULL,      -- id de DENUE, CLUES o 'red|estación'
    nombre    TEXT NOT NULL,
    lat       DOUBLE PRECISION NOT NULL,
    lon       DOUBLE PRECISION NOT NULL,
    PRIMARY KEY (cve_ent, servicio, id)
);
CREATE TABLE IF NOT EXISTS accesibilidad_minutos (
    cve_ent   TEXT NOT NULL,
    servicio  TEXT NOT NULL,
    modo      TEXT NOT NULL,      -- pie | auto
    clave     TEXT NOT NULL,      -- cvegeo del AGEB (13) o de la localidad (9)
    cve_mun   TEXT NOT NULL,
    minutos   REAL,               -- null: ninguno de los vecinos tiene ruta
    destino   TEXT,               -- id del más cercano por calle
    linea_m   REAL NOT NULL,      -- metros en línea recta al más cercano en línea recta
    PRIMARY KEY (cve_ent, servicio, modo, clave)
);
CREATE INDEX IF NOT EXISTS idx_acc_minutos_mun ON accesibilidad_minutos (cve_ent, cve_mun, modo);
CREATE TABLE IF NOT EXISTS accesibilidad_cargas (
    cve_ent     TEXT NOT NULL,
    servicio    TEXT NOT NULL,
    modo        TEXT NOT NULL,
    origenes    INTEGER NOT NULL,
    destinos    INTEGER NOT NULL,
    sin_ruta    INTEGER NOT NULL,
    fuente      TEXT NOT NULL,      -- de dónde salieron los destinos, con su fecha
    red         TEXT NOT NULL,      -- datos de OSM y perfil de OSRM
    segundos    REAL NOT NULL,
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (cve_ent, servicio, modo)
);

-- Transporte público (sesión 27). Ver docs/fuentes/gtfs.md. Un feed GTFS por ciudad u
-- operador, o 'osm' para las rutas de OpenStreetMap (sin horarios).
CREATE TABLE IF NOT EXISTS transporte_feeds (
    feed          TEXT PRIMARY KEY,
    titulo        TEXT NOT NULL,
    productor     TEXT NOT NULL,
    licencia      TEXT,               -- clave de transporte.LICENCIAS; null: el feed no declara
    pagina        TEXT NOT NULL,
    url           TEXT NOT NULL,      -- de donde se bajó esta vez
    via           TEXT NOT NULL,      -- catálogo donde se encontró
    sha256        TEXT NOT NULL,
    bytes         BIGINT NOT NULL,
    vigencia_ini  DATE,
    vigencia_fin  DATE,
    fecha_ref     DATE,               -- miércoles con que se contaron las frecuencias
    viajes_dia    INTEGER NOT NULL,
    rutas         INTEGER NOT NULL,
    paradas       INTEGER NOT NULL,
    avisos        JSONB NOT NULL DEFAULT '[]',
    nota          TEXT NOT NULL DEFAULT '',
    frecuencia_util BOOLEAN NOT NULL DEFAULT true,  -- false: la misma en casi todas las rutas (relleno)
    actualizado   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS transporte_rutas (
    feed                TEXT NOT NULL,
    route_id            TEXT NOT NULL,
    agencia             TEXT NOT NULL,
    nombre_corto        TEXT NOT NULL,
    nombre_largo        TEXT NOT NULL,
    modo                TEXT NOT NULL,      -- transporte.MODOS
    color               TEXT NOT NULL,
    viajes_dia          INTEGER,            -- null en OSM
    salidas_pico        INTEGER,            -- pasadas de 7 a 9 del sentido más servido; null en OSM
    frecuencia_estimada BOOLEAN NOT NULL DEFAULT false,
    geom                geometry(MultiLineString, 4326) NOT NULL,
    PRIMARY KEY (feed, route_id)
);
CREATE INDEX IF NOT EXISTS idx_transporte_rutas_geom ON transporte_rutas USING gist (geom);
CREATE TABLE IF NOT EXISTS transporte_paradas (
    feed              TEXT NOT NULL,
    stop_id           TEXT NOT NULL,
    nombre            TEXT NOT NULL,
    lat               DOUBLE PRECISION NOT NULL,
    lon               DOUBLE PRECISION NOT NULL,
    geom              geometry(Point, 4326),
    cve_ent           TEXT,
    cve_mun           TEXT,
    pasadas_ruta_max  INTEGER,          -- de 7 a 9, de la ruta y sentido que más pasa; null en OSM
    pasadas           INTEGER,          -- de 7 a 9, todas las rutas
    rutas             INTEGER NOT NULL,
    PRIMARY KEY (feed, stop_id)
);
CREATE INDEX IF NOT EXISTS idx_transporte_paradas_mun ON transporte_paradas (cve_ent, cve_mun);

-- Sesión 32: Catálogo de Centros de Trabajo de la SEP (docs/fuentes/sep.md). Todas las
-- claves del catálogo; las escuelas son tipo 'escuela' o 'plantel (media superior)'.
CREATE TABLE IF NOT EXISTS fuente_sep_escuelas (
    cct           TEXT PRIMARY KEY,
    nombre        TEXT NOT NULL,
    cve_ent       TEXT NOT NULL,            -- los dos primeros caracteres de la clave
    municipio     TEXT,                     -- nombre, como lo da la SEP (sin clave)
    localidad     TEXT,
    ambito        TEXT,                     -- urbano | rural
    sostenimiento TEXT,                     -- público | privado
    tipo          TEXT,
    nivel         TEXT,                     -- preescolar, primaria, secundaria, media superior, ...
    subnivel      TEXT,
    turnos        INTEGER NOT NULL,         -- la SEP cuenta una escuela por turno
    geom          geometry(Point, 4326),    -- NULL si la coordenada cae fuera de México
    actualizado   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_sep_escuelas ON fuente_sep_escuelas (cve_ent, nivel);
