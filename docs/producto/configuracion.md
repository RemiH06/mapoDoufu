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

- **Cuenta:** foto (abajo), correo (con enlace de confirmación al nuevo) y la zona en
  la que opera, con el mismo selector de las vistas (`docs/producto/zona.md`).
- **Seguridad:** contraseña (de 12 a 72 caracteres; al guardarla se cierran las demás
  sesiones), segundo factor, sesiones abiertas y registro de actividad (abajo).
- **Apariencia:** tema y accesibilidad (abajo).
- **Cifras y fechas:** separadores y forma de las fechas (abajo).
- **Avisos:** los correos opcionales (abajo).
- **Cuota y uso:** lo que lleva gastado cada equipo en datos propios contra su cuota
  (500 MB por equipo, 50 MB por archivo, `Mapo.Capas`), cuántas marcas, notas, capas
  y mapas guardados son suyos, y que las consultas pesadas tienen un tope por hora.
- **Datos y cuenta:** descargar los datos, los reportes que mandó y borrar la cuenta (abajo).
- **Ayuda y fuentes:** preguntas frecuentes, la fecha de carga de cada fuente citable
  (la misma de su cita, `/fuentes/carga` de `mapo_core`, las 13 a la vez y solo al
  abrir el apartado) con enlace a su documento, el formulario para reportar un dato y la
  licencia del código y de los datos.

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

## Seguridad

### Segundo factor (TOTP)

`Mapo.Accounts.Seguridad`, con `nimble_totp` (RFC 6238: SHA-1, 6 cifras, 30 s) y
`eqrcode` para el QR. Las passkeys van aparte (abajo).

- **Activar** (modo sudo): se genera un secreto que no se guarda hasta que la persona
  escribe un código de su app; así se sabe que la app lo tiene bien. Se muestra el QR
  (`otpauth://`, siempre negro sobre blanco) y la clave en base32 para escribirla a mano.
- **Secreto cifrado** con la `secret_key_base` (`Plug.Crypto.encrypt`): quien solo lee la
  base no puede generar códigos. Si la llave cambia, los secretos no se descifran: cada
  quien entra con un código de recuperación y vuelve a activarlo.
- **Códigos de recuperación:** diez de 10 caracteres de base32 (50 bits), en dos grupos de
  5; se guarda el SHA-256 de cada uno y se muestran una sola vez. Cada uno sirve una vez
  (se gasta con un `array_remove` atómico); se aceptan con mayúsculas, espacios o sin guion.
  "Generar códigos nuevos" invalida los anteriores.
- **Verificar:** vale el código del periodo actual o del anterior (reloj del teléfono
  atrasado), y nunca uno de un periodo igual o anterior al último usado: el mismo código
  no sirve dos veces, ni con dos peticiones a la vez (`totp_ultimo`, actualización
  condicionada).
- **Desactivar** (modo sudo) pide un código vigente o uno de recuperación.

### Segundo paso al entrar

Con segundo factor, la contraseña o el enlace mágico no abren la sesión: dejan en la
cookie firmada de sesión `segundo_paso` (cuenta, hora, "recordarme", con qué entró) y
llevan a `/users/segundo-paso`. Dura 5 minutos; hay 5 intentos por cuenta cada 15 minutos
(`Mapo.Limite`). Un código equivocado queda en el registro de la cuenta. Al cambiar la
contraseña desde la configuración no se vuelve a pedir: ya estaba en modo sudo. Una
passkey de la cuenta sirve en lugar del código (abajo).

### Passkeys

`Mapo.Accounts.Passkeys`, con `wax_` (verifica CBOR, COSE, firma, origen y dominio) y
`assets/js/passkey.js` (pasa el reto al navegador y la respuesta al servidor). Son otra
forma de entrar, no un tercer factor; la contraseña y el enlace siguen sirviendo
(decisión de Remi, 2026-11-29).

- **Qué se guarda** (tabla `passkeys`): el identificador de la credencial, la llave
  pública (COSE, en `term_to_binary`), el contador de firmas, los transportes, un nombre
  y cuándo se usó. La llave privada nunca sale del dispositivo; con la pública solo se
  comprueban firmas, así que no va cifrada: quien lea la base no puede entrar con ella.
- **Dominio:** quedan ligadas a `PHX_HOST` (`mapo.remlam.dev`, no todo `remlam.dev`).
  Cambiar el nombre deja inservibles las que existan. Por la tailnet no se ofrecen. En
  desarrollo el dominio es `localhost`: con `127.0.0.1` no sirven (WebAuthn no acepta una
  IP).
- **Agregar** (modo sudo, en Seguridad): la LiveView genera el reto y lo guarda en su
  proceso; el navegador crea la llave (detectable, con verificación de la persona) y la
  LiveView revisa la atestación (`none`: no se pide marca de fabricante). Toma el nombre
  del navegador ("Chrome en Windows") y abre el campo para cambiarlo. Hasta 10 por
  cuenta; `users.passkey_handle` (16 bytes al azar) es el identificador de la cuenta ante
  el dispositivo: no lleva el id ni el correo.
- **Entrar:** `GET /users/passkey/reto` deja el reto en la cookie firmada de sesión (5
  minutos) y lo da en JSON; `POST /users/passkey` manda la firma y lo borra, así que una
  firma no sirve dos veces. No hace falta escribir el correo: el navegador ofrece las
  passkeys de Mapo que tenga, con el botón o como sugerencia en el campo de correo
  (`autocomplete="username webauthn"`). Se pide verificar a la persona (huella, cara o
  PIN), así que no se pide el segundo paso. Entra recordando la sesión 14 días. 20
  intentos fallidos por IP cada 15 minutos.
- **En el segundo paso:** quien entró con contraseña o enlace y tiene app de
  autenticación puede usar una passkey en vez del código; el reto solo acepta las de esa
  cuenta.
- **Contador:** si el autenticador lo lleva, tiene que subir en cada firma (se revisa y se
  guarda en la misma actualización); si no sube, se rechaza (llave copiada o firma
  repetida). Las passkeys que se sincronizan entre dispositivos lo dejan en 0.
- **Quitar** (modo sudo) y **renombrar** (sin sudo). Agregar o quitar avisa por correo y
  queda en el registro de actividad.

Pruebas: `test/support/autenticador_falso.ex` es un autenticador con llave P-256 real,
así que las pruebas pasan por la verificación completa de `wax_`. En navegador,
`scripts/capturas/passkeys.js` usa el autenticador virtual de Chromium (CDP) con
`MAPO_URL=http://localhost:4000`.

### Sesiones abiertas

Cada cookie de sesión vigente (14 días) con navegador y sistema (`MapoWeb.Agente`, del
`User-Agent`), IP y desde cuándo. Se cierra una (nunca la propia, que se cierra con
"Salir") o todas las demás; sus LiveViews se desconectan al momento. Una sesión que se
renueva a los 7 días deja la anterior viva hasta que vence, así que un navegador puede
salir dos veces. Las sesiones de antes de la 29j no tienen navegador ni IP.

La IP: detrás del túnel de Cloudflare, `cf-connecting-ip` en las peticiones y el último
valor de `x-forwarded-for` en el WebSocket (el que agrega Cloudflare); si no vienen, la
de la conexión. Solo se muestra: nada se decide con ella.

### Registro de actividad

`eventos_cuenta`: entradas (con qué y si con segundo factor), contraseña equivocada para
ese correo, código equivocado en el segundo paso, salidas, cambios de contraseña y de
correo, segundo factor activado o desactivado, códigos nuevos o usados, passkeys
agregadas o quitadas y sesiones cerradas, con IP y navegador. Se ven los últimos 50; `Mapo.Limpieza` borra cada hora lo
de más de 90 días. A quien intenta entrar no se le dice si el correo existe; lo ve la
persona dueña de la cuenta.

## Foto de perfil

Sesión 29. Sirve para ver quién está conectado a una sesión del equipo (`marcas.md`).

- **En el navegador** (`assets/js/foto_perfil.js`): la imagen se recorta cuadrada al
  centro, se reduce a 256 px y se vuelve a codificar en JPEG al 85 %. No sube la foto
  original ni su EXIF (en un celular trae el lugar donde se tomó). La orientación del
  EXIF se aplica antes. Un formato que el navegador no abre (HEIC en algunos) se dice.
- **En el servidor** (`Mapo.Accounts.Foto`): solo JPEG de 100 KB o menos. No decodifica
  los píxeles, pero lee la cabecera: los lados que declara (el SOF) van de 1 a 1,024 px y
  no puede traer EXIF (APP1). Lo primero frena un JPEG chico que declara 65,535 x 65,535 y
  le revienta la pestaña a quien lo ve; lo segundo, a quien suba sin pasar por el
  navegador (sesión 30b). Va en su propia tabla (`fotos_perfil`), no en `users`, y se
  borra con la cuenta.
- **Quién la ve:** `/fotos/:id` responde solo a la persona y a quien comparte algún equipo
  con ella; a los demás, 404 sin decir si hay foto. Se sirve como `image/jpeg` con
  `nosniff` y caché privada; la URL lleva la versión (`?v=`), así que al cambiarla no se
  ve la vieja.
- Sin foto, la cara son las iniciales del correo en el color del lápiz.

## Avisos por correo

`Mapo.Accounts.Avisos`, disparados desde el registro de actividad. El envío va en otro
proceso para que un correo lento no detenga una entrada; lo que se consulta en la base
va antes, en el proceso que llama.

- **Siempre:** contraseña cambiada, segundo factor activado o desactivado, códigos de
  recuperación nuevos, passkey agregada o quitada, borrado pedido (con la fecha) o cancelado, y cambio de correo
  (al correo de antes: si alguien más lo cambió, la persona dueña se entera).
- **Entrada desde un navegador nuevo** (sí por omisión): el `User-Agent` no aparece en
  ninguna entrada de los últimos 90 días. La primera entrada que registra la cuenta no
  avisa (no hay con qué comparar), así que desplegar esto no manda correos a todas.
- **Sesión nueva en uno de tus equipos** (no por omisión): a cada miembro que lo pidió,
  menos a quien la abrió.

## Datos y cuenta

- **Descargar** (`/configuracion/exportar`, `Mapo.Accounts.Exportar`): un JSON con la
  cuenta y sus preferencias, equipos y rol, sus marcas con geometría GeoJSON, sus notas
  de perfil, las capas que subió (sin renglones), sus mapas guardados, sus passkeys (nombre y fechas), sus
  sesiones abiertas, el registro de
  actividad y sus reportes. Nunca la contraseña, el secreto del segundo factor ni los
  códigos, ni como hash.
- **Borrar** (`Mapo.Accounts.Baja`, modo sudo y escribir el correo): deja `eliminar_en`
  a 30 días. Mientras tanto la cuenta funciona y cada página lleva una tira abajo con la
  fecha y "Cancelar" (en "Datos y cuenta" no, ahí está el aviso completo). Antes de
  pedirlo se ve qué pasará con cada equipo. `Mapo.Limpieza` borra las vencidas cada hora:
  la cuenta y lo que cuelga de ella (sesiones, registro, marcas, notas, mapas guardados,
  membresías, por cascada); las capas que subió se quedan con su equipo; un equipo donde era la única
  persona se borra completo; uno donde era la única titular pasa a la persona admin más
  antigua o, si no hay, al miembro más antiguo (no se le pide nombrar a alguien antes:
  si quiere elegir, puede hacer titular a otra persona en `/teams/:id`).

## Equipos

`/teams` (`MapoWeb.TeamLive.Index`): cada equipo es un desplegable con tu rol, cuántas
personas tiene y cuántos mapas; adentro, sus sesiones (mapas compartidos) de la más
activa a la menos, con cuántas marcas tiene cada una y la fecha de su última actividad,
y sus datos propios con enlace directo a `/mapa?capa=`. Si solo hay un equipo, va
abierto. Miembros e invitaciones siguen en `/teams/:id`.

**Roles** (`/teams/:id`, `Teams.cambiar_rol/4`): titular, admin o miembro. Solo un
titular cambia roles, con un selector en la fila de cada persona, también la suya. El
único titular no tiene selector: el equipo nunca se queda sin titular (los titulares se
bloquean en la transacción, así que dos que se bajan a la vez tampoco lo dejan sin
ninguno). Quien cambia de rol se reconecta para que sus pantallas abiertas tomen el
nuevo. Admin agrega e invita, y quita miembros; quitar a un admin o a un titular, y
cambiar roles, es de titulares.

**Abrir una invitación sin cuenta** (`/invitaciones/:token`): "Entrar" y "Crear cuenta"
pasan por `/invitaciones/:token/entrar` (`MapoWeb.InvitacionController`), que guarda la
invitación como destino al entrar (`:user_return_to`) y deja el correo invitado en el
formulario. Al entrar con contraseña, enlace del correo, passkey o segundo factor se
vuelve a la invitación para aceptarla. El enlace del correo regresa solo si se abre en el
mismo navegador (la sesión es la misma). El correo no viaja en la URL: va en el flash.
Una invitación que no existe o ya se aceptó no guarda nada.

## Reportar un dato

En "Ayuda y fuentes" (`Mapo.Reportes`, tabla `reportes_datos`): fuente (las 13 citables o
"Otra o no sé"), zona y qué dice Mapo contra qué debería decir. Se guarda con estado
`nuevo` y, si la instalación tiene contacto (`MAPO_CONTACTO`), le llega un correo. Diez
al día por cuenta. Si la cuenta se borra, el reporte se queda sin autor.

**Atenderlos** (`/reportes`, `MapoWeb.ReportesLive.Index`): solo para las cuentas
confirmadas cuyo correo está en `MAPO_ADMINS` (`../despliegue.md`); para las demás la
ruta da 404 y el menú de cuenta no la ofrece. Lista todos los reportes, del más reciente
al más viejo, con fuente, zona, texto, quién lo mandó ("Cuenta borrada" si ya no existe)
y su estado: nuevo, en revisión, corregido o descartado, con filtro por estado y cuántos
hay en cada uno. Quien reportó ve el estado de los suyos en "Datos y cuenta".
