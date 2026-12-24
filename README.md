![Made with Python](https://forthebadge.com/images/badges/made-with-python.svg)
[![forthebadge](https://forthebadge.com/badges/made-with-elixir.svg)](https://forthebadge.com)
![Uses Git](http://ForTheBadge.com/images/badges/uses-git.svg)
![Build with Love](http://ForTheBadge.com/images/badges/built-with-love.svg)

```ascii
███╗   ███╗ █████╗ ██████╗  ██████╗
████╗ ████║██╔══██╗██╔══██╗██╔═══██╗
██╔████╔██║███████║██████╔╝██║   ██║
██║╚██╔╝██║██╔══██║██╔═══╝ ██║   ██║
██║ ╚═╝ ██║██║  ██║██║     ╚██████╔╝
╚═╝     ╚═╝╚═╝  ╚═╝╚═╝      ╚═════╝
        by RemLam (@RemiH06)          version 0.1.0
```

![Maintained](https://img.shields.io/badge/Maintained%3F-yes-green.svg?style=for-the-badge)
![BSL 1.1](https://img.shields.io/badge/License-BSL_1.1-blue.svg?style=for-the-badge)

## Qué es Mapo

Mapo es un sistema de apoyo a decisiones construido sobre datos
abiertos de México. A partir de información geoespacial, demográfica,
económica, ambiental y de seguridad, ayuda a responder preguntas que ya
traen una decisión implícita: dónde conviene abrir un negocio, qué
revisar antes de rentar en una colonia, o dónde faltan servicios
públicos.

Está en línea en **[mapo.remlam.dev](https://mapo.remlam.dev)**. El
[mapa](https://mapo.remlam.dev/mapa) se abre sin cuenta, con un tope de
consultas por hora; lo demás pide crear una.

Mapo nunca da un puntaje único: muestra cada criterio por separado, con
su fuente, y si falta un dato, lo dice. Quien pregunta decide.

**Mapo, powered by Gaiarda.**

## Qué se puede hacer

- **Mapa** (`/mapa`): capas que se enciman sobre un mismo plano (censo,
  negocios, vivienda, transporte público, riesgos, acceso a servicios,
  alcances en auto, la calle a pie). Incluye 15 metas guiadas, como
  abrir un restaurante, vivir sin auto o plantar árboles, y edificios
  en 3D con la sombra según la hora y la temporada.
- **Buscador** (`/buscador`): preguntas en español común, como "¿dónde
  pongo una floristería en Zapopan?" o "compara Zapopan con
  Guadalajara". Las resuelve un sistema experto sobre los mismos datos
  del mapa, sin generar texto libre; lo que no reconoce, lo dice.
- **Perfil** (`/perfil`): la ficha de cualquier zona, desde un estado
  hasta una colonia o un polígono dibujado, y las zonas que se le
  parecen.
- **Logística** (`/logistica`): rutas de reparto con flota mixta, varios
  depósitos, horarios, combustible y casetas.
- **Datos** (`/datos`): qué fuentes hay en cada estado y municipio, y
  qué parte cubren.
- **Trabajo en equipo**: marcas en tiempo real sobre el mismo plano,
  mapas guardados que se comparten y se combinan, y archivos propios
  para cruzarlos con las fuentes públicas.
- **Salidas**: láminas en PNG, PDF o SVG, datos en CSV, XLSX, GeoJSON,
  GeoPackage, Shapefile, GeoParquet y otros, y cómo citar cada fuente.

## Datos y cobertura

Los datos vienen de INEGI, CONAPO, CONEVAL, SESNSP, IMSS, SEP, Conagua,
OpenStreetMap y Copernicus, entre otras fuentes. Cada una tiene su
documento en [`docs/fuentes/`](docs/README.md#fuentes-de-datos), con su
origen, cómo se carga y sus problemas conocidos.

La cobertura es nacional, pero no pareja. El censo, los negocios y la
accesibilidad a pie y en auto cubren los 32 estados. Calor, árboles y
sombra por manzana se calcularon para las 92 metrópolis y las otras
3,136 localidades urbanas, con "sin dato" donde la fuente no alcanza a
ver. El transporte público con horarios depende de que la ciudad
publique los suyos.

## Estructura del repositorio

```
.
├── mapo/          → app Elixir + Phoenix LiveView. La cara al usuario:
│                     pantallas, cuentas, equipos y colaboración en
│                     tiempo real.
├── mapo_core/     → servicio Python + FastAPI. Carga de fuentes y
│                     cálculo: buscador, rutas (VRP), isócronas,
│                     Voronoi, accesibilidad.
├── scripts/       → preparación de datos, pruebas, capturas y respaldos.
├── estudios/      → análisis en notebook, aparte de la app.
├── design/        → logo y prototipos visuales.
├── docs/          → documentación.
└── docker-compose.yml
```

`mapo` y `mapo_core` se comunican por HTTP y comparten la misma
Postgres con PostGIS. El código base para descargar datos viene de
Gaiarda, el proyecto hermano, copiado y adaptado dentro de `mapo_core`:
Mapo no necesita que Gaiarda esté corriendo.

## Arranque rápido

Solo hace falta Docker.

1. Levanta la base de datos, `mapo_core` y la app:

   ```bash
   docker compose up -d
   ```

2. Crea las tablas de la app:

   ```bash
   docker compose exec mapo mix ecto.migrate
   ```

3. Carga datos. La base arranca vacía; para empezar con un estado (14 es
   Jalisco):

   ```bash
   docker compose exec mapo_core python -m mapo_core.cli estados
   docker compose exec mapo_core python -m mapo_core.cli municipios --estado 14
   docker compose exec mapo_core python -m mapo_core.cli agebs --estado 14
   docker compose exec mapo_core python -m mapo_core.cli censo_poblacion --estado 14
   docker compose exec mapo_core python -m mapo_core.cli denue --estado 14
   ```

4. Abre `http://localhost:1864`. Los correos de desarrollo, como el de
   confirmar la cuenta, llegan a `http://localhost:1864/dev/mailbox`.

El mapa base se descarga aparte (1.2 GB); sin él, el plano sale vacío,
pero las capas funcionan. Ese paso, las demás fuentes y las pruebas
están en [`docs/desarrollo.md`](docs/desarrollo.md); producción, en
[`docs/despliegue.md`](docs/despliegue.md).

## Documentación

El índice está en [`docs/README.md`](docs/README.md): producto,
arquitectura, fuentes, guías e historial de lo construido.

## Licencia

[Business Source License 1.1](LICENSE). El código se puede leer, modificar y usar
sin fines comerciales; venderlo u ofrecerlo como servicio de pago requiere una
licencia comercial. Cada versión pasa a AGPL-3.0 a los cuatro años de publicarse.

Las versiones hasta el commit `9677634` (2026-11-04) se publicaron con licencia MIT
y siguen bajo ella.
