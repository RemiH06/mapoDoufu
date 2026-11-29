# Configuración de la cuenta

`/configuracion/:apartado` (sesión 29j), con una barra lateral de apartados; en
celular la barra es una tira de pestañas arriba. `/users/settings` lleva a
`/configuracion/cuenta`, y los enlaces de cambio de correo siguen en
`/users/settings/confirm-email/:token` (es lo que llevan los correos ya mandados).
Código: `MapoWeb.ConfigLive.Index` y `MapoWeb.ConfigLive.Ayuda`.

## Modo sudo

La página se abre sin haber entrado hace poco. Lo que da acceso a la cuenta (correo,
contraseña) pide haber entrado en los últimos 10 minutos; si no, el apartado lo dice
y enlaza a `/users/log-in?volver=<apartado>`. El controlador de sesión solo acepta
como `volver` un apartado conocido (nunca una ruta libre) y regresa ahí. Al guardar
se vuelve a revisar, porque el plazo se vence con la página abierta.

## Apartados

- **Cuenta:** correo (con enlace de confirmación al nuevo) y la zona en la que opera,
  con el mismo selector de las vistas (`docs/producto/zona.md`).
- **Seguridad:** contraseña (de 12 a 72 caracteres; al guardarla se cierran las demás
  sesiones).
- **Apariencia:** tema y accesibilidad (abajo).
- **Cifras y fechas:** separadores y forma de las fechas (abajo).
- **Ayuda y fuentes:** preguntas frecuentes, la fecha de carga de cada fuente citable
  (la misma de su cita, `/fuentes/carga` de `mapo_core`, las 13 a la vez y solo al
  abrir el apartado) con enlace a su documento, y la licencia del código y de los datos.

## Preferencias

Van en `users.preferencias` (jsonb, `Mapo.Accounts.Preferencias`); lo que falta toma
su valor por omisión. Las de accesibilidad y las cifras llegan como `data-*` en
`<html>` (`MapoWeb.Preferencias.atributos/1`, solo las que no son de omisión) y, al
cambiarlas, la página las aplica sin recargar con el evento `mapo:preferencias`.

| Preferencia | Valores | Qué cambia |
|---|---|---|
| Tema | como el sistema, claro, oscuro | Es del dispositivo, no de la cuenta: `localStorage` (`phx:theme`), lo mismo que el botón de la esquina. "Como el sistema" borra la elección. |
| Movimiento | sistema, reducido | Reducido apaga animaciones y transiciones (`preferencias.css`) y los movimientos del plano: `easeTo` y `flyTo` saltan sin animar, y con ellos `fitBounds`, `panBy` y `zoomTo` (`plano.js`). El JS lo lee con `menosMovimiento()`. |
| Contraste | normal, alto | Alto lleva `--text2` y `--line` al color del texto (7:1 o más en todas las pieles) y engruesa el foco. |
| Daltonismo | no, sí | Los colores de categoría (`--f-*`, `--p-*`, `--r-*`: rutas de `/logistica`, peligros y semáforo de `/riesgos`, películas de cada enfoque) toman la paleta de Okabe-Ito, oscurecida en claro y aclarada en oscuro: 3:1 o más contra el fondo de las siete pieles en los dos modos. Las escalas por clases no cambian: ya eran aptas (`escalas.md`). |
| Cifras | coma (1,234.5), punto (1.234,5), espacio (1 234,5) | `MapoWeb.Cifras.cifra/1,2` en el servidor y `toLocaleString(localeCifras())` en el JS (es-MX, de-DE, fr-FR). El espacio es el angosto que no se parte (U+202F). |
| Fechas | larga, ISO, corta | `MapoWeb.Cifras.fecha/1`, con el día del centro de México (UTC-6). |

Las cifras y fechas que arma el servidor leen la preferencia del proceso
(`MapoWeb.Preferencias.usar/1`, en el plug de sesión y en el `on_mount` de
`MapoWeb.UserAuth`): `cifra/1` se llama desde cientos de lugares sin la cuenta a la
mano. Cada petición y cada LiveView es su propio proceso. Lo que se descarga (CSV,
GeoJSON, citas) no cambia: siempre punto decimal y sin separador de miles.

El plano y los mapas chicos vuelven a pintar sus tintas cuando cambian
`data-contraste` o `data-daltonismo`, igual que con el tema.
