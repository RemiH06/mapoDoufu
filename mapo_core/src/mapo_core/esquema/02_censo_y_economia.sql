CREATE TABLE IF NOT EXISTS fuente_censo_poblacion (
    cvegeo       TEXT PRIMARY KEY,
    nivel        TEXT NOT NULL,
    cve_ent      TEXT NOT NULL,
    cve_mun      TEXT,
    cve_loc      TEXT,
    cve_ageb     TEXT,
    nombre       TEXT,
    pobtot INTEGER, pobfem INTEGER, pobmas INTEGER,
    p_0a2 INTEGER, p_3a5 INTEGER, p_6a11 INTEGER, p_12a14 INTEGER,
    p_15a17 INTEGER, p_18a24 INTEGER, p_60ymas INTEGER,
    graproes REAL,
    pea INTEGER, pea_f INTEGER, pea_m INTEGER, pe_inac INTEGER,
    pocupada INTEGER, pdesocup INTEGER,
    pder_ss INTEGER,
    tothog INTEGER, vivtot INTEGER, tvivhab INTEGER, prom_ocup REAL,
    vph_inter INTEGER, vph_pc INTEGER, vph_autom INTEGER, vph_cel INTEGER, vph_snbien INTEGER,
    datos_json   JSONB NOT NULL,
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_censo_nivel   ON fuente_censo_poblacion (nivel);
CREATE INDEX IF NOT EXISTS idx_censo_cve_ent ON fuente_censo_poblacion (cve_ent);
CREATE INDEX IF NOT EXISTS idx_censo_cve_mun ON fuente_censo_poblacion (cve_ent, cve_mun);

CREATE TABLE IF NOT EXISTS fuente_denue_negocios (
    id              TEXT PRIMARY KEY,
    nombre          TEXT,
    razon_social    TEXT,
    clase_actividad TEXT,
    estrato         TEXT,
    calle           TEXT,
    colonia         TEXT,
    codigo_postal   TEXT,
    ubicacion       TEXT,
    telefono        TEXT,
    correo          TEXT,
    sitio_web       TEXT,
    tipo            TEXT,
    lat             REAL,
    lon             REAL,
    cve_ent         TEXT,
    cve_mun         TEXT,
    cve_ageb        TEXT,
    actualizado     TIMESTAMPTZ NOT NULL DEFAULT now()
);
-- (cve_ent, actualizado): sirve a todo lo que filtra por estado, al borrado de lo
-- viejo al recargar y a la versión de DENUE del buscador (consultas.version_denue).
DROP INDEX IF EXISTS idx_denue_cve_ent;
CREATE INDEX IF NOT EXISTS idx_denue_ent_actualizado ON fuente_denue_negocios (cve_ent, actualizado);
CREATE INDEX IF NOT EXISTS idx_denue_cve_mun ON fuente_denue_negocios (cve_ent, cve_mun);
CREATE INDEX IF NOT EXISTS idx_denue_clase   ON fuente_denue_negocios (clase_actividad);
-- Sesión 18: CLEE y la plaza o mercado donde está el local (la API los llama
-- tipo_corredor_industrial, nom_corredor_industrial y numero_local).
ALTER TABLE fuente_denue_negocios ADD COLUMN IF NOT EXISTS clee         TEXT;
ALTER TABLE fuente_denue_negocios ADD COLUMN IF NOT EXISTS tipo_plaza   TEXT;
ALTER TABLE fuente_denue_negocios ADD COLUMN IF NOT EXISTS plaza        TEXT;
ALTER TABLE fuente_denue_negocios ADD COLUMN IF NOT EXISTS numero_local TEXT;

CREATE TABLE IF NOT EXISTS fuente_enigh_concentradohogar (
    folioviv     TEXT NOT NULL,
    foliohog     TEXT NOT NULL,
    ubica_geo    TEXT,
    cve_ent      TEXT,
    cve_mun      TEXT,
    factor       REAL,
    ing_cor      REAL,
    ingtrab      REAL,
    gasto_mon    REAL,
    alimentos    REAL,
    vivienda     REAL,
    transporte   REAL,
    educa_espa   REAL,
    salud        REAL,
    vesti_calz   REAL,
    transf_gas   REAL,
    percep_tot   REAL,
    erogac_tot   REAL,
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (folioviv, foliohog)
);
CREATE INDEX IF NOT EXISTS idx_enigh_cve_mun ON fuente_enigh_concentradohogar (cve_ent, cve_mun);

CREATE TABLE IF NOT EXISTS fuente_sesnsp_delitos_municipal (
    id             BIGSERIAL PRIMARY KEY,
    anio           INTEGER NOT NULL,
    mes            INTEGER NOT NULL,
    cve_ent        TEXT NOT NULL,
    entidad        TEXT,
    cve_mun        TEXT NOT NULL,
    municipio      TEXT,
    bien_juridico  TEXT,
    tipo_delito    TEXT,
    subtipo_delito TEXT,
    modalidad      TEXT,
    cantidad       INTEGER NOT NULL,
    actualizado    TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (anio, mes, cve_ent, cve_mun, bien_juridico, tipo_delito, subtipo_delito, modalidad)
);
CREATE INDEX IF NOT EXISTS idx_sesnsp_mun_anio ON fuente_sesnsp_delitos_municipal (cve_ent, cve_mun, anio);
CREATE INDEX IF NOT EXISTS idx_sesnsp_tipo     ON fuente_sesnsp_delitos_municipal (tipo_delito);

CREATE TABLE IF NOT EXISTS fuente_enoe_tasa_desocupacion (
    cve_ent              TEXT NOT NULL,
    anio                 INTEGER NOT NULL,
    trimestre            TEXT NOT NULL,
    pea_ponderada        REAL NOT NULL,
    ocupada_ponderada    REAL NOT NULL,
    desocupada_ponderada REAL NOT NULL,
    tasa_desocupacion    REAL NOT NULL,
    actualizado          TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (cve_ent, anio, trimestre)
);
