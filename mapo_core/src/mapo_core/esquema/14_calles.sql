-- Sesión 43: calle a pie en metros (docs/producto/caminabilidad.md, "Calles en metros").

-- Por manzana, el Entorno Urbano 2020 con la línea de cada frente del Marco Geoestadístico 2020
-- (scripts/caminabilidad/calles.py --paso frentes): metros de frente que son calle y, por
-- elemento, los metros que lo tienen (m_X) entre los que traen sí o no (m_X_dato). El alumbrado
-- de la calle cuenta los dos lados de cada tramo.
CREATE TABLE IF NOT EXISTS fuente_frentes_manzana (
    cvegeo                      TEXT PRIMARY KEY,
    m_calle                     INTEGER NOT NULL,
    m_banqueta                  INTEGER, m_banqueta_dato             INTEGER,
    m_rampa                     INTEGER, m_rampa_dato                INTEGER,
    m_paso_peatonal             INTEGER, m_paso_peatonal_dato        INTEGER,
    m_alumbrado                 INTEGER, m_alumbrado_dato            INTEGER,
    m_arboles                   INTEGER, m_arboles_dato              INTEGER,
    m_restriccion_peatones      INTEGER, m_restriccion_peatones_dato INTEGER,
    m_alumbrado_calle           INTEGER, m_alumbrado_calle_dato      INTEGER,
    actualizado                 TIMESTAMPTZ NOT NULL DEFAULT now()
);

