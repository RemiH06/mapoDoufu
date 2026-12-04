// El contexto de demanda en la cinta de "Transporte público" de /mapa (sesión 32,
// docs/producto/transporte.md): la ZMG. Revisa que no haya desplazamiento lateral.
//
//   node demanda32.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "demanda32");
  const { browser, estado } = await iniciarSinIds();
  const errores = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    p.on("pageerror", (e) => errores.push(`${tn} ${modo}: ${e.message}`));
    await p.goto(`${BASE}/mapa?zona=zm:14.1.01&transporte=1&ver=transporte`, { timeout: 120000 });
    await conectado(p);
    await p.waitForSelector("#transporte-demanda", { timeout: 180000 });
    await quieto(p, 2500);
    await p.locator("#transporte-demanda").scrollIntoViewIfNeeded();
    await quieto(p, 500);
    const lateral = await p.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
    if (lateral > 0) errores.push(`${tn} ${modo}: desplazamiento lateral de ${lateral} px`);
    await p.screenshot({ path: path.join(dir, `demanda-${tn}-${modo}.png`) });
    await p.close();
  });
  await browser.close();
  console.log(errores.length ? "ERRORES:\n" + errores.join("\n") : "sin errores");
})();
