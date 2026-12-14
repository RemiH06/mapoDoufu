defmodule MapoWeb.Cita.Referencias do
  @moduledoc """
  El catálogo cerrado de fuentes que se pueden citar (docs/producto/citar.md). Sin
  `anio`, la referencia sale "s. f."; una liga que no se pudo comprobar va en `nil`.
  """

  @inegi "Instituto Nacional de Estadística y Geografía"

  @referencias %{
    "censo" => %{
      clave: "inegi_censo2020",
      autor: "INEGI",
      autor_largo: @inegi,
      anio: "2021",
      titulo:
        "Censo de Población y Vivienda 2020: principales resultados por AGEB y manzana urbana",
      url: "https://www.inegi.org.mx/programas/ccpv/2020/"
    },
    "marco" => %{
      clave: "inegi_marco",
      autor: "INEGI",
      autor_largo: @inegi,
      titulo: "Marco Geoestadístico, servicio de catálogo y geometrías (wscatgeo v2)",
      url: "https://gaia.inegi.org.mx/wscatgeo/v2"
    },
    "denue" => %{
      clave: "inegi_denue",
      autor: "INEGI",
      autor_largo: @inegi,
      titulo: "Directorio Estadístico Nacional de Unidades Económicas (DENUE), descarga masiva",
      url: "https://www.inegi.org.mx/contenidos/masiva/denue/"
    },
    "eic2025" => %{
      clave: "inegi_eic2025",
      autor: "INEGI",
      autor_largo: @inegi,
      anio: "2026",
      titulo: "Encuesta Intercensal 2025: datos abiertos",
      url:
        "https://www.inegi.org.mx/contenidos/programas/eic/2025/datosabiertos/conjunto_de_datos_eic2025_105_csv.zip"
    },
    "envi" => %{
      clave: "inegi_envi2020",
      autor: "INEGI",
      autor_largo: @inegi,
      titulo: "Encuesta Nacional de Vivienda (ENVI) 2020: datos abiertos",
      url:
        "https://www.inegi.org.mx/contenidos/programas/envi/2020/datosabiertos/conjunto_de_datos_envi_2020_csv.zip"
    },
    "sniiv" => %{
      clave: "sedatu_sniiv",
      autor: "SEDATU",
      autor_largo: "Secretaría de Desarrollo Agrario, Territorial y Urbano",
      titulo:
        "Sistema Nacional de Información e Indicadores de Vivienda (SNIIV): financiamientos para vivienda",
      url: "https://sniiv.sedatu.gob.mx/Reporte/Datos_abiertos"
    },
    "shf" => %{
      clave: "shf_ipv",
      autor: "Sociedad Hipotecaria Federal",
      autor_largo: "Sociedad Hipotecaria Federal",
      titulo: "Índice SHF de Precios de la Vivienda en México (consultado en el SNIIV)",
      url: "https://sniiv.sedatu.gob.mx/api/ShfPriceAPI/"
    },
    "iieg" => %{
      clave: "iieg_oferta",
      autor: "IIEG",
      autor_largo: "Instituto de Información Estadística y Geográfica de Jalisco",
      anio: "2024",
      titulo: "Sector inmobiliario: precios de oferta de vivienda, julio de 2024",
      url: "https://iieg.gob.mx/ns/?page_id=11967"
    },
    "osm" => %{
      clave: "osm",
      autor: "Colaboradores de OpenStreetMap",
      autor_largo: "Colaboradores de OpenStreetMap",
      titulo: "OpenStreetMap (ODbL), ruteado con OSRM",
      url: "https://www.openstreetmap.org/copyright"
    },
    "clues" => %{
      clave: "dgis_clues",
      autor: "DGIS, Secretaría de Salud",
      autor_largo: "Dirección General de Información en Salud, Secretaría de Salud",
      titulo: "Catálogo de Clave Única de Establecimientos de Salud (CLUES)",
      url: "http://www.dgis.salud.gob.mx/contenidos/intercambio/clues_gobmx.html"
    },
    "renameca" => %{
      clave: "conagua_renameca",
      autor: "Conagua",
      autor_largo: "Comisión Nacional del Agua",
      titulo: "Red Nacional de Medición de la Calidad del Agua (RENAMECA)",
      url: nil
    },
    "repda" => %{
      clave: "conagua_repda",
      autor: "Conagua",
      autor_largo: "Comisión Nacional del Agua",
      titulo: "Registro Público de Derechos de Agua (REPDA): permisos de descarga",
      url: "https://datos.conagua.gob.mx/docs/DatosAbiertos/Otorgamiento_de_Concesiones.zip"
    },
    "retc" => %{
      clave: "semarnat_retc",
      autor: "SEMARNAT",
      autor_largo: "Secretaría de Medio Ambiente y Recursos Naturales",
      titulo: "Registro de Emisiones y Transferencia de Contaminantes (RETC)",
      url: "http://sinat.semarnat.gob.mx/retc/retc/RETC_2004-2022.zip"
    },
    "firms" => %{
      clave: "nasa_firms",
      autor: "NASA FIRMS",
      autor_largo: "NASA Fire Information for Resource Management System (LANCE, EOSDIS)",
      titulo: "Focos de calor VIIRS S-NPP 375 m",
      url: "https://firms.modaps.eosdis.nasa.gov/"
    },
    "acuiferos" => %{
      clave: "conagua_acuiferos",
      autor: "Conagua",
      autor_largo: "Comisión Nacional del Agua",
      anio: "2023",
      titulo:
        "Disponibilidad media anual de agua en los acuíferos (DOF del 9 de noviembre de 2023)",
      url:
        "https://datos.conagua.gob.mx/docs/DatosAbiertos/Acuiferos_Disponibilidad_09-11-2023.zip"
    },
    "sequia" => %{
      clave: "smn_sequia",
      autor: "SMN, Conagua",
      autor_largo: "Servicio Meteorológico Nacional, Comisión Nacional del Agua",
      titulo: "Monitor de Sequía de México, municipios con sequía",
      url:
        "https://smn.conagua.gob.mx/es/climatologia/monitor-de-sequia/monitor-de-sequia-en-mexico"
    },
    "anp" => %{
      clave: "conanp_anp",
      autor: "CONANP",
      autor_largo: "Comisión Nacional de Áreas Naturales Protegidas",
      titulo:
        "Áreas naturales protegidas federales de México (copia de CONABIO, CC BY-NC 2.5 MX)",
      url: "http://geoportal.conabio.gob.mx/"
    },
    "uso_suelo" => %{
      clave: "inegi_usv",
      autor: "INEGI",
      autor_largo: @inegi,
      titulo:
        "Uso del suelo y vegetación, escala 1:250 000, series VI y VII (copia de CONABIO, CC BY-NC 2.5 MX)",
      url: "http://geoportal.conabio.gob.mx/"
    },
    "siap" => %{
      clave: "siap_agricola",
      autor: "SIAP, SADER",
      autor_largo: "Servicio de Información Agroalimentaria y Pesquera",
      titulo: "Estadística de la producción agrícola por municipio",
      url: "https://nube.siap.gob.mx/cierreagricola/"
    },
    "defunciones" => %{
      clave: "inegi_edr",
      autor: "INEGI",
      autor_largo: @inegi,
      titulo: "Estadísticas de defunciones registradas",
      url: "https://www.inegi.org.mx/programas/edr/"
    },
    # Las de `/perfil` y `/buscador` (sesión 32).
    "rezago" => %{
      clave: "coneval_grs_ageb2020",
      autor: "CONEVAL",
      autor_largo: "Consejo Nacional de Evaluación de la Política de Desarrollo Social",
      titulo: "Grado de Rezago Social por AGEB urbana 2020",
      url: "https://www.coneval.org.mx/Medicion/IRS/Paginas/Rezago_social_AGEB_2020.aspx"
    },
    # La liga es la del archivo que se bajó (scripts/crudos-ambientales.tsv).
    "imu" => %{
      clave: "conapo_imu",
      autor: "CONAPO",
      autor_largo: "Consejo Nacional de Población",
      titulo: "Índice de marginación urbana 2020",
      url:
        "https://conapo.segob.gob.mx/work/models/CONAPO/Datos_Abiertos/Marginacion/IMU_2020.zip"
    },
    "enigh" => %{
      clave: "inegi_enigh2024",
      autor: "INEGI",
      autor_largo: @inegi,
      titulo:
        "Encuesta Nacional de Ingresos y Gastos de los Hogares (ENIGH) 2024: concentrado de hogares",
      url: "https://www.inegi.org.mx/programas/enigh/nc/2024/"
    },
    "enoe" => %{
      clave: "inegi_enoe",
      autor: "INEGI",
      autor_largo: @inegi,
      titulo: "Encuesta Nacional de Ocupación y Empleo (ENOE), microdatos",
      url: "https://www.inegi.org.mx/programas/enoe/15ymas/"
    },
    "sesnsp" => %{
      clave: "sesnsp_idm",
      autor: "SESNSP",
      autor_largo: "Secretariado Ejecutivo del Sistema Nacional de Seguridad Pública",
      titulo: "Incidencia delictiva del fuero común, municipal",
      url: "https://www.gob.mx/sesnsp/acciones-y-programas/datos-abiertos-de-incidencia-delictiva"
    },
    "imss" => %{
      clave: "imss_asegurados",
      autor: "IMSS",
      autor_largo: "Instituto Mexicano del Seguro Social",
      titulo: "Datos abiertos: asegurados y puestos de trabajo",
      url: "http://datos.imss.gob.mx/"
    },
    "efipem" => %{
      clave: "inegi_efipem",
      autor: "INEGI",
      autor_largo: @inegi,
      titulo: "Finanzas Públicas Estatales y Municipales (EFIPEM)",
      url: "https://www.inegi.org.mx/programas/finanzas/"
    },
    "cngmd" => %{
      clave: "inegi_cngmd2025",
      autor: "INEGI",
      autor_largo: @inegi,
      titulo:
        "Censo Nacional de Gobiernos Municipales y Demarcaciones Territoriales de la Ciudad de México 2025",
      url: "https://www.inegi.org.mx/programas/cngmd/2025/"
    },
    "censos_economicos" => %{
      clave: "inegi_ce2024",
      autor: "INEGI",
      autor_largo: @inegi,
      titulo: "Censos Económicos 2024",
      url: "https://www.inegi.org.mx/programas/ce/2024/"
    },
    # Las de los listados de `/buscador` (sesión 60).
    "inegi_climas" => %{
      clave: "inegi_climas",
      autor: "INEGI",
      autor_largo: @inegi,
      titulo: "Climas 1902-2011, escala 1:1 000 000: lluvia y temperatura",
      url: nil
    },
    "sep" => %{
      clave: "sep_cct",
      autor: "SEP",
      autor_largo: "Secretaría de Educación Pública",
      titulo: "Catálogo de Centros de Trabajo",
      url: "https://www.datos.gob.mx/dataset/catalogo_centros_trabajo_sep"
    },
    # Cada GTFS tiene su productor y su cita (`gtfs/2`, en /mapa); aquí va el conjunto.
    "gtfs" => %{
      clave: "gtfs",
      autor: "Productores de cada GTFS",
      titulo:
        "GTFS de transporte público cargados en Mapo, con su productor en el acetato Transporte",
      autor_largo: "Productores de cada GTFS",
      url: nil
    }
  }

  def todas, do: @referencias
end
