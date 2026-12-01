FROM python:3.12-slim
WORKDIR /app

# rasterio trae su GDAL, pero enlaza contra libexpat del sistema.
RUN apt-get update && apt-get install -y --no-install-recommends libexpat1 && rm -rf /var/lib/apt/lists/*

# Las versiones exactas de uv.lock, con sus hashes (sesión 30b): antes pip resolvía
# los `>=` de pyproject.toml en cada --build y traía versiones sin revisar. Para
# subir una dependencia: `uv lock --upgrade-package X`, pruebas y pip-audit.
COPY --from=ghcr.io/astral-sh/uv:0.12.5 /uv /bin/uv
COPY pyproject.toml uv.lock ./
RUN uv export --frozen --extra dev --no-emit-project -o /tmp/requisitos.txt \
    && uv pip install --system --no-cache -r /tmp/requisitos.txt
COPY src ./src
COPY tests ./tests
RUN uv pip install --system --no-cache --no-deps -e .

EXPOSE 8010
CMD ["uvicorn", "mapo_core.server:app", "--host", "0.0.0.0", "--port", "8010", "--reload"]