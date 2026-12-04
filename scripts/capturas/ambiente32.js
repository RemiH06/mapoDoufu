// El papel "Clima y ambiente" de /perfil (sesión 32, docs/producto/perfil.md):
// Guadalajara (aire con estaciones), Puerto Vallarta (sin estación, RENAMECA
// con límites) y Cuauhtémoc (Ciudad de México, sin cifras de SINAICA). Revisa que
// no haya desplazamiento lateral.
//
//   node ambiente32.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const ZONAS = [["gdl", "mun:14039"], ["pv", "mun:14067"], ["cdmx", "mun:09015"]];

(async () => {
  const dir = carpeta(process.argv[2] || "ambiente32");
  const { browser, estado } = await iniciarSinIds();
  const errores = [];

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    p.on("pageerror", (e) => errores.push(`${tn} ${modo}: ${e.message}`));
    for (const [nombre, zona] of ZONAS) {
      await p.goto(`${BASE}/perfil?zona=${zona}`, { timeout: 120000 });
      await conectado(p);
      await p.waitForSelector("#doc-ambiente .bitacora", { timeout: 180000 });
      await quieto(p, 1500);
      const lateral = await p.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
      if (lateral > 0) errores.push(`${tn} ${modo} ${nombre}: desplazamiento lateral de ${lateral} px`);
      for (const [parte, sel] of [["clima", "#amb-clima"], ["viento", "#amb-viento"], ["agua", "#amb-agua"]]) {
        await p.locator(sel).scrollIntoViewIfNeeded();
        await quieto(p, 400);
        await p.screenshot({ path: path.join(dir, `${nombre}-${parte}-${tn}-${modo}.png`) });
      }
      if (nombre === "cdmx") {
        await p.locator("#amb-aire").scrollIntoViewIfNeeded();
        await p.screenshot({ path: path.join(dir, `${nombre}-aire-${tn}-${modo}.png`) });
      }
    }
    await p.close();
  });

  await browser.close();
  console.log(errores.length ? "ERRORES:\n" + errores.join("\n") : "sin errores");
})();
