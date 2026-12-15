// Las zonas parecidas de /perfil llevan a /mapa, una o todas juntas (sesión 59e).
//   node similares59e.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "similares59e");
  const { browser, estado } = await iniciarSinIds();
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const di = (...x) => console.log(tn, modo, ...x);
    p.on("pageerror", (e) => di("ERROR", String(e)));
    p.on("console", (m) => { if (m.type() === "error") di("CONSOLA", m.text(), JSON.stringify(m.location())); });
    await p.goto(BASE + "/perfil?zona=mun:14120", { timeout: 120000 });
    await conectado(p);
    await p.locator("#similares").scrollIntoViewIfNeeded();
    if (!(await p.locator("#similares-resultado").count())) await p.locator("#similares-form button").first().click().catch(() => {});
    await p.waitForSelector("#similares-resultado", { timeout: 90000 });
    await p.locator("#similares-resultado").scrollIntoViewIfNeeded();
    await quieto(p, 800);
    await p.screenshot({ path: path.join(dir, `1-perfil-${tn}-${modo}.png`) });
    di("de una:", await p.locator("#similares-resultado a:has-text('Ver en el mapa')").first().getAttribute("href"));
    di("ancho de más:", await p.evaluate(() => document.documentElement.scrollWidth - innerWidth));
    await p.locator("#similares-al-mapa").click();
    await p.waitForSelector("#mapa-tecnico", { timeout: 60000 });
    await quieto(p, 5000);
    di("juntas:", p.url());
    await p.screenshot({ path: path.join(dir, `2-mapa-${tn}-${modo}.png`) });
    await p.close();
  });
  await browser.close();
  console.log(dir);
})();
