# Modularidad (diciembre 2026, sesión 30a)

Desplegada el 2026-12-01 (`44e8c4e`). Revertir: `deploy-20261201` (sin migración).

Partir los archivos que habían crecido con cada sesión, sin cambiar comportamiento, y
poner avisos automáticos para que no vuelva a pasar sin que nadie lo note. Criterio:
se parte por responsabilidad, no por número de líneas; el tamaño solo obliga a mirar.

## Medir antes de cortar

La auditoría (2026-11-30) no encontró bugs causados por el tamaño ni consultas por
elemento en lo que pide el usuario (los loops con consultas eran `COPY` en lote del CLI).
Lo que sí encontró: archivos que mezclaban trabajos. Remi eligió los diez cortes
propuestos y tres de los opcionales (perfil por papel, `pesos/1` a `Cifras` y el DDL de
`db.py`). Se dejó fuera `cli.py` (cada comando ya es un envoltorio corto) y la procedencia
repetida de `scripts/ambiental/` (es la entrega del ITESO, cerrada; si nace un script de
paquete nuevo, antes un `procedencia.py` común).

## Avisos automáticos

Ver `docs/desarrollo.md`, "Avisos de tamaño y complejidad".

- **Tamaño:** una prueba de cada lado (`mapo/test/tamano_test.exs`,
  `mapo_core/tests/test_tamano.py`) con 500 líneas por archivo y 150 por plantilla `~H`.
  Lo que ya pasaba quedó en `tamano_excepciones.txt` con su tamaño de ese día: no puede
  crecer y la lista solo se achica. Durante los cortes la prueba pidió dos veces sacar un
  archivo que ya había bajado del umbral, y marcó dos plantillas que se mudaron tal cual a
  un módulo nuevo (quedaron anotadas como movidas, con su mismo tamaño).
- **Credo** en `mix precommit`, en modo aviso (`--mute-exit-status`): complejidad 12,
  anidamiento 3, aridad 6, `quote` de 150. Salen 10 avisos.
- **ruff** con `C901`, `PLR0912` y `PLR0915` (12, 12, 50): 23 avisos en 10 archivos. El
  más grande, `transporte.leer` (complejidad 46). De paso marcó una f-string que solo es
  válida en Python 3.12 (`cruce.py`); `requires-python` subió a `>=3.12`, que es lo que
  ya trae la imagen.

Credo y ruff se quedan como aviso: no detienen nada. Remi decidió que lo que sigue grande ya no necesita más partición.

## Cortes

Uno por commit, primero mover y después mejorar. Las pruebas se fueron con su código.

| Archivo | Antes | Después | A dónde fue |
|---|---|---|---|
| `mapa_live/index.ex` | 3,949 | 772 | un módulo por acetato, más `mesa.ex`, `url.ex`, `escalas.ex`, `citas.ex`, `charola.ex` y `cinta_marcas.ex` |
| `mapa_live/index_test.exs` | 2,016 | 236 | un test por acetato y `enlace_test.exs`; lo común en `test/support/mapa_helpers.ex` |
| `mapa.css` | 1,178 | 998 | `vivienda.css` y `metas.css` |
| `server.py` | 1,115 | 53 | `rutas/`, un `APIRouter` por dominio; `rutas/comun.py` con el cliente de OSRM y la zona |
| `buscador_live/index.ex` | 1,725 | 1,024 | `pregunta.ex`, `respuesta.ex`, `zonas.ex` |
| `logistica_live/index.ex` | 1,560 | 693 | `zona.ex` (zona de reparto), `hoja.ex`, `paradas.ex`, `flota.ex`, `formato.ex` |
| `config_live/index.ex` | 952 | 760 | `segundo_factor.ex` y `sudo.ex` |
| `riesgos_live/index.ex` | 1,051 | 708 | `resultado.ex` (lista, matriz y mapas) |
| `lamina.js` | 1,335 | 347 | `lamina/` (componer, texto, leyenda, foto, salida, datos) |
| `perfil_documentos.ex` | 1,194 | 273 | `perfil_documentos/`, un módulo por papel |
| `db.py` | 801 | 79 | `esquema/*.sql`, concatenados en orden de nombre; el DDL es idéntico |

### Por qué módulos y no LiveComponents en /mapa

Ningún acetato tiene estado de verdad propio: el enlace permanente, la cita, la lámina
y la pila leen los assigns de todos. Con LiveComponents habría que mandar mensajes al
padre para escribir la URL, y eso ya cambia el comportamiento. Cada acetato es un módulo
con su cinta (function component), su `evento/3`, su `poner_*` y su `*_de_url`; el
LiveView despacha por nombre (`@eventos_vivienda` y así). Las dependencias van en una
sola dirección: acetato → mesa, URL y escalas; metas → los acetatos que la explican;
citas → todos. Ninguno llama a metas ni a citas.

Lo que sigue en `index.ex` es lo que de verdad es de la mesa: montar, el ciclo de cintas
del render, el rótulo, `reconstruir` desde la URL y la sesión del equipo.

### Otros movimientos chicos

- `dos_tasas?` pasó a `MapoWeb.LecturaCenso` (es lógica pura de la lectura del censo), y
  con eso la URL no depende de ningún acetato.
- `vacio_para_nil` quedó en `MapaLive.Url` y `error_de_zona` en `MapaLive.Mesa`: los
  usan cuatro acetatos.
- La charola recibe la lista de acetatos puestos en vez de todos los assigns
  (`id in @activas` en lugar de `activa?(assigns, id)`).
- `pesos/1` en `MapoWeb.Cifras`, con doctest; estaba idéntica en el mapa y en logística.

## Bugs que salieron al mover

- **Un alias que el compilador no ve:** la plantilla de la zona de reparto usa
  `module={ZonaSelector}`, que es solo un átomo; en el módulo nuevo faltaba el `alias` y
  tronaba al pintar. Lo atraparon las pruebas de logística. Se revisaron todos los
  módulos nuevos buscando el mismo patrón.
- **Un nombre sin importar en JS:** al partir `lamina.js`, `salida.js` usaba `esc` sin
  importarlo y la descarga en PNG, PDF y SVG fallaba con `esc is not defined`. esbuild no
  lo marca (para él es una global). Salió en las capturas de `lamina29l.js`. La causa:
  el script que calculaba los imports quitaba comentarios con `//` y también cortaba las
  líneas con `http://www.w3.org/...`. Se rehízo la revisión sin ese error y se comprobó
  que cada nombre importado esté exportado en su módulo.
- **Renombrar choca con variables locales:** `_resuelta` iba a ser `resuelta` en
  `rutas/comun.py`, pero en logística ya había una variable con ese nombre (ruff `F823`).
  Quedó `zona_resuelta`.
- **Pixilate se reinició a media sesión** (lo necesitaba otro proyecto) y dejó un `.beam` truncado en `_build` de test
  (`MapaHelpers` "no se pudo cargar"); `MIX_ENV=test mix clean` lo arregló. El contenedor
  `mapo` de pruebas no vuelve solo tras reiniciar: `dc.sh up -d`.

## Validación

- `mix precommit`: 15 doctests y 592 pruebas en verde después de cada corte (la de
  `user_session_controller_test.exs:107` falló una vez y pasó al repetir: es la
  intermitente que ya estaba anotada para la 30b).
- `pytest`: 616 en verde (las 615 de antes y el aviso de tamaño), con los mismos 9 avisos.
- `ruff check --select F,E9,I` limpio en `rutas/` y `server.py`.
- esbuild arma `app.js`; capturas en Pixilate de la lámina (`lamina29l.js`) y de todas
  las pantallas (`diseno29.js`) en los tres tamaños, revisando los errores de cada página.
