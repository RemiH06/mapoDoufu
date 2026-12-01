CREATE TABLE IF NOT EXISTS descargas_checkpoint (
    clave         TEXT PRIMARY KEY,
    completado_en TIMESTAMPTZ NOT NULL DEFAULT now()
);
