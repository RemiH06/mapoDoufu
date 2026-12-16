// Sesión 62: "ver cuáles" en la cinta de "Calle a pie", sin cuenta: la lista abre y cierra.
//
//   node cuales62.js <corrida>
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "cuales62");
  const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  await porCadaVista(browser, undefined, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    p.on("pageerror", (e) => console.log("ERROR", e.message));
    await p.goto(`${BASE}/mapa?zona=mun:14039&ver=calle`, { timeout: 180000 });
    await conectado(p);
    await quieto(p, 3000);
    const t0 = Date.now();
    await p.locator("#calle-cuales").click();
    await p.locator("#calle-medidas strong").first().waitFor({ timeout: 20000 });
    console.log(tn, modo, Date.now() - t0, "ms:", await p.locator("#calle-medidas").innerText());
    await p.screenshot({ path: path.join(dir, `${tn}-${modo}.png`) });
    await p.locator("#calle-cuales").click();
    await p.locator("#calle-medidas").waitFor({ state: "hidden" });
    await p.close();
  });
  await browser.close();
})();
