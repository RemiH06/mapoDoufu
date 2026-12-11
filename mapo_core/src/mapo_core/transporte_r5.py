"""GTFS de un solo día para r5 (sesión 56): el modo "en transporte público" de la
accesibilidad. Ver docs/producto/accesibilidad.md, "En transporte público".

r5 calcula en una fecha, y los feeds de un mismo estado no comparten ninguna: el de SEMOVI
acaba casi todo en 2025 y el de Metrobús empieza en mayo de 2026. Cada feed se reduce a su
día de referencia (el miércoles con más viajes, `transporte.fecha_referencia`, el mismo de
las frecuencias) y ese día se pone en una fecha común. Además se corrige lo que Mapo tolera
y r5 no: enteros escritos como "0.0", rutas de una agencia que no está en agency.txt y
tablas vacías. Nada más cambia: paradas, viajes y horarios van como vienen.
"""

from __future__ import annotations

import csv
import datetime
import io
import zipfile
from collections import Counter
from pathlib import Path

from mapo_core import transporte

# Campos enteros de GTFS que algunos feeds escriben como "0.0".
ENTEROS = {"direction_id", "exact_times", "location_type", "wheelchair_boarding", "route_type", "pickup_type",
           "drop_off_type", "stop_sequence", "timepoint", "wheelchair_accessible", "bikes_allowed",
           "exception_type", "headway_secs", "continuous_pickup", "continuous_drop_off", "transfer_type",
           "min_transfer_time"}


def entero(valor: str) -> str:
    """'0.0' -> '0'; lo que no es entero queda vacío (r5 lo rechaza y todos son opcionales
    salvo los que GTFS pide, que en los feeds de Mapo siempre vienen)."""
    v = (valor or "").strip()
    if not v:
        return ""
    try:
        f = float(v)
    except ValueError:
        return ""
    return str(int(f)) if f == int(f) else ""


def _limpia(fila: dict) -> dict:
    return {k: (entero(v) if k in ENTEROS else v) for k, v in fila.items() if k}


class _Escritor:
    """Escribe una tabla al zip renglón por renglón (stop_times de Guadalajara: millones)."""

    def __init__(self, z: zipfile.ZipFile, nombre: str):
        self.z, self.nombre, self.fh, self.w, self.n = z, nombre, None, None, 0

    def fila(self, f: dict) -> None:
        if self.w is None:
            self.fh = io.TextIOWrapper(self.z.open(self.nombre, "w"), encoding="utf-8", newline="")
            self.w = csv.DictWriter(self.fh, list(f), extrasaction="ignore", restval="")
            self.w.writeheader()
        self.w.writerow(f)
        self.n += 1

    def cerrar(self) -> int:
        if self.fh is not None:
            self.fh.close()
        return self.n


def un_dia(origen: Path, destino: Path, dia: datetime.date, excluir_agencias: tuple[str, ...] = (),
           hoy: datetime.date | None = None) -> dict:
    """Escribe en `destino` el GTFS de `origen` reducido a los servicios de su día de
    referencia, puestos en `dia`. Regresa el día de referencia y cuánto quedó; si el feed
    no tiene ningún día con viajes, no escribe nada y `viajes` es 0."""
    hoy = hoy or datetime.date.today()
    with transporte.abrir(origen) as z:
        agencias = [_limpia(a) for a in transporte._filas(z, "agency.txt", True)
                    if a.get("agency_id", "") not in excluir_agencias]
        rutas = [_limpia(r) for r in transporte._filas(z, "routes.txt", True)
                 if r.get("agency_id", "") not in excluir_agencias]
        ids_ruta = {r["route_id"] for r in rutas}
        viajes = [t for t in transporte._filas(z, "trips.txt", True) if t.get("route_id") in ids_ruta]
        calendario = list(transporte._filas(z, "calendar.txt"))
        excepciones = list(transporte._filas(z, "calendar_dates.txt"))
        referencia = transporte.fecha_referencia(calendario, excepciones,
                                                 Counter(t.get("service_id") for t in viajes), hoy)
        activos = transporte.servicios_del_dia(calendario, excepciones, referencia) if referencia else set()
        viajes = [_limpia(t) for t in viajes if t.get("service_id") in activos]
        if not viajes:
            return {"fecha_ref": referencia, "rutas": 0, "viajes": 0, "horarios": 0}
        ids_viaje = {t["trip_id"] for t in viajes}
        usadas = {t["route_id"] for t in viajes}
        rutas = [r for r in rutas if r["route_id"] in usadas]
        # Una ruta de una agencia que agency.txt no trae (SEMOVI): se agrega con los datos de
        # la primera, para que r5 no rechace el feed entero.
        conocidas = {a.get("agency_id", "") for a in agencias}
        faltan = sorted({r.get("agency_id", "") for r in rutas} - conocidas - {""})
        if agencias:
            agencias += [{**agencias[0], "agency_id": a, "agency_name": a} for a in faltan]

        destino.parent.mkdir(parents=True, exist_ok=True)
        tmp = destino.with_suffix(".tmp")
        with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as out:
            for nombre, filas in (("agency.txt", agencias), ("routes.txt", rutas), ("trips.txt", viajes)):
                e = _Escritor(out, nombre)
                for f in filas:
                    e.fila(f)
                e.cerrar()
            e = _Escritor(out, "calendar_dates.txt")
            for s in sorted(activos & {t["service_id"] for t in viajes}):
                e.fila({"service_id": s, "date": dia.strftime("%Y%m%d"), "exception_type": "1"})
            e.cerrar()
            e = _Escritor(out, "stops.txt")
            for p in transporte._filas(z, "stops.txt", True):
                e.fila(_limpia(p))
            e.cerrar()
            e = _Escritor(out, "stop_times.txt")
            for h in transporte._filas(z, "stop_times.txt", True):
                if h.get("trip_id") in ids_viaje:
                    e.fila(_limpia(h))
            horarios = e.cerrar()
            e = _Escritor(out, "frequencies.txt")
            for f in transporte._filas(z, "frequencies.txt"):
                if f.get("trip_id") in ids_viaje:
                    e.fila(_limpia(f))
            e.cerrar()
        tmp.replace(destino)
    return {"fecha_ref": referencia, "rutas": len(rutas), "viajes": len(viajes), "horarios": horarios}
