-- Ambientales (sesión 22). Cargadas de los crudos (`cli ambiental`). Ver
-- docs/fuentes/ambientales.md y la ficha de cada fuente.
CREATE TABLE IF NOT EXISTS fuente_acuiferos (
    clave            TEXT PRIMARY KEY,   -- CLV_ACUI de Conagua (4 dígitos)
    nombre           TEXT NOT NULL,
    cve_ent          TEXT NOT NULL,      -- estado al que Conagua asigna el acuífero
    region           TEXT,               -- región hidrológico-administrativa
    area_km2         DOUBLE PRECISION,
    recarga          DOUBLE PRECISION,   -- hm³/año, todas las columnas de volumen
    descarga_natural DOUBLE PRECISION,   -- descarga natural comprometida (DNC)
    vcas             DOUBLE PRECISION,   -- concesionado o asignado en el REPDA
    veala            DOUBLE PRECISION,   -- en libre alumbramiento
    vaptyr           DOUBLE PRECISION,   -- pendiente de título y registro
    vaprh            DOUBLE PRECISION,   -- por reservas e instrumentos
    veas             DOUBLE PRECISION,   -- extracción total (suma de los cuatro)
    disponibilidad   DOUBLE PRECISION NOT NULL,  -- DMA: R - DNC - VEAS, negativa es déficit
    fecha_dof        DATE NOT NULL,
    geom             geometry(MultiPolygon, 4326),
    actualizado      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_acuiferos_geom ON fuente_acuiferos USING GIST (geom);

CREATE TABLE IF NOT EXISTS fuente_acuiferos_ordenamientos (
    id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tipo         TEXT NOT NULL,          -- veda, suspension, reglamento
    nombre       TEXT NOT NULL,
    nombre_dof   TEXT,
    fecha_dof    DATE,
    clave_acuifero TEXT,
    clasificacion TEXT,
    url_dof      TEXT,
    geom         geometry(MultiPolygon, 4326),
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_acu_ord_geom ON fuente_acuiferos_ordenamientos USING GIST (geom);

CREATE TABLE IF NOT EXISTS fuente_piezometria (
    pozo          TEXT PRIMARY KEY,
    nombre        TEXT,
    clave_acuifero TEXT,
    elev_brocal   DOUBLE PRECISION,      -- m sobre el nivel del mar
    pne           JSONB NOT NULL,        -- {"1996": m, ...} profundidad al nivel estático
    geom          geometry(Point, 4326) NOT NULL,
    actualizado   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_piezometria_geom ON fuente_piezometria USING GIST (geom);

CREATE TABLE IF NOT EXISTS fuente_renameca_sitios (
    clave        TEXT NOT NULL,
    tipo         TEXT NOT NULL,          -- superficial, subterranea
    nombre       TEXT,
    organismo    TEXT,
    estado       TEXT,
    municipio    TEXT,
    cuenca       TEXT,                   -- superficial: cuenca; subterránea: acuífero
    cuerpo       TEXT,
    subtipo      TEXT,
    periodo      TEXT NOT NULL,          -- '2012-2025': cada fila resume el periodo
    semaforo     TEXT,                   -- el de Conagua, tal cual
    parametros   JSONB NOT NULL,         -- {"DBO_mg/L": {"valor": "<2", "calidad": "Excelente"}}
    geom         geometry(Point, 4326),
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (tipo, clave)
);
CREATE INDEX IF NOT EXISTS idx_renameca_geom ON fuente_renameca_sitios USING GIST (geom);

CREATE TABLE IF NOT EXISTS fuente_repda_descargas (
    id            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    titulo        TEXT NOT NULL,
    anexo         TEXT,
    uso           TEXT,                  -- uso que ampara el título
    cve_ent       TEXT,
    cve_mun       TEXT,
    municipio     TEXT,
    cuenca        TEXT,
    volumen_anual DOUBLE PRECISION,      -- m³
    procedencia   TEXT,
    cuerpo_receptor TEXT,
    tipo_descarga TEXT,
    afluente      TEXT,
    forma         TEXT,
    fecha_registro DATE,
    geom          geometry(Point, 4326),
    actualizado   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_repda_desc_geom ON fuente_repda_descargas USING GIST (geom);

CREATE TABLE IF NOT EXISTS fuente_retc_establecimientos (
    anio         INTEGER NOT NULL,
    nra          TEXT NOT NULL,          -- número de registro ambiental
    scian        TEXT,
    actividad    TEXT,
    sector       TEXT,
    estado       TEXT,
    municipio    TEXT,
    geom         geometry(Point, 4326),
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (anio, nra)
);
CREATE INDEX IF NOT EXISTS idx_retc_est_geom ON fuente_retc_establecimientos USING GIST (geom);

CREATE TABLE IF NOT EXISTS fuente_retc_emisiones (
    anio           INTEGER NOT NULL,
    nra            TEXT NOT NULL,
    sustancia      TEXT NOT NULL,
    cas            TEXT,
    aire_kg        DOUBLE PRECISION,
    agua_kg        DOUBLE PRECISION,
    suelo_kg       DOUBLE PRECISION,
    transferencias JSONB NOT NULL,       -- {"reciclado": kg, ...}
    actualizado    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_retc_emi ON fuente_retc_emisiones (anio, nra);

CREATE TABLE IF NOT EXISTS fuente_siap_agricola (
    anio         INTEGER NOT NULL,
    cve_ent      TEXT NOT NULL,
    cve_mun      TEXT NOT NULL,
    ciclo        TEXT NOT NULL,
    modalidad    TEXT NOT NULL,          -- Riego o Temporal
    cultivo      TEXT NOT NULL,
    unidad       TEXT NOT NULL,          -- del volumen de producción
    sembrada     DOUBLE PRECISION,       -- ha
    cosechada    DOUBLE PRECISION,
    siniestrada  DOUBLE PRECISION,
    volumen      DOUBLE PRECISION,
    valor        DOUBLE PRECISION,       -- pesos de cada año, sin deflactar
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (anio, cve_ent, cve_mun, ciclo, modalidad, cultivo, unidad)
);
CREATE INDEX IF NOT EXISTS idx_siap_mun ON fuente_siap_agricola (cve_ent, cve_mun);

CREATE TABLE IF NOT EXISTS fuente_firms_focos (
    sensor       TEXT NOT NULL,          -- VIIRS_SNPP o MODIS
    fecha        DATE NOT NULL,
    hora         TEXT NOT NULL,          -- HHMM en UTC, como la publica FIRMS
    confianza    TEXT,                   -- VIIRS: l, n, h; MODIS: 0 a 100
    frp          DOUBLE PRECISION,       -- potencia radiativa, MW
    dia_noche    TEXT,
    tipo         SMALLINT,               -- 0 vegetación, 1 volcán, 2 fuente fija, 3 costa
    geom         geometry(Point, 4326) NOT NULL,
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_firms_geom  ON fuente_firms_focos USING GIST (geom);
CREATE INDEX IF NOT EXISTS idx_firms_fecha ON fuente_firms_focos (sensor, fecha);

CREATE TABLE IF NOT EXISTS fuente_uso_suelo (
    serie        SMALLINT NOT NULL,      -- 6 (2014) o 7 (2018)
    descripcion  TEXT NOT NULL,
    codigo       TEXT,
    geom         geometry(MultiPolygon, 4326) NOT NULL,
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_uso_suelo_geom ON fuente_uso_suelo USING GIST (geom);
CREATE INDEX IF NOT EXISTS idx_uso_suelo_serie ON fuente_uso_suelo (serie);

CREATE TABLE IF NOT EXISTS fuente_anp (
    id           TEXT PRIMARY KEY,
    nombre       TEXT NOT NULL,
    categoria    TEXT,
    estados      TEXT,
    superficie_ha DOUBLE PRECISION,      -- la del decreto, terrestre más marina
    terrestre_ha DOUBLE PRECISION,
    marina_ha    DOUBLE PRECISION,
    primer_decreto DATE,
    ultimo_dof   DATE,
    geom         geometry(MultiPolygon, 4326),
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_anp_geom ON fuente_anp USING GIST (geom);

CREATE TABLE IF NOT EXISTS fuente_sequia_municipal (
    cve_ent      TEXT NOT NULL,
    cve_mun      TEXT NOT NULL,
    fecha        DATE NOT NULL,          -- fecha de corte del Monitor
    categoria    TEXT NOT NULL,          -- D0 a D4, o 'sin' (sin anomalía)
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (cve_ent, cve_mun, fecha)
);
CREATE INDEX IF NOT EXISTS idx_sequia_fecha ON fuente_sequia_municipal (fecha);

CREATE TABLE IF NOT EXISTS fuente_defunciones_municipal (
    anio_registro INTEGER NOT NULL,
    cve_ent      TEXT NOT NULL,          -- de residencia habitual; '99' no especificado
    cve_mun      TEXT NOT NULL,
    causa        TEXT NOT NULL,          -- CIE-10 a tres caracteres (C34, N18...)
    sexo         SMALLINT NOT NULL,      -- 1 hombre, 2 mujer, 9 no especificado
    edad_grupo   SMALLINT NOT NULL,      -- edad_agru de INEGI (1 menores de un año ... 30 no especificada)
    defunciones  INTEGER NOT NULL,
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (anio_registro, cve_ent, cve_mun, causa, sexo, edad_grupo)
);
CREATE INDEX IF NOT EXISTS idx_defun_mun ON fuente_defunciones_municipal (cve_ent, cve_mun);

-- Sesión 32: calidad del aire de SINAICA (INECC), datos crudos sin validar
-- (docs/fuentes/sinaica.md). El catálogo completo del país y, por día, el resumen de
-- las horas de cada estación y parámetro, con su unidad. Nunca un índice.
CREATE TABLE IF NOT EXISTS fuente_sinaica_estaciones (
    id              INTEGER PRIMARY KEY,   -- id de estación de SINAICA
    nombre          TEXT NOT NULL,
    codigo          TEXT,
    red_id          INTEGER,
    cve_ent         TEXT,                  -- estadoId y municipioId que da SINAICA
    cve_mun         TEXT,
    elevacion       DOUBLE PRECISION,
    fecha_ini_datos DATE,
    fecha_fin_datos DATE,
    parametros      TEXT[] NOT NULL,       -- lo que mide (O3, PM2.5, ...)
    geom            geometry(Point, 4326), -- NULL si la coordenada cae fuera de México
    actualizado     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_sinaica_estaciones_geom ON fuente_sinaica_estaciones USING gist (geom);

CREATE TABLE IF NOT EXISTS fuente_sinaica_diario (
    estacion_id        INTEGER NOT NULL,
    parametro          TEXT NOT NULL,
    fecha              DATE NOT NULL,
    unidad             TEXT,
    horas              INTEGER NOT NULL,   -- horas dentro de rango ese día (de 24)
    promedio           DOUBLE PRECISION,   -- de esas horas; NULL si ninguna quedó
    minimo             DOUBLE PRECISION,
    maximo             DOUBLE PRECISION,
    horas_cero         INTEGER NOT NULL,   -- dentro de rango pero en cero: no es aire limpio
    horas_fuera        INTEGER NOT NULL,   -- fuera del rango físico (sinaica.RANGOS): no cuentan
    actualizado        TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (estacion_id, parametro, fecha)
);

-- Sesión 32: clima de ERA5 (Copernicus) por estado y municipio (docs/fuentes/era5.md).
-- `celdas`: cuántas celdas de la malla caen en la zona; 0 = la zona es más chica que una
-- celda y se usó la más cercana. Es reanálisis, no medición.
CREATE TABLE IF NOT EXISTS fuente_era5_mensual (
    nivel       TEXT NOT NULL,       -- estado | municipio
    clave       TEXT NOT NULL,       -- cve_ent o cvegeo del municipio
    variable    TEXT NOT NULL,       -- temperatura (°C), precipitacion (mm del mes), viento_u, viento_v (m/s)
    anio        INTEGER NOT NULL,
    mes         INTEGER NOT NULL,
    valor       DOUBLE PRECISION,    -- NULL si todas las celdas son mar
    celdas      INTEGER NOT NULL,
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (nivel, clave, variable, anio, mes)
);

-- Climas 1902-2011 de INEGI (rásters a 250 m) resumidos por estado y municipio
-- (docs/fuentes/inegi-climas.md). Continuas: valor (promedio), mínimo y máximo de los
-- pixeles de la zona. Categóricas: clases, la parte de la zona en cada una (%).
CREATE TABLE IF NOT EXISTS fuente_inegi_climas (
    nivel       TEXT NOT NULL,
    clave       TEXT NOT NULL,
    variable    TEXT NOT NULL,
    valor       DOUBLE PRECISION,
    minimo      DOUBLE PRECISION,
    maximo      DOUBLE PRECISION,
    clases      JSONB,
    celdas      INTEGER NOT NULL,           -- pixeles con centro dentro; 0 si se tomó el más cercano
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (nivel, clave, variable)
);

-- Índices de extremos climáticos de INEGI por estación (ETCCDI), un renglón por estación e
-- índice, con su promedio anual y su tendencia en el periodo de registro.
CREATE TABLE IF NOT EXISTS fuente_inegi_extremos (
    estacion        TEXT NOT NULL,
    nombre          TEXT,
    inicio          INTEGER,
    fin             INTEGER,
    anios           INTEGER,                -- años con dato del índice
    indice          TEXT NOT NULL,          -- su25, tr20, wsdi, fdo, cdd, r20mm, prcptot
    promedio        DOUBLE PRECISION,
    tendencia_anual DOUBLE PRECISION,       -- cambio por año
    cambio_periodo  DOUBLE PRECISION,       -- cambio en todo el registro
    significativa   BOOLEAN,                -- prueba t de INEGI al 95 %
    geom            geometry(Point, 4326) NOT NULL,
    actualizado     TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (estacion, indice)
);
CREATE INDEX IF NOT EXISTS idx_inegi_extremos_geom ON fuente_inegi_extremos USING gist (geom);

CREATE TABLE IF NOT EXISTS fuente_era5_hora (
    nivel       TEXT NOT NULL,
    clave       TEXT NOT NULL,
    variable    TEXT NOT NULL,       -- temperatura (°C), viento_u, viento_v, rafaga (m/s)
    mes         INTEGER NOT NULL,
    hora_utc    INTEGER NOT NULL,    -- 0 a 23, en UTC (la mayor parte del país es UTC-6)
    valor       DOUBLE PRECISION NOT NULL,  -- promedio de los años con dato
    anios       INTEGER NOT NULL,
    celdas      INTEGER NOT NULL,
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (nivel, clave, variable, mes, hora_utc)
);

-- Sesión 32: ciclones tropicales de HURDAT2 (NOAA), Atlántico y Pacífico nororiental
-- (docs/fuentes/ciclones.md). Un punto cada 6 horas por ciclón.
CREATE TABLE IF NOT EXISTS fuente_ciclones_puntos (
    ciclon      TEXT NOT NULL,           -- clave de NOAA: cuenca, número y año (EP011949)
    nombre      TEXT NOT NULL,           -- "Unnamed" antes de que se les pusiera nombre
    cuenca      TEXT NOT NULL,           -- atlantico | pacifico
    fecha_hora  TIMESTAMPTZ NOT NULL,    -- UTC
    registro    TEXT,                    -- L = toque en tierra; otros: picos, cambios de estado
    estado      TEXT NOT NULL,           -- TD, TS, HU, EX, SD, SS, LO, WV, DB
    viento_kt   INTEGER,                 -- viento máximo sostenido, nudos
    presion_mb  INTEGER,                 -- presión central mínima; NULL si no se midió
    categoria   INTEGER,                 -- Saffir-Simpson 1 a 5, solo si estado = HU
    geom        geometry(Point, 4326) NOT NULL,
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_ciclones_geom ON fuente_ciclones_puntos USING gist (geom);
CREATE INDEX IF NOT EXISTS idx_ciclones_ciclon ON fuente_ciclones_puntos (ciclon);

-- Sesión 32: enfermedades de origen hídrico por estado, del Anuario de Morbilidad de la
-- DGE (docs/fuentes/morbilidad.md). Tasas por 100 mil de casos probables notificados.
CREATE TABLE IF NOT EXISTS fuente_morbilidad_estatal (
    anio        INTEGER NOT NULL,
    clave       TEXT NOT NULL,           -- clave del anuario (008 infecciones intestinales...)
    enfermedad  TEXT NOT NULL,           -- como la nombra el anuario ese año, con su CIE-10
    cve_ent     TEXT NOT NULL,           -- 00 = total nacional
    grupo_edad  TEXT NOT NULL,           -- <1, 1-4, ..., 65+, total
    incidencia  DOUBLE PRECISION,        -- NULL con nota si no hubo notificación
    nota        TEXT,                    -- ausencia de notificación | sin notificación | no aplica
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (anio, clave, cve_ent, grupo_edad)
);

-- Sesión 32: declaratorias de emergencia y de desastre de Protección Civil
-- (docs/fuentes/declaratorias.md), con los municipios que cubre cada una.
CREATE TABLE IF NOT EXISTS fuente_declaratorias (
    id                    TEXT PRIMARY KEY,     -- emergencia-12, desastre-7 (el número del CSV)
    tipo                  TEXT NOT NULL,        -- emergencia | desastre
    cve_ent               TEXT NOT NULL,
    anio                  INTEGER NOT NULL,
    fenomeno              TEXT,                 -- hidrometeorológico, geológico, ...
    evento                TEXT,
    municipios_texto      TEXT,                 -- la celda tal cual
    municipios_declarados DOUBLE PRECISION,     -- el número que da el CSV
    fecha_dof             DATE,
    dof                   TEXT,                 -- liga a la publicación
    poblacion_afectada    DOUBLE PRECISION,     -- solo emergencias
    costo_total           DOUBLE PRECISION,     -- solo emergencias, pesos
    actualizado           TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS fuente_declaratorias_municipios (
    id          TEXT NOT NULL,
    cve_ent     TEXT NOT NULL,
    cve_mun     TEXT,                           -- NULL si el nombre no empató con el catálogo
    nombre      TEXT NOT NULL,
    empate      TEXT,                           -- exacto | parcial | aproximado | NULL (sin empatar)
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_declaratorias_mun ON fuente_declaratorias_municipios (cve_ent, cve_mun);

-- Sesión 32: fenómenos geológicos registrados por INEGI (docs/fuentes/riesgo-geologico.md):
-- movimientos en masa, sismos, volcanes, inundaciones, subsidencia y erosión de playas.
-- Lo observado, no la susceptibilidad.
CREATE TABLE IF NOT EXISTS fuente_fenomenos_geologicos (
    capa        TEXT NOT NULL,            -- movimiento_masa | sismo | volcan | inundacion | subsidencia_linea | subsidencia_punto | erosion_playa
    tipo        TEXT,                     -- deslizamiento, flujo, caído; tipo de volcán; causa de la subsidencia...
    clase       TEXT,                     -- subtipo, condición o intensidad, según la capa
    magnitud    DOUBLE PRECISION,         -- magnitud del sismo; tasa de erosión de la playa
    anio        INTEGER,
    atributos   JSONB NOT NULL,           -- todos los campos originales con dato
    geom        geometry(Geometry, 4326) NOT NULL,
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_fenomenos_geom ON fuente_fenomenos_geologicos USING gist (geom);
CREATE INDEX IF NOT EXISTS idx_fenomenos_capa ON fuente_fenomenos_geologicos (capa);

-- Sesión 32: capas temáticas 1:1 000 000 de INEGI, climas y fisiografía
-- (docs/fuentes/inegi-tematico.md). Polígonos (clase) e isolíneas (valor).
CREATE TABLE IF NOT EXISTS fuente_inegi_tematico (
    capa        TEXT NOT NULL,            -- clima | humedad_suelo | canicula | isoterma | isoyeta | evapotranspiracion | provincia_fisiografica | subprovincia_fisiografica | topoforma
    clave       TEXT,                     -- clave del clima (Köppen modificado por García), de la provincia...
    nombre      TEXT,
    valor       DOUBLE PRECISION,         -- grados de la isoterma, mm de evapotranspiración
    atributos   JSONB NOT NULL,
    geom        geometry(Geometry, 4326) NOT NULL,
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_inegi_tematico_geom ON fuente_inegi_tematico USING gist (geom);
CREATE INDEX IF NOT EXISTS idx_inegi_tematico_capa ON fuente_inegi_tematico (capa);

-- Sesión 32: tablas del SINA de Conagua (docs/fuentes/sina.md), en formato largo.
CREATE TABLE IF NOT EXISTS fuente_sina (
    tema        TEXT NOT NULL,     -- agua_renovable | grado_presion | unidades_riego | temporal_tecnificado | disponibilidad_cuenca | precipitacion | precipitacion_normal | cloracion | emergencia_hidroecologica
    nivel       TEXT NOT NULL,     -- nacional | estado | rha | cuenca | distrito | municipio
    clave       TEXT,              -- cve_ent, clave de cuenca, cvegeo del municipio (NULL si no empató)...
    nombre      TEXT,
    anio        INTEGER,
    variable    TEXT NOT NULL,     -- encabezado del SINA en minúsculas y sin acentos; "evento" en emergencias
    valor       DOUBLE PRECISION,
    atributos   JSONB NOT NULL,
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_sina ON fuente_sina (tema, nivel, clave);

-- Sesión 32: RENAMECA, todos los monitoreos 2012-2025 (docs/fuentes/renameca.md).
CREATE TABLE IF NOT EXISTS fuente_renameca_historico_sitios (
    clave          TEXT PRIMARY KEY,
    nombre         TEXT,
    cuenca         TEXT,
    clave_acuifero TEXT,
    acuifero       TEXT,
    estado         TEXT,
    municipio      TEXT,
    cuerpo_agua    TEXT,
    tipo           TEXT,                 -- lótico, léntico, subterráneo, costero...
    subtipo        TEXT,
    geom           geometry(Point, 4326),
    actualizado    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_renameca_hist_geom ON fuente_renameca_historico_sitios USING gist (geom);
CREATE TABLE IF NOT EXISTS fuente_renameca_parametros (
    clave       TEXT PRIMARY KEY,        -- COLI_FEC, DBO_TOT, N_NO3...
    nombre      TEXT,
    unidad      TEXT,
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS fuente_renameca_resultados (
    clave_sitio     TEXT NOT NULL,
    clave_monitoreo TEXT NOT NULL,
    fecha           DATE,
    anio            INTEGER,
    parametro       TEXT NOT NULL,
    valor           DOUBLE PRECISION,    -- la medición, o el límite si hay censura
    censura         TEXT,                -- '<' bajo el límite de detección, '>' sobre el máximo del método
    texto           TEXT,                -- resultados que no son número (AUSENTE, color)
    actualizado     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_renameca_resultados ON fuente_renameca_resultados (clave_sitio, parametro, anio);
