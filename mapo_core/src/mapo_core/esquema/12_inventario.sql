-- Sesión 39: qué datos hay en cada estado y municipio (inventario.py, docs/producto/datos.md).
-- Una fila por fuente del catálogo y lugar: cve_mun '' es el estado entero y cve_ent '' el
-- país. con_dato cuenta unidades con dato (municipios, AGEB, manzanas o registros) y total,
-- las que hay en el marco; NULL cuando no aplica (registros sueltos, fuentes nacionales).
-- Se recalcula por SQL al terminar cada carga del CLI y cada recarga de la revisión diaria.
CREATE TABLE IF NOT EXISTS datos_cobertura (
    fuente       TEXT NOT NULL,
    cve_ent      TEXT NOT NULL,
    cve_mun      TEXT NOT NULL,
    con_dato     INTEGER NOT NULL,
    total        INTEGER,
    cargada      DATE,
    calculado_en TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (fuente, cve_ent, cve_mun)
);
CREATE INDEX IF NOT EXISTS idx_datos_cobertura_lugar ON datos_cobertura (cve_ent, cve_mun);
