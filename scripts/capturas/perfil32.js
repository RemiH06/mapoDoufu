// Sesión 32: en /perfil, la movilidad de la Intercensal (hoja de ruta) y catastro, predial
// y protección civil del CNGMD (cuenta pública), de un municipio y de varios.
//
//   node perfil32.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const CASOS = [
  ["gdl", "zona=mun:14039"],
  ["varios", "zona=mun:14039,14120,14098"],
  ["nicolas-romero", "zona=mun:15060"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "perfil32");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, query] of CASOS) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e}`));
      await p.goto(`${BASE}/perfil?${query}`);
      await conectado(p);
      await p.locator("#documentos").waitFor({ timeout: 120000 }).catch(() => textos.push(`## sin documentos: ${nombre}`));
      await quieto(p, 2500);
      for (const doc of ["#doc-servicios", "#doc-hacienda"]) {
        const d = p.locator(doc);
        if (!(await d.count())) { textos.push(`## sin ${doc}: ${nombre}`); continue; }
        await d.scrollIntoViewIfNeeded();
        await d.screenshot({ path: path.join(dir, `${nombre}-${doc.slice(5)}-${tn}-${modo}.png`) });
        if (tn === "escritorio" && modo === "light") textos.push(`## ${nombre} ${doc}\n` + (await d.innerText()));
      }
      const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
      if (lateral > 0) textos.push(`## scroll lateral ${lateral}px: ${nombre} ${tn} ${modo}`);
      await p.close();
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|sin|scroll)/.test(t)));
})();
