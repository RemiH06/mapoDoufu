// Los Censos Económicos debajo del conteo de DENUE en /buscador (sesión 32,
// docs/producto/buscador.md): farmacias en Guadalajara. Revisa que no haya
// desplazamiento lateral.
//
//   node economia32.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const BUSCADOR = "/buscador?q=" + encodeURIComponent("¿Cuántas farmacias hay en Guadalajara?");

(async () => {
  const dir = carpeta(process.argv[2] || "economia32");
  const { browser, estado } = await iniciarSinIds();
  const errores = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    p.on("pageerror", (e) => errores.push(`${tn} ${modo}: ${e.message}`));
    await p.goto(BASE + BUSCADOR, { timeout: 120000 });
    await conectado(p);
    await p.waitForSelector(".economia-sector", { timeout: 180000 });
    await quieto(p, 1500);
    const ver = p.getByRole("button", { name: "Ver todo" });
    if (await ver.isVisible().catch(() => false)) await ver.click();
    await p.locator(".economia-sector").scrollIntoViewIfNeeded();
    await quieto(p, 500);
    const lateral = await p.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
    if (lateral > 0) errores.push(`${tn} ${modo}: desplazamiento lateral de ${lateral} px`);
    await p.screenshot({ path: path.join(dir, `economia-${tn}-${modo}.png`) });
    await p.close();
  });
  await browser.close();
  console.log(errores.length ? "ERRORES:\n" + errores.join("\n") : "sin errores");
})();
