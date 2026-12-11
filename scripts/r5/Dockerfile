# r5 (Conveyal, MIT) por r5py (MIT o GPL-3.0, se usa como MIT) para la accesibilidad en
# transporte público (docs/producto/accesibilidad.md). Va aparte de mapo_core: lleva Java.
# r5py baja el jar de R5 la primera vez a /root/.cache/r5py (montarlo para no rebajarlo).
FROM python:3.12-slim-trixie
RUN apt-get update && apt-get install -y --no-install-recommends openjdk-21-jre-headless libexpat1 \
    && rm -rf /var/lib/apt/lists/*
RUN pip install --no-cache-dir r5py==1.1.7
COPY calcular.py /app/calcular.py
WORKDIR /app
