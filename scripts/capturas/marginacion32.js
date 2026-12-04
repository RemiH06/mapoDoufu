// Rezago social y marginación urbana en la cédula de /perfil (sesión 32,
// docs/producto/perfil.md): Guadalajara. Revisa que no haya desplazamiento lateral.
//
//   node marginacion32.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "marginacion32");
  const { browser, estado } = await iniciarSinIds();
  const errores = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    p.on("pageerror", (e) => errores.push(`${tn} ${modo}: ${e.message}`));
    await p.goto(`${BASE}/perfil?zona=mun:14039`, { timeout: 120000 });
    await conectado(p);
    await p.waitForSelector("#t-marginacion", { timeout: 180000, state: "attached" });
    await quieto(p, 1500);
    await p.locator("#t-rezago").scrollIntoViewIfNeeded();
    await quieto(p, 400);
    const lateral = await p.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
    if (lateral > 0) errores.push(`${tn} ${modo}: desplazamiento lateral de ${lateral} px`);
    await p.screenshot({ path: path.join(dir, `marginacion-${tn}-${modo}.png`) });
    await p.close();
  });
  await browser.close();
  console.log(errores.length ? "ERRORES:\n" + errores.join("\n") : "sin errores");
})();
