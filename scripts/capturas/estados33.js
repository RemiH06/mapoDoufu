// Sesión 33: estados que no estaban cargados (municipios, AGEB y censo). /perfil, /mapa
// y /riesgos en Juárez (Chihuahua) y Xalapa (Veracruz, cuya cobertura de municipios no
// es válida y se simplifica al leer); el buscador con DENUE, la accesibilidad y las zonas
// que se parecen fuera de Jalisco y entre estados y metrópolis. Junta los avisos de "no hay" de cada pantalla.
//
//   node estados33.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const CASOS = [
  ["perfil-juarez", "/perfil?zona=mun:08037", "#documentos"],
  ["perfil-xalapa", "/perfil?zona=mun:30087", "#documentos"],
  ["mapa-censo-juarez", "/mapa?zona=mun:08037&censo=pobtot&ver=coropleta", null],
  ["mapa-municipios-veracruz", "/mapa?zona=mun:30087&municipios=1&ver=coloreado", null],
  ["riesgos-juarez", "/riesgos?zona=mun:08037&vista=lista", "#riesgos-resultado"],
  ["accesibilidad-juarez", "/accesibilidad?zona=mun:08037&modo=pie&umbral=15&servicio=centro_salud", "#accesibilidad-resultado"],
  ["accesibilidad-toluca", "/accesibilidad?zona=mun:15106&modo=pie&umbral=10&servicio=parada_frecuente", "#accesibilidad-resultado"],
  ["mapa-servicios-juarez", "/mapa?zona=mun:08037&servicio=supermercado&modo=pie&umbral=15&ver=servicios", null],
  ["similares-jalisco", "/perfil?zona=ent:14&parecidas=todas&margen=cerca", "#similares-resultado"],
  ["similares-zmg", "/perfil?zona=zm:14.1.01&parecidas=todas&margen=cerca", "#similares-resultado"],
  ["similares-juarez", "/perfil?zona=mun:08037&parecidas=todas&margen=cerca", "#similares-resultado"],
  ["buscador-toluca", "/buscador?zona=mun:15106&q=" + encodeURIComponent("dónde poner una papelería en Toluca"), "resolver"],
  ["buscador-juarez", "/buscador?zona=mun:08037&q=" + encodeURIComponent("cuántas farmacias hay en Juárez"), "resolver"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "estados33");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta, espera] of CASOS) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e}`));
      await p.goto(BASE + ruta, { timeout: 120000 });
      await conectado(p);
      if (espera === "resolver") {
        await p.locator("form[phx-submit=resolver] button", { hasText: "Resolver" }).click();
        await quieto(p, 10000);
      } else if (espera) await p.locator(espera).waitFor({ timeout: 120000 }).catch(() => textos.push(`## sin ${espera}: ${nombre}`));
      await quieto(p, 5000);
      const flash = await p.locator("#flash-group").innerText().catch(() => "");
      if (flash.trim()) textos.push(`## aviso ${nombre} ${tn}: ${flash.trim()}`);
      const foto = path.join(dir, `${nombre}-${tn}-${modo}.png`);
      if (nombre.startsWith("similares")) await p.locator("#similares").screenshot({ path: foto }).catch(() => {});
      else await p.screenshot({ path: foto, fullPage: nombre.startsWith("perfil") });
      if (tn === "escritorio" && modo === "light") {
        const faltas = await p.locator("main").innerText().then((t) =>
          t.split("\n").filter((l) => /no hay|sin datos|no tiene|todavía/i.test(l)));
        textos.push(`## ${nombre}: ${faltas.length} renglones de falta\n` + faltas.join("\n"));
      }
      const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
      if (lateral > 0) textos.push(`## scroll lateral ${lateral}px: ${nombre} ${tn} ${modo}`);
      await p.close();
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|sin|scroll|aviso)/.test(t)));
})();
