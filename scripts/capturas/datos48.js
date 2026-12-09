// Sesión 48: /datos con tres formas (el lugar, la tabla de fuentes y la de capas), el filtro
// por tema y una fuente abierta con sus botones. Junta errores, scroll lateral y textos.
//
//   node datos48.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const PAGINAS = [
  ["lugar-gdl", "/datos?fuente=denue&lugar=14039", "#ficha"],
  ["tema-agua", "/datos?fuente=repda&lugar=14&tema=Agua", "#ficha"],
  ["fuentes-jalisco", "/datos?fuente=clues&lugar=14&ver=fuentes", "#tabla-fuentes"],
  ["capas-gdl", "/datos?fuente=censo_ageb&lugar=14039&ver=capas", "#tabla-capas"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "datos48");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta, espera] of PAGINAS) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e}`));
      await p.goto(BASE + ruta, { timeout: 180000 });
      await conectado(p);
      await p.locator(espera).waitFor({ timeout: 60000 }).catch(() => textos.push(`## sin ${espera}: ${nombre} ${tn} ${modo}`));
      if (nombre === "lugar-gdl") {
        await p.locator("#fuente-denue > details > summary").click().catch(() => textos.push(`## sin fuente denue ${tn}`));
      }
      await quieto(p, 3000);
      if (tn === "escritorio" && modo === "light") textos.push(`## hoja ${nombre}\n` + await p.locator("#hoja").innerText().catch(() => ""));
      await p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
      // La hoja recorrida: lo de abajo de la primera pantalla.
      await p.locator(".riesgos-cuerpo").evaluate((e) => e.scrollBy(0, 700)).catch(() => {});
      await quieto(p, 800);
      await p.screenshot({ path: path.join(dir, `${nombre}-abajo-${tn}-${modo}.png`) });
      const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
      if (lateral > 0) textos.push(`## scroll lateral ${lateral}px: ${nombre} ${tn} ${modo}`);
      await p.close();
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|sin|scroll|aviso)/.test(t)));
})();
