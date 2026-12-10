# /// script
# dependencies = ["cdsapi>=0.7.7"]
# ///
"""Clima de ERA5 (Copernicus) recortado a México, a una carpeta de crudos.

    uv run scripts/era5/bajar.py ~/srv/mapo-crudos/ambiental/clima/era5

Pide la llave en ~/.cdsapirc y que la cuenta haya aceptado la licencia de cada
dataset en su página. Dos productos mensuales, no horarios (el horario de todo el país
serían decenas de GB):

- `era5-land/<variable>_<año>.nc`: ERA5-Land, promedio mensual, 0.1° (~11 km),
  1995 a 2024. Temperatura a 2 m, precipitación y viento a 10 m (u, v). La precipitación
  sale del promedio por hora del día a las 00 UTC, no del promedio mensual: el mensual
  trae mal las variables acumuladas de septiembre de 2022 a febrero de 2024 (problema
  conocido de ECMWF, que no se corrigió en el archivo; 2023 salía con un tercio de la
  lluvia). Fuera de esos meses los dos dan lo mismo, valor por valor.
- `era5-hora/<variable>_<año>.nc`: ERA5, promedio mensual de cada hora del día, 0.25°
  (~28 km), 2015 a 2024. Viento a 10 m (u, v), ráfaga, temperatura a 2 m y nubosidad
  total: el régimen de viento por mes y hora que antes solo había para la ZMG, y cuánto
  cielo tapan las nubes a esa hora. Nubosidad y no radiación: es instantánea, y las
  acumuladas son las que ECMWF trae mal en los promedios mensuales.

Un archivo por variable y año, para que cada pedido quepa en el límite de Copernicus y
para poder cortar y volver a correr: lo que ya está no se pide otra vez.
"""

import sys
from pathlib import Path

import cdsapi

MEXICO = [33, -118.5, 14.5, -86.5]  # norte, oeste, sur, este
MESES = [f"{m:02d}" for m in range(1, 13)]
PEDIDOS = [
    ("era5-land", "reanalysis-era5-land-monthly-means", "monthly_averaged_reanalysis", ["00:00"],
     ["2m_temperature", "10m_u_component_of_wind", "10m_v_component_of_wind"],
     range(1995, 2025)),
    ("era5-land", "reanalysis-era5-land-monthly-means", "monthly_averaged_reanalysis_by_hour_of_day", ["00:00"],
     ["total_precipitation"], range(1995, 2025)),
    ("era5-hora", "reanalysis-era5-single-levels-monthly-means", "monthly_averaged_reanalysis_by_hour_of_day",
     [f"{h:02d}:00" for h in range(24)],
     ["10m_u_component_of_wind", "10m_v_component_of_wind", "instantaneous_10m_wind_gust", "2m_temperature",
      "total_cloud_cover"],
     range(2015, 2025)),
]


def main() -> None:
    carpeta = Path(sys.argv[1])
    cliente = cdsapi.Client()
    for subcarpeta, dataset, producto, horas, variables, anios in PEDIDOS:
        (carpeta / subcarpeta).mkdir(parents=True, exist_ok=True)
        for variable in variables:
            for anio in anios:
                destino = carpeta / subcarpeta / f"{variable}_{anio}.nc"
                if destino.exists():
                    continue
                temporal = destino.with_suffix(".nc.tmp")
                cliente.retrieve(dataset, {
                    "product_type": [producto], "variable": [variable], "year": [str(anio)], "month": MESES,
                    "time": horas, "area": MEXICO, "data_format": "netcdf", "download_format": "unarchived",
                }, str(temporal))
                temporal.replace(destino)
                print(f"{subcarpeta} {variable} {anio}: {destino.stat().st_size / 1e6:.1f} MB", flush=True)


if __name__ == "__main__":
    main()
