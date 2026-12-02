# Fuentes automáticas, GTFS y respaldos (2026-12-01, sesión 31)

Decisión de Remi del 2026-12-01: las fuentes que se pueden bajar sin persona se
revisan solas cada mañana y entran a producción si pasan sus chequeos; si algo se
recarga o falla, llega un correo. Cómo funciona: `../producto/actualizacion.md`.

## Qué se hizo

- **`mapo_core.actualizacion`**: catálogo de fuentes (combustible, SHF y SNIIV
  diario; los 17 GTFS diario, uno por feed; DENUE los lunes, uno por estado
  cargado), huella por fuente, chequeo de 80 % de filas antes de reemplazar y tabla
  `fuentes_revisiones`. Corre como `python -m mapo_core.actualizacion <clave>`.
- **Rutas internas** (`rutas/interno.py`): `GET /interno/fuentes` y
  `POST /interno/fuentes/{clave}`, que lanza la revisión como proceso aparte, una a
  la vez, con tope de 3 horas. El servidor fija ahora solo el tope suave de memoria
  para que ese proceso pueda subirlo. Tras una recarga vacía la memoria de zonas y
  patrones del buscador (antes había que reiniciar `mapo_core`).
- **`Mapo.Fuentes.Diario`** (Elixir): a las 11:00 UTC pide la lista y revisa lo que
  toca; si Mapo arranca pasadas las 5:00 sin revisión de hoy, revisa a los 30
  minutos. `Mapo.Fuentes.Correo` manda el resumen a `MAPO_AVISOS_CORREO` (o a
  `MAPO_CONTACTO`) solo si hubo recarga, fallo o aviso.
- **SHF y SNIIV** separan `bajar()` de `guardar()` para comparar antes de tocar la
  base; `cargar_feed` de GTFS acepta `rutas_minimas`.
- **DENUE 11_2026:** INEGI publicó el 2026-11-25 la edición nueva con encabezados en
  mayúsculas y 45 nombres de clase del SCIAN 2023. El lector ya no depende de las
  mayúsculas, y las 45 clases están en `clases.csv` con el rubro de su clase anterior.
  Sin eso, la recarga habría dejado fuera del buscador a gasolineras, preescolares,
  tiendas de mascotas, cajas de ahorro y otras.
- **Respaldos:** `respaldo.sh --si-falta` y una línea `@reboot` en el cron (no
  pierde el día si Pixilate estaba apagada: faltaba el del 2026-11-27 en la Pi), y
  `ssh -T` hacia la Pi. La rotación de 7 en la Pi funciona; su tope es de 2 GiB por
  respaldo y ya van en 1.4 GB.

## Validación

- `pytest` (2,413 más las nuevas) y `mix precommit` verdes en Pixilate.
- En pruebas, con datos reales: las 20 fuentes diarias en ~6 minutos; la segunda
  vuelta, todas `igual`. DENUE de Jalisco: el primer intento se detuvo por el
  formato nuevo sin tocar la base; con el lector corregido, 403,409 negocios en 52 s.
- Por HTTP, el endpoint lanza el proceso y regresa su resultado; desde Elixir,
  `Diario.correr/0` arma el correo con recargas y avisos de vigencia.
- Una huella por bytes del zip habría recargado cada día los feeds que el servidor
  vuelve a empaquetar: se cambió a la de su contenido antes de desplegar.

## En producción

- Desplegado el 2026-12-01 (`5d29948` y `e8249a4`); revertir con `deploy-20261201e`.
  El servidor no crea tablas: `/interno/fuentes` respondía 500 hasta que existiera
  `fuentes_revisiones`. Ahora responde vacío sin ella, y se creó con
  `inicializar_esquema`.
- `gtfs:jal-setran` recargado por la ruta interna (403 rutas, 14,508 paradas), con las
  paradas de Jalisco recalculadas en `/accesibilidad` (4,161 lugares; 14,003 paradas y
  11,781 frecuentes) y la auditoría de la ZMG repetida: sin cambios.
- Cron de Pixilate con la línea `@reboot` (la anterior quedó en
  `~/srv/mapo-respaldos/crontab-antes-sesion31.txt`); `--si-falta` probado con un
  respaldo del día: sale sin hacer nada.
- La primera vuelta completa es el 2026-12-02 a las 5:00.
