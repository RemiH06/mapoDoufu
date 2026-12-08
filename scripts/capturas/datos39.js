// Sesión 39: /datos, qué datos hay en cada estado y municipio. El país pintado por el censo
// por AGEB, Jalisco por DENUE, Guadalajara por el entorno urbano por manzana, y un clic en
// el plano de Jalisco (debe abrir la ficha de un municipio). Junta errores, leyendas y fichas.
//
//   node datos39.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const PAGINAS = [
  ["pais-censo", "/datos"],
  ["jalisco-denue", "/datos?fuente=denue&lugar=14"],
  ["gdl-entorno", "/datos?fuente=entorno&lugar=14039"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "datos39");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta] of PAGINAS) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e}`));
      await p.goto(BASE + ruta, { timeout: 180000 });
      await conectado(p);
      await p.locator("#ficha").waitFor({ timeout: 60000 }).catch(() => textos.push(`## sin ficha: ${nombre}`));
      await p.locator("#inventario-map .leyenda-acc ul").waitFor({ timeout: 60000 }).catch(() => textos.push(`## sin leyenda: ${nombre}`));
      await quieto(p, 4000);
      textos.push(`## leyenda ${nombre} ${tn} ${modo}\n` + await p.locator("#inventario-map .leyenda-acc").innerText().catch(() => ""));
      if (tn === "escritorio" && modo === "light") textos.push(`## hoja ${nombre}\n` + await p.locator("#hoja").innerText().catch(() => ""));
      await p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
      if (nombre === "jalisco-denue") {
        const plano = await p.locator("#inventario-map").boundingBox();
        await p.mouse.click(plano.x + plano.width * 0.75, plano.y + plano.height * 0.55);
        await p.waitForURL(/lugar=14\d{3}/, { timeout: 15000 }).catch(() => textos.push(`## sin cambio de lugar al tocar el plano ${tn} ${modo}`));
        await p.locator("#ficha").waitFor({ timeout: 60000 }).catch(() => {});
        await quieto(p, 3000);
        textos.push(`## clic ${tn} ${modo}: ${p.url()} / ` + await p.locator("#t-hoja").innerText().catch(() => ""));
        await p.screenshot({ path: path.join(dir, `${nombre}-clic-${tn}-${modo}.png`) });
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
