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

## Lasso empata, no gana

`../producto/precio-estimado.md` decía que Lasso "sigue primero". Con 20 particiones por
bloques empata con Ridge y el bosque (diferencias de 0.002 contra 0.045 de variación entre
particiones); quedó escrito ahí, con por qué igual conviene Lasso.

## Invitaciones: volver a ellas al entrar

Quien abría una invitación sin cuenta tenía que entrar o registrarse y luego buscar el
enlace otra vez. Ahora "Entrar" y "Crear cuenta" pasan por
`/invitaciones/:token/entrar`, que guarda la invitación en `:user_return_to` (lo que ya
leía `UserAuth.log_in_user/3`) y el correo en el flash; el alta y el inicio de sesión
salen con ese correo. No va en la URL para no dejarlo en el historial ni en los
registros. Pruebas: `invitacion_controller_test.exs` (entrar con contraseña regresa a la
invitación, el alta sale con el correo, una invitación aceptada o inexistente no guarda
nada). Detalle en `../producto/configuracion.md`, "Equipos".

## Roles en un equipo y pantalla de reportes

- **Roles:** `Teams.cambiar_rol/4` y un selector en cada fila de `/teams/:id` para quien es
  titular. Solo un titular cambia roles; el único titular no tiene selector y el equipo
  nunca se queda sin titular. Los titulares se leen con `FOR UPDATE` dentro de la
  transacción: dos titulares que se bajan a la vez no lo dejan sin ninguno. Quien cambia
  de rol se reconecta, como al quitarlo. Para que `teams.ex` no pasara del aviso de tamaño
  se quitaron los ejemplos de boilerplate del generador en las funciones de membresía.
- **Reportes:** `/reportes` para las cuentas confirmadas cuyo correo está en
  `MAPO_ADMINS` (nueva, en `.env.example`, `docker-compose.prod.yml` y
  `../despliegue.md`); para las demás da 404 y el menú de cuenta no la ofrece. Lista,
  filtra por estado (nuevo, en revisión, corregido, descartado) y lo cambia; quien
  reportó ve el estado en "Datos y cuenta".

**Validación:** pruebas de contexto y de pantalla (`teams_test.exs`, `show_test.exs`,
`reportes_live_test.exs`). En el navegador de pruebas, con la cuenta de capturas en
`MAPO_ADMINS` y dos reportes de la cuenta compañera: la lista, el filtro marcado en claro
y oscuro y en celular, y el selector de rol solo en la fila de la compañera.
