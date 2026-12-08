# Revisión diaria de fuentes

Cada mañana, Mapo revisa las fuentes que se pueden bajar sin una persona y recarga
las que cambiaron. Lo que no pasa sus chequeos no se carga: se queda la versión
anterior y llega un correo. Base: `pipeline-datos.md` (dónde se rompe cada fuente).

## Cómo corre

1. **A las 5:00 de Guadalajara** (11:00 UTC; México no cambia de horario desde 2022),
   `Mapo.Fuentes.Diario` (Elixir) pide a `mapo_core` la lista de fuentes
   (`GET /interno/fuentes`), con los días en que toca cada una.
2. Una por una, pide revisarla (`POST /interno/fuentes/{clave}`). `mapo_core` corre
   `python -m mapo_core.actualizacion <clave>` como proceso aparte: sin el tope de
   memoria del servidor (una carga de DENUE pasa de él) y sin detener las consultas.
   Una revisión a la vez; la que pasa de 3 horas se corta.
3. **Revisar** es bajar la fuente, sacar su huella y compararla con la de la última
   recarga:
   - Huella de un zip (GTFS, DENUE): sha256 de lo que trae (nombre, CRC y tamaño de
     cada archivo), no de sus bytes. Un servidor que vuelve a empaquetar el mismo
     feed cada día no cuenta como cambio.
   - Huella de una API (SHF, SNIIV): sha256 de las filas ya leídas.
   - Combustible: sha256 de los dos XML de la CRE; cambian a diario.
4. **Si la huella es la misma**, no se toca nada. Si cambió, se carga con el mismo
   código del CLI, que reemplaza la fuente en una transacción: una consulta que ya
   iba sigue viendo lo anterior hasta que termina, y si la carga falla, lo anterior
   se queda.
5. **Chequeos antes de reemplazar:** una fuente que llega con menos del 80 % de las
   filas que ya hay no se carga (`MINIMO`): lo más probable es una descarga
   incompleta, no que la fuente perdiera la quinta parte. Cada cargador trae además
   los suyos (DENUE: zip que empieza con `PK`, ids sin repetir, estado correcto, no
   borrar si falta más del 10 %; GTFS: rutas con trazo; CRE: más de 5,000
   estaciones).
6. Cada revisión queda en `fuentes_revisiones` (fuente, hora, `igual`, `recargada` o
   `fallo`, huella, detalle y avisos). Un fallo no cuenta como huella: al día
   siguiente se vuelve a intentar.
7. **Correo** a `MAPO_AVISOS_CORREO` (o a `MAPO_CONTACTO`) solo si algo se recargó,
   falló o trae un aviso. Sin correo configurado, el resumen va al log.

## Qué fuentes

| Fuente | Clave | Cuándo | Por qué así |
|---|---|---|---|
| Precios de combustible (CRE) | `combustible` | diario | Cambian a diario |
| Índice SHF de precios de la vivienda | `shf` | diario | Trimestral, sin fecha fija; la consulta es chica |
| Financiamientos del SNIIV | `sniiv` | diario | Mensual, sin fecha fija |
| GTFS, uno por feed | `gtfs:<feed>` | diario | Cada productor publica cuando quiere |
| DENUE, uno por estado cargado | `denue:<cve_ent>` | lunes | Son zips grandes; INEGI publica una o dos veces al año |

DENUE solo revisa los estados que ya están cargados: cargar uno nuevo es una decisión
aparte (sus clases, sus apodos de municipio).

**Fuera a propósito:** IMSS (su portal bloquea a todo programa, `../fuentes/imss.md`),
SEPOMEX (semestral y a mano, `../fuentes/sepomex.md`), SESNSP y CLUES (archivos que
se bajan a mano) y lo que no cambia (Censo 2020, Intercensal 2025, ENVI 2020,
ambientales en crudo).

## Avisos

- **GTFS vencido o por vencer** (30 días o menos), aunque no haya cambiado: el
  productor no ha publicado otro.
- **GTFS recargado:** recalcular las paradas de `/accesibilidad` de sus estados
  (`cli accesibilidad --servicios parada_transporte parada_frecuente`, con el OSRM a
  pie); en el de Jalisco, además, volver a correr `scripts/transporte/auditoria_zmg.py`
  y copiar su `padron_zmg.csv`. No se hace solo: la accesibilidad necesita el OSRM a
  pie, que solo se levanta para calcular.
- **`/datos` sin recalcular:** cada recarga rehace la cobertura de su fuente en
  `datos_cobertura` (`docs/producto/datos.md`); si eso falla, la carga se queda y el
  aviso lo dice.
- **DENUE recargado:** clases nuevas sin rubro (hay que agregarlas a
  `rubros/clases.csv`) y si no se borró a nadie por faltar más del 10 %.

## Orden con el respaldo

El respaldo de la base corre a las 4:00 (`../despliegue.md`, "Respaldos"), una hora
antes: si una recarga sale mal, el respaldo de ese día es de antes. Si Pixilate
estaba apagada, al prender el cron respalda a los 10 minutos (`--si-falta`) y Mapo
revisa a los 30 si ya pasaron las 5:00 sin revisión de hoy.

## A mano

```bash
# Una fuente, desde el contenedor de mapo_core (escribe en fuentes_revisiones)
python -m mapo_core.actualizacion gtfs:jal-setran
# Una vuelta entera desde mapo (con el correo), en un iex del release
Mapo.Fuentes.Diario.correr()
```

En dev y en pruebas no corre sola: solo en producción (`activa: true` en
`runtime.exs`).

## Primera vuelta en pruebas (2026-12-01)

- 20 fuentes revisadas en ~6 minutos. La segunda vuelta salió toda en `igual`.
- El GTFS de Jalisco ya era otro (misma vigencia, hasta el 2026-12-31). Mérida y
  Zamora también cambiaron.
- **DENUE 11_2026** (INEGI, 2026-11-25) cambió el formato: encabezados en mayúsculas
  (`ID`, `TIPOCENCOM`) y columna nueva `FECHA_ALTA`. El chequeo lo detuvo antes de
  tocar la base; con el lector corregido, Jalisco pasó de 401,813 a 403,409 negocios
  (14 borrados) en 52 segundos. Trae 45 nombres de clase nuevos (SCIAN 2023), ya
  agregados a `clases.csv` con el rubro de su clase anterior (`origen = scian2023`).
