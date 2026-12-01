# `/mapa` sin cuenta (2026-12-01)

Decisión de Remi del 2026-12-01: `/mapa` se abre sin cuenta, con límites. Qué se
puede y qué no está en `../producto/mapa-sin-cuenta.md`.

## Qué se hizo

- `/mapa` pasó al `live_session` que monta la cuenta sin exigirla. Las demás vistas
  siguen pidiéndola.
- `MapaLive.Despacho` atiende los eventos de cada acetato (antes eran diez
  cláusulas en `index.ex`). Sin cuenta: "Tus datos" no responde, y lo que consulta a
  `mapo_core` pasa por `Limite.consulta_anonima?/1` (200 por hora por IP). Quitar un
  acetato no cuenta. Abrir un enlace permanente cuenta una vez.
- Metas y área por negocio usan `Limite.quien/1`: la cuenta, o `{:ip, ip}` con tope
  de 10 por hora en vez de 60.
- Marcas, sesiones y la lámina se ignoran en el servidor sin cuenta; en pantalla, las
  cintas de "Tus datos" y "Tus marcas" invitan a entrar, y "Descargar" cambia por
  "Entra para descargar".
- La IP sale de `UserAuth.meta/1` (último `x-forwarded-for`, el que pone Cloudflare).

## Validación

- `sin_cuenta_test.exs`: abre sin cuenta y sin descarga, los eventos de cuenta no
  truenan, un enlace con `?sesion=` pide entrar, y la 11.ª consulta pesada recibe el
  aviso. `mix precommit` verde (602 pruebas).
- Capturas sin sesión en teléfono, tableta y escritorio (`scripts/capturas/sin_cuenta.js`):
  el acetato del enlace se pinta, sin errores de consola.
- En producción, `GET /mapa` sin cookie responde 200 con "Entra para descargar".
  Revertir con `deploy-20261201c`.
