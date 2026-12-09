// Sesión 46: la luz del sol y la sombra ilustrativa de los edificios en 3D. Prende los edificios
// con su botón en el centro de Guadalajara y en Cuauhtémoc, se acerca un paso y captura
// diciembre a las 9 h (la de omisión) y junio a las 12 h, cambiada con el selector. Junta los
// errores, las leyendas, el enlace y las tareas largas (más de 50 ms) del hilo principal.
//
//   node sombra46.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const MAPA = [
  ["gdl", "/mapa?zona=mun:14039&ver=calle"],
  ["cuauhtemoc", "/mapa?zona=mun:09015&ver=calle"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "sombra46");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta] of MAPA) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e}`));
      await p.addInitScript(() => {
        window.__largas = [];
        new PerformanceObserver((l) => l.getEntries().forEach((e) => window.__largas.push(Math.round(e.duration))))
          .observe({ type: "longtask", buffered: true });
      });
      await p.goto(BASE + ruta, { timeout: 180000 });
      await conectado(p);
      await quieto(p, 4000);
      if (await p.locator("#calle_sol_form").count()) textos.push(`## selector sin 3D: ${nombre}`);
      await p.getByRole("button", { name: "Edificios en 3D" }).click();
      await p.locator("#calle_sol_form").waitFor({ timeout: 60000 }).catch(() => textos.push(`## sin selector: ${nombre}`));
      await quieto(p, 6000);
      const plano = await p.locator("#mapa-tecnico").boundingBox();
      await p.mouse.move(plano.x + plano.width * 0.6, plano.y + plano.height * 0.5);
      await p.mouse.wheel(0, -300);
      await quieto(p, 12000);
      await p.evaluate(() => { window.__largas = [] });
      await p.screenshot({ path: path.join(dir, `${nombre}-dic09-${tn}-${modo}.png`) });
      textos.push(`## leyenda ${nombre} ${tn} ${modo}\n` + await p.locator("#cinta-calle").innerText().catch(() => ""));
      await p.locator("#calle_sol_form select").selectOption("jun_12");
      await quieto(p, 4000);
      await p.screenshot({ path: path.join(dir, `${nombre}-jun12-${tn}-${modo}.png`) });
      await p.locator("#calle_sol_form select").selectOption("dic_15");
      await quieto(p, 4000);
      await p.screenshot({ path: path.join(dir, `${nombre}-dic15-${tn}-${modo}.png`) });
      textos.push(`## enlace ${nombre} ${tn} ${modo}: ${p.url()}`);
      textos.push(`## tareas largas al cambiar la hora ${nombre} ${tn} ${modo}: ${JSON.stringify(await p.evaluate(() => window.__largas))}`);
      // Mover el plano: recalcula al quedar quieto.
      await p.evaluate(() => { window.__largas = [] });
      await p.mouse.move(plano.x + plano.width * 0.6, plano.y + plano.height * 0.5);
      await p.mouse.down();
      await p.mouse.move(plano.x + plano.width * 0.3, plano.y + plano.height * 0.4, { steps: 10 });
      await p.mouse.up();
      await quieto(p, 8000);
      textos.push(`## tareas largas al mover ${nombre} ${tn} ${modo}: ${JSON.stringify(await p.evaluate(() => window.__largas))}`);
      textos.push(`## cálculo ${nombre} ${tn} ${modo}: ${JSON.stringify(await p.evaluate(() =>
        performance.getEntriesByName("mapo:sombra").map((m) => ({ms: Math.round(m.duration), ...m.detail}))))}`);
      await p.screenshot({ path: path.join(dir, `${nombre}-movido-${tn}-${modo}.png`) });
      const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
      if (lateral > 0) textos.push(`## scroll lateral ${lateral}px: ${nombre} ${tn} ${modo}`);
      await p.close();
    }
    // El enlace con la hora la trae puesta.
    const p = await ctx.newPage();
    p.on("pageerror", (e) => textos.push(`## error enlace ${tn} ${modo}: ${e}`));
    await p.goto(BASE + "/mapa?zona=mun:14039&ver=calle&edificios=1&sol=jun_15", { timeout: 180000 });
    await conectado(p);
    await quieto(p, 4000);
    textos.push(`## hora desde el enlace ${tn} ${modo}: ` + await p.locator("#calle_sol_form select").inputValue().catch(() => "sin selector"));
    await p.close();
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|sin|selector|scroll|cálculo|hora)/.test(t)));
})();
