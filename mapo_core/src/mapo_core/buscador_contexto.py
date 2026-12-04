"""Lo que acompaña al conteo de DENUE en el buscador (docs/producto/buscador.md): el empleo
formal del IMSS y el tamaño del sector SCIAN en los Censos Económicos 2024. Los dos son del
sector entero del rubro, no del rubro: el IMSS no usa SCIAN y los Censos Económicos se
cargan por sector. Así se dice en pantalla."""

from mapo_core import censos_economicos, imss_asegurados, rubros


async def del_rubro(pool, cve_ent: str, muns: list[str], rubro: str | None, sector: str | None) -> dict:
    salida = {}
    if grupos := rubros.grupos_imss(rubro=rubro, sector=sector):
        salida["empleo_formal"] = await imss_asegurados.empleo_por_grupos(pool, cve_ent, muns, grupos)
    if sectores := rubros.sectores_scian(rubro=rubro, sector=sector):
        salida["economia"] = await censos_economicos.por_sectores(pool, cve_ent, muns, sectores)
    return salida
