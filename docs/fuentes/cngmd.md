# Censo Nacional de Gobiernos Municipales 2025 (INEGI)

Lo que cada municipio declara de su propio gobierno en 2024. De sus 130 tablas, Mapo carga
los instrumentos de planeación territorial y, desde la sesión 32, cifras de catastro y
predial, protección civil, agua potable, drenaje y basura. En `/perfil`, al pie del papel "Hacienda municipal".

- **Dónde:** datos abiertos por tema; la tabla de instrumentos de planeación es
  `https://www.inegi.org.mx/contenidos/programas/cngmd/2025/datosabiertos/conjunto_de_datos_ins_plan_ord_jur_cngmd2025_csv.zip`
  (módulo 2, sección XIV, pregunta 10). Los nombres salen de la API de descarga masiva de
  INEGI (`idBiinegi=3430`), como en los Censos Económicos.
- **Carga:** `python -m mapo_core.cli cngmd conjunto_de_datos_ins_plan_ord_jur_cngmd2025_csv.zip`
  (`mapo_core/cngmd.py`), a `fuente_cngmd_planeacion`: 17 tipos de instrumento por
  municipio (catálogo `instmun_a`), si existió, si se publicó y la vigencia, que cada
  municipio escribe a mano ("2045", "INDEFINIDA", "NO APLICA").
- **Respuestas tal cual:** sí, no, no se sabe, no aplica, sin elementos para responder,
  información no disponible. "No se sabe" nunca se vuelve "no".
- **En el perfil:** plan de desarrollo urbano, atlas de riesgos, programa de movilidad,
  ordenamiento ecológico y territorial y acción climática siempre; los demás, solo los que
  existían.

## Cifras

2,465 municipios y demarcaciones, 41,905 renglones. Con plan o programa de desarrollo
urbano del municipio: 942 (12 no saben); atlas de riesgos: 570 (31 no saben); programa de
movilidad: 167; acción climática: 94.

Sin comprobar todavía contra una cifra publicada (los tabulados del CNGMD 2025 traen
estos conteos por estado): pendiente abajo. Lo que sí se revisó es que el perfil de
Guadalajara y Autlán muestre lo mismo que la tabla cruda.

## Catastro, predial y protección civil (sesión 32)

```bash
python -m mapo_core.cli cngmd /crudos/municipales/cngmd2025
```

Con una carpeta, `cli cngmd` lee de sus zips (`cngmd.GOBIERNO`) y reemplaza
`fuente_cngmd_gobierno`, una fila por municipio y variable: la cifra en `valor` o, si no
hay, la respuesta en `respuesta`. Si en la carpeta está también el zip de planeación, lo
carga igual. Crudos en `~/srv/mapo-crudos/municipales/cngmd2025/` de Pixilate, con
`MANIFIESTO.tsv` y la lista de los 130 zips (`lista_datos_abiertos.json`, de la API de
descarga masiva con `tipodocto=12`).

| Variable | Tabla y columna | Qué es |
|---|---|---|
| `predios_padron` | m2s13p26 `totalca1` | predios inscritos en el padrón catastral o fiscal |
| `actualizacion_masiva` | m2s13p30 `rensnn1` | si hizo actualización masiva del padrón |
| `predios_actualizados_pct` | m2s13p32 `totalpo1` | % de predios actualizados en el año |
| `predial_cobra` | m2s13p53 `autorimp_a` | quién cobró el predial: el municipio, el estado o nadie |
| `predial_programado`, `predial_recaudado`, `predial_recaudacion_pct` | m2s13p55 | ley de ingresos, cobrado y % que declara |
| `valor_catastral_pct` | m2s13p64 `totalpo1` | valor catastral como % del comercial, promedio |
| `pc_personal`, `pc_personal_mujeres` | m4s9p2 | personal de la Unidad Municipal de Protección Civil |
| `pc_eventos` | m4s13p1 `totalca1` | eventos atendidos por algún fenómeno perturbador |
| `agua_cobertura_pct`, `agua_prestadores` | servagua `pobl_prc`, `tot_pres` | % de población con agua de la red; cuántos prestadores |
| `basura_cobertura_pct`, `basura_ton_dia`, `basura_vehiculos` | servicio (rec_rsu) `porc_pbl`, `basu_ton`, `vehi_tot` | % con recolección; toneladas diarias recolectadas; vehículos |

Y de tablas con varias filas por municipio, sumadas o contadas (`cngmd.AGREGADOS`); un
municipio que no aparece en la tabla no tiene fila, porque no reportar ninguna planta no
es decir cero:

| Variable | Tabla | Qué es |
|---|---|---|
| `tomas_servicio_medido`, `tomas_cuota_fija` | servmedi, cuotafij | tomas cobradas por medidor o por cuota fija, todos los tipos |
| `plantas_tratamiento_operando`, `tratamiento_ls` | plnttrat (`tra_oper` = 1) | plantas de aguas residuales en operación y su caudal tratado (l/s; el diccionario dice "potabilizado", copiado de la tabla de potabilizadoras) |
| `descargas_sin_tratar`, `descargas_sin_tratar_ls` | aguaresd | puntos de descarga de drenaje sin tratamiento y su caudal |
| `sitios_disposicion_final` | sdfn | rellenos y tiraderos reportados |

Estatus en lugar de cifra (readme de los datos abiertos): `NA` no aplica, `NSS` sin
elementos para responder, `ND` información no disponible, `NP` no publicable. El predial
trae además `NS` (155 municipios), que el readme no lista: se toma como "no se sabe", el
código 9 de los catálogos. Nunca se vuelven cero; un texto que no es cifra ni estatus
detiene la carga.

**Validación (2026-12-02), contra los tabulados (`tabulados/` en los crudos):**

- Predios en el padrón: 41,824,573 de 1,824 municipios, idéntico al cuadro 2.13.14.
  Guadalajara 485,584; Zapopan 539,128.
- Personal de protección civil: 27,579 contra 27,484 del cuadro 7. La diferencia, 95, es
  exactamente Azcapotzalco (41) y Milpa Alta (51), que el tabulado marca `ND` y los datos
  abiertos traen, y 25004 (3), en blanco en el tabulado.
- Valor catastral contra comercial, % de recaudación: Guadalajara 77 % y 100 %, Zapopan
  74 % y 92 %, Acatlán de Juárez 40 % y 56 %, iguales a los cuadros 2.13.31 y 2.13.27.
- **El predial esperado trae errores de captura:** Santiago, N.L., declara 28,939 millones
  (cobró 186) y Nicolás Romero 11,084 (cobró 106, y dice 96 % de recaudación). En 156
  municipios lo cobrado entre lo esperado no cuadra con su propio porcentaje. Por eso no se
  suma entre municipios y el perfil avisa cuando no cuadra (`cngmd.predial_no_cuadra`).

- Agua y basura (2026-12-02), contra `tabulados/cngmd2025_agua_saneam.xlsx`: 2,353
  plantas de tratamiento en operación (cuadro 38) y 6,079 puntos de descarga sin tratar
  (cuadro 43), idénticos. Basura recolectada: 114,185 toneladas diarias de 1,940
  municipios; Guadalajara 1,278.8. Guadalajara: 98 % con agua de la red, 929,594 tomas
  con medidor y 190,408 de cuota fija, 8 plantas (159 l/s), 13 descargas sin tratar.

## Pendiente

- Comparar los conteos por instrumento contra los tabulados del CNGMD 2025 (cuadros de
  `cngmd2025_gest_terr.xlsx`, ya bajado).
