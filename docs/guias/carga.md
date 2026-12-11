# Prueba de carga del buscador

`scripts/carga/` es una simulación de Gatling (Java) de lo que hace una persona en
`/buscador`, contra `mapo_core`: escribe una pregunta (`/buscador/interpretar`), espera de 2 a
6 s, la resuelve (`/buscador/resolver`) y, si es "dónde poner", espera de 3 a 8 s y pide las
zonas candidatas (`/buscador/zonas`). Las preguntas salen al azar de las 102 de la sesión 51
(`mapo_core/tests/buscador_modelo/preguntas.jsonl`).

## Cómo se corre

En el servidor, con el código copiado (no hace falta desplegarlo):

```bash
PREGUNTAS=~/srv/mapo/mapo_core/tests/buscador_modelo/preguntas.jsonl \
CARGA_BASE=0.5 CARGA_PASO=0.5 CARGA_ESCALONES=7 CARGA_MINUTOS=2 \
  bash scripts/carga/correr.sh ~/srv/mapo-estudios/carga-AAAAMMDD
```

- Las personas llegan por escalones: `CARGA_BASE` por segundo, más `CARGA_PASO` en cada uno de
  los `CARGA_ESCALONES`, de `CARGA_MINUTOS` cada uno.
- Gatling corre en un contenedor de Maven (`maven:3.9-eclipse-temurin-21`, tope de 1.5 GB)
  que se crea en la red normal, para bajar Gatling, y se conecta también a `mapo-prod_interna`,
  que no sale a internet, antes de arrancar. Las dependencias quedan en `~/.m2-carga`.
- Cada 5 s anota CPU y memoria de los contenedores de Mapo y la memoria disponible de la VM
  (`recursos.csv`); si quedan menos de `MINIMO_MB` (800), detiene la prueba.
- El informe HTML de Gatling queda en `informe/` de la carpeta de salida.

## Lo que no mide

- Phoenix, LiveView ni Cloudflare: va directo a `mapo_core`, que es donde se gasta.
- El generador corre en la misma máquina que el servidor (usó a lo más 7 % de CPU).
- Con 102 preguntas, después de la primera vuelta casi todo sale del caché: lo que cuenta en
  `zonas` es la cola (p95 y máximo), que es la primera vez de cada pregunta, con OSRM.

## Resultado del 2026-12-10

De 0.5 a 4 personas nuevas por segundo en 15 minutos: 3,090 consultas, ninguna con error.

| Consulta | Cuántas | Mediana | p95 | p99 | Máximo |
|---|---|---|---|---|---|
| interpretar | 1,797 | 7 ms | 14 ms | 46 ms | 227 ms |
| resolver | 1,034 | 24 ms | 175 ms | 393 ms | 795 ms |
| zonas | 259 | 5 ms | 474 ms | 1,150 ms | 2,902 ms |

Picos: OSRM 358 % de CPU y 4.2 GB (sus 5 GB fijos), la base 22 % y 1.7 GB, `mapo_core` 50 %
y 197 MB (un solo proceso de uvicorn). A la VM nunca le quedaron menos de 5.2 GB. Con 4
búsquedas nuevas por segundo, muy por arriba de lo que Mapo recibe, no se encontró el límite:
el primero en sentirlo sería OSRM con zonas candidatas que no están en caché.
