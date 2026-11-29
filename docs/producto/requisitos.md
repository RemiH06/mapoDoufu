# Requisitos de Mapo

Formaliza lo decidido en `vision.md` y `../arquitectura/` en dos
listas. No inventa alcance nuevo, solo lo ordena. Se actualiza cuando
una decisión de producto cambie.

**Estado**: Listo = construido y funcionando. Parcial = construido en
parte, ver la nota. Vigente = no es un entregable único, es un
principio que se aplica de forma continua. Pendiente = no empezado. El
detalle de lo ya construido vive en `../historial/`.

## Requerimientos funcionales

| ID | Requerimiento | Estado |
|---|---|---|
| RF1 | Autenticación de cuentas personales (registro, login, recuperación de contraseña) | Listo (la recuperación es vía magic link por correo, no un flujo de "reset password" aparte). En producción, adaptador de AhaSend listo en código (`despliegue.md`, "Correo"); falta la llave |
| RF2 | Sesiones de equipo: varias personas autenticadas comparten una misma sesión de trabajo | Listo |
| RF3 | Colaboración en tiempo real: anotaciones sobre el mismo mapa visibles para todo el equipo sin recargar la página | Listo |
| RF4 | Modo técnico: mapas personalizables, con múltiples capas y estadísticas cruzadas de los enfoques disponibles | Listo (capas múltiples en `/mapa`, estadísticas cruzadas en `/perfil`, confirmado con datos reales de Jalisco) |
| RF5 | Capacidad de isócronas y otras vistas espaciales derivadas de tiempo/distancia de traslado | Listo (isócronas como capa en `/mapa`) |
| RF6 | Modo buscador: preguntas en lenguaje natural acotado (intención + parámetros fijos), resueltas por un sistema experto contra la misma data del modo técnico, sin generar texto libre ni inventar respuestas | Listo: pantalla `/buscador`, analizador determinista, resolución sobre las consultas del modo técnico y zonas candidatas con criterios a la vista (`buscador.md`). Probado con los casos por rubro |
| RF7 | Motor de logística (VRP): múltiples vehículos, capacidad de carga, ventanas de tiempo de entrega, paradas comerciales con restricciones propias | Hecho (29i): `/logistica` con flota mixta por grupos, varios depósitos, jornada, ventanas, tiempo de servicio y vehículos permitidos por parada, costos de combustible y casetas por ruta, y zona de reparto (`POST /vrp/zona`). Ver `logistica.md` |
| RF8 | Vendorizar (no consumir en vivo) las fuentes de datos de Gaiarda: código de descarga/normalización propio, sin depender de un Gaiarda corriendo en ningún lado | Listo: geoestadístico, censo, DENUE, ENIGH, ENOE y SESNSP vendorizados y cargados con datos reales (ver `../fuentes/`). SESNSP se carga a mano (no hay descarga pública automatizable) |
| RF9 | Casos de ejemplo iniciales, probados en ambos modos: floristería, call center, supermercado, consultorio/hospital, estación de policía | Listo: los cinco casos probados en los dos modos con datos reales y las mismas cifras (`../historial/2026-11-casos-rubro.md`, `tests/test_casos_rubro.py`) |
| RF10 | Datos propios: un equipo sube archivos y los ve como capa sobre las fuentes públicas | Hecho: tabla, vectorial y ráster como acetatos, hasta tres a la vez, y cruce por zona con censo y DENUE (`datos-propios.md`) |
| RF11 | Vistas temáticas: capas públicas de un tema (vivienda, ambiental...) con su fuente, nivel y método a la vista | Parcial: vivienda por municipio como acetato de `/mapa` con SHF, SNIIV, Intercensal 2025 y ENVI por separado (`vista-vivienda.md`). Falta ambiental y el catálogo de capas del plan nacional |

## Requerimientos no funcionales

| ID | Requerimiento | Estado |
|---|---|---|
| RNF1 | Interfaz completa en español mexicano | Listo |
| RNF2 | Modo claro/oscuro disponible en toda la aplicación | Listo |
| RNF3 | Animaciones de fondo en pantallas como login y configuración, con un toggle para desactivarlas | Descartado en la sesión 5: Mapo no lleva fondo animado y `prefers-reduced-motion` apaga el poco movimiento que queda (ver `decisiones.md`) |
| RNF4 | Todo el stack corre en Docker; no depende de tener Elixir/Python instalados directo en la máquina de desarrollo | Listo |
| RNF5 | Transparencia metodológica: no reducir decisiones a un puntaje único que esconda su metodología (heredado de Gaiarda, ej. seguridad sin puntaje) | Vigente (VRP, isócronas, Voronoi, coloreado, perfil de zona, zonas candidatas) |
| RNF6 | Honestidad ante datos faltantes: no inventar clasificaciones ni fuentes que no existen; declarar explícitamente cuando un enfoque no tiene fuente o dato | Vigente (`valor_choropleth: null`, secciones `null` en `/perfil_zona` cuando no hay datos de ese municipio, campo `metodo` en todo lo que depende de OSRM, 503 honesto si la base no responde) |
| RNF7 | Estructura de datos escalable: agregar un enfoque o fuente nueva debe ser agregar un módulo, no reestructurar lo existente | Vigente (cada capacidad y cada fuente de `mapo_core` es su propio módulo) |
| RNF8 | Comunicación entre `mapo` (Elixir) y `mapo_core` (Python) por HTTP simple; sin colas de mensajes ni RPC binario en esta primera versión | Listo |
| RNF9 | Licencia BSL 1.1 (MIT hasta el 2026-11-04), repo público bajo el nombre "Mapo" | Listo |
| RNF10 | Mensajes de commit en formato conventional commits, lo más cortos posible; sin guión largo en ningún texto, código o commit | Vigente |
