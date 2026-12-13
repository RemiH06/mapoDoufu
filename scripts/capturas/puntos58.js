// Zonas candidatas con tres puntos por AGEB (sesión 58): la pregunta de
// florerías en Zapopan, el texto de los minutos y la isócrona de una zona.
//   node puntos58.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "puntos58");
  const { browser, estado } = await iniciarSinIds();
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    p.on("pageerror", (e) => console.log("ERROR", tn, String(e)));
    p.on("console", (m) => { if (m.type() === "error") console.log("CONSOLA", tn, m.text(), JSON.stringify(m.location()), p.url()) });
    await p.goto(BASE + "/buscador?q=" + encodeURIComponent("¿Dónde pongo una floristería en Zapopan?"), { timeout: 120000 });
    await conectado(p);
    await p.waitForSelector("[phx-click=ver_zona]", { timeout: 90000 });
    await quieto(p, 5000);
    console.log(tn, modo, await p.locator("section.zonas").innerText());
    await p.locator("[phx-click=ver_zona]").nth(1).click();
    await quieto(p, 8000);
    await p.screenshot({ path: path.join(dir, `zona-${tn}-${modo}.png`) });
    await p.locator("section.zonas > .leyenda").last().scrollIntoViewIfNeeded().catch(() => {});
    await p.screenshot({ path: path.join(dir, `texto-${tn}-${modo}.png`) });
    // "Cuántos cerca" dibuja con la misma capa.
    await p.goto(BASE + "/buscador?que=cuantos_cerca&rubro=floreria&minutos=5&punto=20.6865,-103.43859&zona=mun:14120", { timeout: 120000 });
    await conectado(p);
    await quieto(p, 12000);
    await p.screenshot({ path: path.join(dir, `cerca-${tn}-${modo}.png`) });
    await p.close();
  });
  await browser.close();
  console.log(dir);
})();
