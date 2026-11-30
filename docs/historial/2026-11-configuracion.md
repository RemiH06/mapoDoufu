# Configuración, seguridad de la cuenta y equipos (noviembre 2026)

## Sesión 29j (2026-11-29, de noche)

Antes, `/users/settings` era la página de phx.gen.auth (correo y contraseña) y pedía
haber entrado hace menos de 10 minutos solo para abrirla; copiar los datos o borrar la
cuenta era escribir al contacto. Pedido del bloque 29: equipos con mapas y sesiones
desplegables; configuración con barra lateral (cuenta, seguridad, tema, accesibilidad,
zona, formato, avisos, cuota y uso, exportar y borrar, reportar un dato, fecha de corte
de cada fuente, FAQ, privacidad, licencia). Decisiones de Remi: passkeys otro día, con
Remi; borrar con 30 días de gracia; sin API (no hay llaves). Todo en
[../producto/configuracion.md](../producto/configuracion.md).

- [x] **`/configuracion/:apartado`** con barra lateral; `/users/settings` redirige y los
      enlaces de cambio de correo ya mandados siguen sirviendo. Modo sudo solo para lo que
      da acceso, con regreso al apartado (`volver`, solo apartados conocidos).
- [x] **Preferencias por cuenta** (`users.preferencias`): menos movimiento (CSS y los
      movimientos del plano), alto contraste, daltonismo (Okabe-Ito en las variables de
      categoría, 3:1 contra las siete pieles en los dos modos), cifras y fechas en servidor
      y en JS. El tema sigue siendo del dispositivo.
- [x] **Ayuda y fuentes:** preguntas frecuentes, fecha de carga de las 13 fuentes citables
      con enlace a su documento, licencia y el formulario de reporte.
- [x] **Segundo factor TOTP** con códigos de recuperación, segundo paso al entrar,
      sesiones abiertas con navegador e IP, y registro de actividad de 90 días.
- [x] **Avisos por correo** de seguridad (siempre) y opcionales (navegador nuevo, sesión
      nueva en un equipo); el cambio de correo avisa al correo de antes.
- [x] **Cuota y uso, exportar a JSON y borrar con 30 días de gracia** (tira con fecha y
      "Cancelar" en cada página; la titularidad pasa sola al borrar).
- [x] **`/teams`:** cada equipo desplegable con sus sesiones (marcas y última actividad)
      y sus datos propios, abierto si solo hay uno.

### Lo que salió en el camino

- `mix precommit` formatea en Pixilate y el formato no regresaba a la laptop: los
  commits llevaban código sin formatear. Ahora, después de `precommit`, se traen `lib`,
  `test`, `config` y las migraciones con `tar` (sincronizando antes, o se pisa lo editado
  después de la última sincronización).
- `connect_info :x_headers` solo trae encabezados `x-*`: en el WebSocket la IP sale del
  último valor de `x-forwarded-for` (el que agrega Cloudflare), no de `cf-connecting-ip`.
- La muestra de cifras no se volvía a pintar al cambiar la preferencia: una llamada sin
  assigns no entra al seguimiento de cambios de LiveView. Ahora depende de la cuenta.
- Con Barlow, el punto y la coma de "1.385.629,5" casi no se distinguen: las muestras van
  en la monoespaciada.
- En celular la tira de borrado tapaba el botón para cancelarlo: no se muestra en "Datos
  y cuenta" y las páginas dejan espacio abajo.
- `mix deps.get` avisa de vulnerabilidades en dependencias que ya estaban (phoenix,
  phoenix_live_view, plug, db_connection, idna); quedó anotado en `steps.md` para la 30b (seguridad).

Capturas: `scripts/capturas/config29j.js` (`apartados`, `preferencias`, `segundo`, que
activa y desactiva el segundo factor con un TOTP calculado en Node, `baja` y `equipos`).
Desplegada el 2026-11-29 (`deploy-20261129c`), con respaldo antes de las tres migraciones.

## Passkeys (2026-11-29)

Decisiones de Remi: otra forma de entrar, no tercer factor; la contraseña se queda;
ligadas a `mapo.remlam.dev` y no a todo `remlam.dev`. Detalle en
[../producto/configuracion.md](../producto/configuracion.md), "Passkeys".

- [x] Agregar, renombrar y quitar en Seguridad (hasta 10, modo sudo para agregar y
      quitar, aviso por correo).
- [x] Entrar sin escribir el correo: botón y sugerencia en el campo de correo. No pide el
      segundo paso; en el segundo paso también sirve una passkey.
- [x] Contador de firmas que tiene que subir; reto de un solo uso en la cookie de sesión.

### Lo que salió en el camino

- El autenticador virtual de Chromium acepta solo la sugerencia del campo de correo: la
  página de entrar se iba sola antes del clic. El script la apaga con `?sin_sugerencia`
  para probar el botón y después prueba la sugerencia aparte.
- `sincronizar.sh` manda el `mix.lock` de la laptop: después de agregar una dependencia
  hay que correr `deps.get` en Pixilate y traer el `mix.lock` de regreso.
- Las capturas entran por `127.0.0.1`, y WebAuthn no acepta una IP como dominio:
  `capturas.sh` ahora respeta `MAPO_URL` para usar `localhost`.

Pruebas: `test/support/autenticador_falso.ex` (llave P-256 real) y
`scripts/capturas/passkeys.js` (las seis vistas; con `segundo`, el segundo paso).
