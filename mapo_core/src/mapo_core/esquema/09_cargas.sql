CREATE TABLE IF NOT EXISTS descargas_checkpoint (
    clave         TEXT PRIMARY KEY,
    completado_en TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Revisión diaria de fuentes (sesión 31, actualizacion.py). Una fila por revisión;
-- la huella (sha256 de lo bajado) de la última 'recargada' dice si cambió algo.
CREATE TABLE IF NOT EXISTS fuentes_revisiones (
    id          BIGSERIAL PRIMARY KEY,
    fuente      TEXT NOT NULL,
    revisado_en TIMESTAMPTZ NOT NULL DEFAULT now(),
    resultado   TEXT NOT NULL CHECK (resultado IN ('igual', 'recargada', 'fallo')),
    huella      TEXT,
    detalle     JSONB NOT NULL DEFAULT '{}',
    avisos      JSONB NOT NULL DEFAULT '[]'
);
CREATE INDEX IF NOT EXISTS idx_fuentes_revisiones_fuente ON fuentes_revisiones (fuente, revisado_en DESC);
