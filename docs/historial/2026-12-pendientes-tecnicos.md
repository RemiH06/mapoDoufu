# Sesión 32: pendientes técnicos (diciembre de 2026)

La lista de pendientes técnicos acordada el 2026-12-01, cerrada por partes. Cada parte
dice qué se hizo, por qué así y cómo se validó. Lo que sigue abierto está en `steps.md`.

## Cita en `/perfil` y `/buscador`; la plantilla del buscador en la URL

- **`/perfil`:** "Cómo citar" al pie de cada uno de los ocho documentos, junto a las
  notas del equipo (`MapoWeb.PerfilLive.Pie`). Cita solo lo que el documento muestra para
  esa zona y con el periodo que trae el perfil (`MapoWeb.PerfilLive.Citas`); el enlace va
  al documento (`#doc-demografia`). Ocho fuentes nuevas en el catálogo de `cita.ex`:
  CONEVAL, ENIGH, ENOE, SESNSP, IMSS, EFIPEM, CNGMD y Censos Económicos. Sus ligas se
  comprobaron por el título de cada página; el año de publicación va "s. f." porque no
  se comprobó.
- **`/buscador`:** al resolver, la URL se reescribe con la zona y la plantilla resuelta
  (`que`, `rubro` o `sector`, `minutos`, `edad`, `publicos`, `punto`;
  `MapoWeb.BuscadorLive.Url`). Antes, lo editado a mano en la plantilla se perdía al
  compartir el enlace. Lo del enlace manda sobre lo que entienda el analizador; todo pasa
  por el catálogo o por un rango, y la ruta que escribe la pantalla no se vuelve a
  resolver (se compara sin importar el orden de los parámetros). La respuesta se cita con
  ese enlace.
- **Tamaño:** el aviso de tamaño no dejaba crecer `buscador_live/index.ex`,
  `perfil_live/index.ex` ni sus pruebas. Salieron a módulos propios el pie de los
  documentos del perfil (cita y notas) y la edición de la plantilla del buscador
  (`MapoWeb.BuscadorLive.Plantilla`); `perfil_live/index.ex` bajó del umbral y el tope
  del buscador bajó a 973 líneas. Las pruebas nuevas van en `url_test.exs` y
  `citas_test.exs`.

**Validación:** `mix precommit` con 615 pruebas. En el navegador, con los datos de
pruebas: la cédula de Guadalajara cita el censo y CONEVAL; "¿Cuántas farmacias hay en
Guadalajara?" deja la URL con `zona=mun:14039&que=cuantos&rubro=farmacia` y cita DENUE y
el IMSS (diciembre de 2024).
