"""Mide si un modelo chico ayuda al buscador (docs/producto/buscador-modelo.md).

Corre cada pregunta de `preguntas.jsonl` por el analizador de hoy y, cuando el
analizador deja huecos, por un modelo de Wicker con la salida forzada a la
plantilla (JSON con esquema). Califica cada plantilla contra la esperada:

- bien: igual a la esperada.
- incompleta: le faltan huecos, pero nada de lo que llenó está mal.
- mal: llenó algo con un valor equivocado (peor que dejarlo vacío). "mal y
  completa" es lo más grave: Enter la resolvería sola.

Una pregunta con `esperado: null` no cabe en ninguna plantilla: lo correcto es
no llenar la intención.

En el contenedor de pruebas de mapo_core, con la red `wicker` conectada:

    WICKER_URL=http://wicker:8064/v1 WICKER_KEY=... \
        python tests/buscador_modelo/evaluar.py [--modelo principal] [--solo-analizador | --siempre]

`--siempre` pasa todas las preguntas por el modelo, para compararlo solo
contra el analizador.

Nunca imprime la llave. Escribe el detalle en `resultados-<modelo>.jsonl`
junto a este archivo (gitignorado).
"""

from __future__ import annotations

import argparse
import asyncio
import json
import os
import time
import urllib.error
import urllib.request
from pathlib import Path

from mapo_core import buscador, consultas, rubros, zona
from mapo_core.db import cerrar_pool, get_pool

AQUI = Path(__file__).parent
# Los que llena el modelo, y los que desde la sesión 60 solo llena el analizador.
CAMPOS_MODELO = ("intencion", "rubro", "sector", "municipios", "minutos", "edad", "solo_publicos")
CAMPOS = (*CAMPOS_MODELO, "dato", "nivel", "orden", "filtros", "colonia", "meta")
INTENCIONES_MODELO = ("donde_poner", "cuantos", "cuantos_cerca", "donde_contratar", "perfil")
TIEMPO_MAXIMO = 3.0  # segundos: arriba de esto el buscador seguiría sin el modelo


METROS = {"zmg": [c[2:] for m in zona.leer_metropolis() if m["clave"] == "14.1.01" for c in m["cvegeos"]]}


def cargar_preguntas() -> list[dict]:
    return [json.loads(l) for l in (AQUI / "preguntas.jsonl").read_text(encoding="utf-8").splitlines() if l.strip()]


def normal(p: dict | None) -> dict | None:
    """Plantilla reducida a los campos que se califican; municipios como conjunto."""
    if p is None:
        return None
    base = buscador.Plantilla().model_dump()
    base.update({k: v for k, v in p.items() if k in CAMPOS})
    # "zmg": los municipios de la metrópoli. "?": una colonia, la que sea.
    muns = METROS[base["municipios"]] if isinstance(base["municipios"], str) else base["municipios"]
    base["municipios"] = sorted(set(muns))
    base["colonia"] = "?" if base["colonia"] else None
    return {k: base[k] for k in CAMPOS}


def completa(p: dict) -> bool:
    """Sin huecos salvo el punto, que nunca viene en el texto: Enter la resolvería."""
    plantilla = buscador.Plantilla(**{k: v for k, v in p.items() if k != "municipios"}, municipios=p["municipios"])
    return set(buscador.faltantes(plantilla)) <= {"punto"}


def calificar(obtenida: dict, esperada: dict | None) -> str:
    vacia = normal({})
    if esperada is None:
        return "bien" if obtenida["intencion"] is None else "mal"
    for campo in CAMPOS:
        o, e = obtenida[campo], esperada[campo]
        if o != vacia[campo] and o != e:
            # Un municipio de más o uno de menos con los demás bien sigue siendo mal:
            # cambia la cifra.
            return "mal"
    return "bien" if obtenida == esperada else "incompleta"


# --- Modelo --------------------------------------------------------------------


def esquema(nombres_mun: list[str]) -> dict:
    rubros_ = sorted(rubros.rubros())
    sectores = sorted(s for s, f in rubros.sectores().items() if f["buscable"] == "si")

    def nulo(valores):
        return {"anyOf": [{"type": "string", "enum": valores}, {"type": "null"}]}

    return {
        "type": "object",
        "properties": {
            "intencion": nulo(list(INTENCIONES_MODELO)),
            "rubro": nulo(rubros_),
            "sector": nulo(sectores),
            "municipios": {"type": "array", "items": {"type": "string", "enum": nombres_mun}, "maxItems": 6},
            "minutos": {"anyOf": [{"type": "integer", "minimum": 1, "maximum": 180}, {"type": "null"}]},
            "edad": nulo(list(buscador.NOMBRES_EDAD)),
            "solo_publicos": {"type": "boolean"},
        },
        "required": list(CAMPOS_MODELO),
        "additionalProperties": False,
    }


def instrucciones(nombres_mun: list[str]) -> str:
    """Igual para todas las preguntas de un estado: llama.cpp reusa el prefijo."""
    lineas_rubros = []
    for clave, r in sorted(rubros.rubros().items()):
        sin = ", ".join(r.sinonimos[:6])
        lineas_rubros.append(f"- {clave}: {r.nombre}" + (f" ({sin})" if sin else ""))
    lineas_sectores = [f"- {s}: {f['nombre']}" for s, f in rubros.sectores().items() if f["buscable"] == "si"]
    edades = ", ".join(f"{k} ({v})" for k, v in buscador.NOMBRES_EDAD.items())
    return f"""Traduces preguntas sobre negocios y población de México a una plantilla JSON. No respondes la pregunta.

Intenciones:
- donde_poner: dónde poner o abrir un negocio, o dónde falta un servicio. Usa rubro o sector y municipios.
- cuantos: cuántos negocios de un rubro o sector hay en municipios.
- cuantos_cerca: cuántos negocios hay a cierta distancia en minutos de un punto ("cerca de aquí", "a 10 minutos"). Usa rubro o sector y minutos.
- donde_contratar: dónde buscar gente de cierta edad para contratar. Usa edad y municipios, nunca rubro.
- perfil: cómo es un municipio en general. Un solo municipio, nunca rubro.

Reglas:
- Si la pregunta no es ninguna de esas (precios, clima, rutas de camión, cambios en el tiempo, varias condiciones, colonias o lugares que no son municipios de la lista), intencion es null.
- Llena solo lo que la pregunta dice. Lo que no dice queda null o lista vacía. No adivines.
- rubro gana a sector. Si nombra dos rubros distintos, rubro es null.
- edad solo puede ser uno de: {edades}. Si el rango no coincide, edad es null.
- solo_publicos es true solo si pide lo público o del gobierno (o "centro de salud").
- municipios: nombres exactos de la lista; corrige errores de dedo y apodos.

Rubros:
{chr(10).join(lineas_rubros)}

Sectores (solo si no hay rubro):
{chr(10).join(lineas_sectores)}

Municipios del estado:
{", ".join(nombres_mun)}"""


def preguntar_modelo(
    url: str, llave: str, modelo: str, sistema: str, texto: str, esquema_: dict
) -> tuple[dict | None, float, str | None]:
    cuerpo = {
        "model": modelo,
        "messages": [{"role": "system", "content": sistema}, {"role": "user", "content": texto}],
        "temperature": 0,
        "max_tokens": 200,
        "response_format": {"type": "json_schema", "json_schema": {"name": "plantilla", "schema": esquema_}},
        "chat_template_kwargs": {"enable_thinking": False},
    }
    peticion = urllib.request.Request(
        url.rstrip("/") + "/chat/completions",
        data=json.dumps(cuerpo).encode(),
        headers={"Authorization": f"Bearer {llave}", "Content-Type": "application/json"},
    )
    for intento in range(3):
        inicio = time.monotonic()
        try:
            with urllib.request.urlopen(peticion, timeout=240) as r:
                datos = json.load(r)
            break
        except urllib.error.HTTPError as exc:
            # La cuota por minuto no es lo que se mide: se espera lo que pide Wicker.
            espera = int(exc.headers.get("Retry-After") or 0)
            if exc.code == 429 and espera <= 90 and intento < 2:
                time.sleep(espera or 5)
                continue
            return None, time.monotonic() - inicio, f"HTTP {exc.code}"
        except (urllib.error.URLError, TimeoutError) as exc:
            return None, time.monotonic() - inicio, type(exc).__name__
    segundos = time.monotonic() - inicio
    try:
        return json.loads(datos["choices"][0]["message"]["content"]), segundos, None
    except (KeyError, json.JSONDecodeError):
        return None, segundos, "salida no es JSON"


def del_modelo(crudo: dict, cve_por_nombre: dict[str, str]) -> dict:
    """Valida contra el catálogo como lo haría Mapo: lo que no está, se descarta."""
    p = {k: crudo.get(k) for k in CAMPOS_MODELO}
    p["municipios"] = [cve_por_nombre[n] for n in crudo.get("municipios") or [] if n in cve_por_nombre]
    p["solo_publicos"] = bool(p["solo_publicos"])
    if p["rubro"] not in rubros.rubros():
        p["rubro"] = None
    if p["sector"] not in rubros.sectores():
        p["sector"] = None
    if p["intencion"] not in INTENCIONES_MODELO:
        p["intencion"] = None
    if p["edad"] not in buscador.NOMBRES_EDAD:
        p["edad"] = None
    return normal(p)


# --- Corrida -------------------------------------------------------------------


def resumen(nombre: str, calificaciones: list[str], completas_mal: int) -> str:
    n = len(calificaciones)
    cuenta = {c: calificaciones.count(c) for c in ("bien", "incompleta", "mal")}
    return (
        f"{nombre:<22} bien {cuenta['bien']:>3}/{n}  incompleta {cuenta['incompleta']:>3}  "
        f"mal {cuenta['mal']:>3} (completa y mal: {completas_mal})"
    )


async def main() -> None:
    args = argparse.ArgumentParser()
    args.add_argument("--modelo", default="principal")
    args.add_argument("--solo-analizador", action="store_true")
    args.add_argument("--siempre", action="store_true", help="el modelo lee todas, sin pasar por el analizador")
    args.add_argument("--limite", type=int)
    opciones = args.parse_args()

    preguntas = cargar_preguntas()[: opciones.limite]
    pool = await get_pool()
    municipios = {e: await consultas.municipios_de(pool, e) for e in sorted({q["cve_ent"] for q in preguntas})}
    for q in preguntas:
        claves = {c for c, _ in municipios[q["cve_ent"]]}
        if q["esperado"] and not set(normal(q["esperado"])["municipios"]) <= claves:
            raise SystemExit(f"{q['id']}: municipio esperado fuera del estado {q['cve_ent']}.")
    url, llave = os.environ.get("WICKER_URL"), os.environ.get("WICKER_KEY")
    usar_modelo = not opciones.solo_analizador
    if usar_modelo and not (url and llave):
        raise SystemExit("Faltan WICKER_URL o WICKER_KEY.")

    filas = []
    for q in preguntas:
        muns = municipios[q["cve_ent"]]
        esperada = normal(q["esperado"])
        analizador = normal((await buscador.entender(pool, q["texto"], q["cve_ent"]))["plantilla"])
        fila = {
            "id": q["id"],
            "tipo": q["tipo"],
            "texto": q["texto"],
            "esperada": esperada,
            "analizador": analizador,
            "cal_analizador": calificar(analizador, esperada),
            "analizador_completa": completa(analizador),
        }
        # El modelo solo entra si el analizador deja huecos (docs/producto/buscador-modelo.md).
        if usar_modelo and (opciones.siempre or not fila["analizador_completa"]):
            nombres = [n for _, n in muns]
            crudo, segundos, error = preguntar_modelo(
                url, llave, opciones.modelo, instrucciones(nombres), q["texto"], esquema(nombres)
            )
            respaldo = normal({}) if opciones.siempre else analizador
            modelo = del_modelo(crudo, {n: c for c, n in muns}) if crudo else respaldo
            fila |= {"modelo": modelo, "segundos": round(segundos, 2), "error": error, "llamo": True}
        else:
            fila |= {"modelo": analizador, "segundos": 0.0, "error": None, "llamo": False}
        fila["cal_combinado"] = calificar(fila["modelo"], esperada)
        fila["combinado_completa"] = completa(fila["modelo"])
        filas.append(fila)
        print(
            f"{q['id']:<14} analizador {fila['cal_analizador']:<10} combinado {fila['cal_combinado']:<10} {fila['segundos']:>5.2f} s {fila['error'] or ''}",
            flush=True,
        )

    nombre = "analizador" if opciones.solo_analizador else opciones.modelo + ("-siempre" if opciones.siempre else "")
    salida = AQUI / f"resultados-{nombre}.jsonl"
    salida.write_text("".join(json.dumps(f, ensure_ascii=False) + "\n" for f in filas), encoding="utf-8")

    print()
    combinado = "solo el modelo" if opciones.siempre else "analizador + modelo"
    for nombre, cal, comp in (
        ("analizador", "cal_analizador", "analizador_completa"),
        (combinado, "cal_combinado", "combinado_completa"),
    ):
        mal_completas = sum(1 for f in filas if f[cal] == "mal" and f[comp])
        print(resumen(nombre, [f[cal] for f in filas], mal_completas))
    llamadas = [f for f in filas if f["llamo"]]
    if llamadas:
        tiempos = sorted(f["segundos"] for f in llamadas)
        lentas = sum(t > TIEMPO_MAXIMO for t in tiempos)
        errores = sum(1 for f in llamadas if f["error"])
        print(
            f"modelo: {len(llamadas)} llamadas, mediana {tiempos[len(tiempos) // 2]:.2f} s, "
            f"máxima {tiempos[-1]:.2f} s, {lentas} arriba de {TIEMPO_MAXIMO:.0f} s, {errores} con error"
        )
    print("\nPor tipo (bien analizador / bien combinado / mal combinado):")
    for tipo in dict.fromkeys(f["tipo"] for f in filas):
        de = [f for f in filas if f["tipo"] == tipo]
        print(
            f"  {tipo:<12} {sum(f['cal_analizador'] == 'bien' for f in de):>2} / "
            f"{sum(f['cal_combinado'] == 'bien' for f in de):>2} / {sum(f['cal_combinado'] == 'mal' for f in de):>2}  de {len(de)}"
        )
    await cerrar_pool()


if __name__ == "__main__":
    asyncio.run(main())
