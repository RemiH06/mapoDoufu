# `/mapa` sin cuenta

Desde el 2026-12-01, `/mapa` se abre sin iniciar sesión, con límites. Las demás
vistas (`/buscador`, `/perfil`, `/logistica`) siguen pidiendo cuenta. Desde la sesión 49,
las tablas de Riesgos y Servicios (antes `/riesgos` y `/accesibilidad`) están en `/mapa`: sin
cuenta, abrirlas, elegir un peligro o un servicio y cada consulta cuentan contra el tope por
IP; cambiar de vista, fijar, soltar y citar, no.

## Qué se puede

- Elegir zona y poner cualquier acetato de fuentes públicas: coropletas, vivienda,
  área por negocio, municipios, transporte, riesgos, servicios, alcances y metas.
- Abrir un enlace permanente y ver "Cómo citar".

## Qué no

- **Tus datos:** se suben a un equipo; la cinta invita a entrar o crear cuenta.
- **Marcas y sesiones:** son del equipo. Un enlace con `?sesion=` dice que hay que
  entrar.
- **Descargar** (lámina y datos): el botón cambia por "Entra para descargar". La
  descarga de datos (`POST /mapa/descarga`) ya pedía cuenta.
- **Zona guardada:** se guarda en la cuenta.

Los eventos de esas funciones se ignoran en el servidor aunque alguien los mande a
mano; no basta con esconder los botones.

## Topes por IP

Sin cuenta no hay a quién contarle las consultas, así que se cuentan por IP
(`Mapo.Limite`, en memoria; detrás de Cloudflare la IP es el último valor de
`x-forwarded-for`):

| Qué | Tope por hora | Con cuenta |
|---|---|---|
| Cualquier evento de un acetato que consulta a `mapo_core` (quitar no cuenta) y abrir un enlace | 200 | sin tope general |
| Consultas pesadas: metas y área por negocio | 10 | 60 por tipo |

Al pasarse, la cinta avisa que sin cuenta hay tope y que se puede entrar. Una red
con mucha gente detrás de la misma IP (una escuela) comparte el tope; es el costo
de no pedir cuenta, y entrar lo quita.
