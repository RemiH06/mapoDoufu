# Última pasada de seguridad, diciembre 2026

Sesión 30b, el 2026-12-01. Desplegada ese día (`5a72c8c`), con respaldo previo de la base. Revertir: `deploy-20261201b` (sin migración; `up -d --build` vuelve a crear la base sin la opción nueva de Postgres). Casos esquina de lo construido de la 18 en adelante
(`git log 5f5fbce..`), sobre la base de la 17
([2026-11-seguridad.md](2026-11-seguridad.md)). La pasada empezó con un arnés que
mete basura en cada ruta de `mapo_core`. Corrido sin topes, uno de sus casos llenó la
memoria de la VM de WSL de Pixilate y tumbó producción unos minutos. De ahí salió el
hallazgo más grande: nada en Mapo tenía tope de memoria ni de tiempo.

## Hallazgos y correcciones

| Hallazgo | Riesgo | Qué se hizo |
|---|---|---|
| Ningún contenedor tenía tope de memoria y la VM se comparte con otros proyectos. `num_direcciones` de 40 cifras en `/isocronas/calcular` llenó la memoria de `mapo_core` en pruebas y colgó toda la VM, producción incluida (530 en Cloudflare). Se recuperó reiniciando WSL | Alto como clase: una sola petición desbocada tiraba todo. Esta en concreto solo la alcanza `mapo`, que valida los minutos | `mem_limit` en la base (4 GB) y en `mapo` (2 GB); el proceso del servidor de `mapo_core` con `RLIMIT_AS` (`MAPO_CORE_MEMORIA_GB`, 6 GB), que da `MemoryError` a esa petición y sigue sirviendo. Pruebas con topes propios. `/isocronas/calcular` valida latitud, longitud, minutos (240) y direcciones (64), sin NaN ni infinito |
| La distancia entre capas con radio, en una zona densa: 20,000 contra 20,000 puntos pasaban de 200 s (se cortó ahí; el tope es 50,000). Ecto dejaba de esperar a los 120 s, pero Postgres no se entera de que el cliente se fue y la consulta seguía hasta terminar | Alto: una cuenta cualquiera, con el tope de 60 cálculos por hora, podía ocupar núcleos de la base durante minutos | `SET LOCAL statement_timeout` igual al de Ecto en las dos consultas de `Capas.Distancias`. Además, en Postgres `client_connection_check_interval=10s`: cualquier consulta huérfana, de `mapo` o de `mapo_core`, muere cuando su cliente se va. Comprobado con una consulta de 60 s: sin cliente, muere antes de 14 s; con la opción apagada, sigue viva |
| `mapo_core` no cortaba ninguna consulta | Medio | `statement_timeout` de 150 s en el pool del servidor (lo más que espera `mapo`); el CLI no lo lleva. Una consulta cortada responde 504 |
| Metas, logística, zona de reparto, Voronoi y zonas candidatas y patrón del buscador no tenían límite por cuenta. Una meta con alcance rutea en vivo (hasta unas 2,500 consultas a OSRM) | Medio: una cuenta podía tener ocupados a `mapo_core` y a OSRM sin parar | `Mapo.Limite.pesada/4`: 60 por hora por tipo, 300 para las zonas candidatas (se vuelven a pedir al mover un criterio). El aviso llega por el mismo camino que un 422 de `mapo_core` |
| A quien sacan de un equipo con `/sesiones/:id`, `/mapa?sesion=` o `/perfil` abiertos le seguían llegando por PubSub las marcas, notas y presencia del equipo hasta recargar. Escribir sí se revisaba en cada evento | Medio | Al quitar un miembro se desconectan sus LiveViews (`UserAuth.reconectar_cuenta/1`): se reconectan solos y su `mount` vuelve a revisar la membresía. Prueba que espera el `disconnect`, comprobada quitando la llamada |
| El registro decía "ya está en uso" con un correo registrado, y el enlace mágico mandaba el correo dentro de la petición: tardaba más si la cuenta existía | Medio: enumeración de cuentas | El registro responde igual y le manda a esa cuenta un enlace para entrar (con el tope de 5 por hora del enlace). El correo sale en otro proceso (`deliver_login_instructions_aparte/2`); el token se guarda antes de responder |
| La foto de perfil solo revisaba la firma JPEG: uno de 100 KB podía declarar 65,535 x 65,535 y traer EXIF si se subía sin pasar por el navegador | Medio: le revienta la pestaña a quien comparte equipo; la ubicación de la foto | Se lee la cabecera: el SOF con lados de 1 a 1,024 y sin APP1. Comprobado con la subida real desde Chromium (el recorte con canvas pasa) |
| Un id de 40 cifras en la URL (`/mapa?capa=`, `/teams/:id`, `/fotos/:id`, `/capas/:id/...`) tronaba en Postgrex | Bajo: 500 o el LiveView caído | Plug `ids_validos` en el router (cualquier `*id` de la ruta que no quepa en `bigint` es 404) y `Mapo.Id.entero/1` para los ids de la URL y de los formularios |
| `\x00` en un parámetro de `mapo_core` daba 500 | Bajo | `psycopg.DataError` responde 422 |
| Correos con caracteres invisibles (espacio de ancho cero, guion suave) o con la misma letra compuesta y descompuesta pasaban como correos distintos | Bajo: dos cuentas que se ven iguales en la lista del equipo | Se guardan y se buscan en NFC y sin espacios a los lados; el formato rechaza `\p{C}`. También en las invitaciones |
| `mapo_core` instalaba con `pip` y `>=`: cada `--build` traía versiones sin revisar. El `uv.lock` versionado estaba viejo (ni traía pyarrow) | Bajo: cadena de suministro | Lock regenerado (casi igual a lo que corría en producción) y el Dockerfile instala de él con hashes. `pip-audit` limpio |
| `idna` 7.1.0: decodificar una etiqueta `xn--` larga gasta CPU de forma superlineal (EEF-CVE-2026-117678) | Bajo: Mapo no le pasa hosts ajenos; solo Swoosh la usa | `idna` 8.0.0 con Swoosh 1.30.0 (de arrastre, Finch y NimblePool) |

## Lo que se revisó y estaba bien

- **Patrones (18).** El radio de los focos no lo manda el navegador: sale de la
  distancia media al azar, con tope de 300,000 negocios y 50 focos. La recarga de
  DENUE lee columnas por nombre (`DictReader`): una columna nueva se ignora y una
  que falte truena con su nombre.
- **Expedientes (19).** La `url` de procedencia solo se vuelve enlace si empieza con
  `http://` o `https://`; `javascript:` o `data:` salen como texto escapado, y nadie
  en el servidor la pide. Las fechas solo se leen entre 1900 y 2100 con día válido;
  con zona horaria no se reconocen como fecha y se quedan como texto. Los números
  solo finitos. En el ráster, NaN e infinito se enmascaran, y un nodata que no cabe
  en el tipo pasa a uno más ancho.
- **Cargadores (20 a 28).** Ninguno desactiva certificados. El único que extrae un
  ZIP a disco (`crudos.shapefile_en_zip`) usa `zipfile.extract`, que quita `../` y
  rutas absolutas, y sus ZIP son crudos que se bajan a mano de fuentes oficiales.
- **Enlaces permanentes.** El arnés de Phoenix pasó cada pantalla con el marcador en
  cada parámetro y con todos a la vez: nada sale sin escapar. Una capa o sesión de
  otro equipo y una que no existe dan el mismo mensaje.
- **Cuota con subidas simultáneas.** Ya tomaba un candado por equipo. Con conexiones
  de verdad (`scripts/pruebas/carrera_cuota.exs`), 8 subidas a la vez cerca del tope:
  pasa una. Sin el candado pasaban 5 y el equipo quedaba en 520 MB de 500.
- **Autorización de eventos con id.** Anotaciones, notas, capas, sesiones abiertas,
  passkeys e invitaciones revisan el papel en el equipo y el dueño en cada escritura.
  Un id basura en un evento tumba solo el proceso de quien lo manda (se acepta).
- **Logo de la infografía.** Nunca sale del navegador: no hay superficie de servidor.
- **Correo.** SPF de `mail.mapo.remlam.dev` con AhaSend y DKIM (selector `ahasend`)
  publicados; `remlam.dev` con DMARC `reject`.
- **Dependencias.** Los 54 paquetes de `mix.lock` contra OSV (la consulta encontró el
  aviso de `idna` 7.1.0, así que funciona): limpios. MapLibre 6.19.0, pmtiles 4.5.0,
  basemaps 5.7.2, fflate 0.8.3 y anime.js 4.5.0, limpios. `npm audit` de capturas, 0.
- **Pruebas intermitentes.** 21 corridas completas de `mix test` (15 sin carga y 6 con
  `pytest` corriendo a la vez) sin una falla. No se reprodujo; `test_helper.exs` ya
  espera 1 s en `assert_receive`.

## Historia de git reescrita

El 2026-12-01 se reescribió la historia desde el 2026-11-15 para quitar de una
validación vieja el nombre de un establecimiento. El árbol de archivos quedó igual; los
hashes y los tags `deploy-...` de esas fechas cambiaron, y los que cita `docs/` ya son
los nuevos.

## Pendiente

- DMARC de `mail.mapo.remlam.dev`: en `p=quarantine` desde el 2026-12-10, después de que un
  correo real de AhaSend pasara SPF, DKIM (`d=mail.mapo.remlam.dev`) y DMARC alineados.
  Subirlo a `p=reject` hacia fin de diciembre si los correos siguen llegando.
- Cambiar el correo desde la configuración todavía dice si el nuevo ya tiene cuenta
  (requiere sesión y modo sudo).
- Las pruebas intermitentes, si vuelven a salir: anotar la semilla.
