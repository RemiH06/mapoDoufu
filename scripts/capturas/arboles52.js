// Sesión 52: árboles en 3D que tapan el sol. Prende el 3D en Guadalajara, acerca al zoom 16 y
// junta la medida de la sombra (cuántos edificios y manchas de copa), la leyenda, errores y las
// peticiones a arboles.pmtiles. Sin cuenta.
//
//   MAPO_URL=... [ACERCAR=1500] [SIN_ACETATO=1] [ZONA=mun:19039] node arboles52.js <corrida>
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, porCadaVista, carpeta } = require("./comun");

const ARGS = ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"];

(async () => {
  const dir = carpeta(process.argv[2] || "arboles52");
  const browser = await chromium.launch({ args: ARGS });
  const textos = [];
  const anota = (t) => textos.push(t);
  await porCadaVista(browser, undefined, async (ctx, tn, modo) => {
    const v = `${tn}-${modo}`;
    const p = await ctx.newPage();
    const mosaicos = new Map();
    p.on("pageerror", (e) => anota(`## error ${v}: ${e}`));
    p.on("console", (m) => { if (m.type() === "error") anota(`## consola ${v}: ${m.text()}`) });
    p.on("response", (r) => {
      if (r.url().includes("arboles.pmtiles")) mosaicos.set(r.status(), (mosaicos.get(r.status()) || 0) + 1);
    });
    await p.goto(BASE + "/mapa?zona=" + (process.env.ZONA || "mun:14039") + "&ver=calle" + (process.env.SIN_ACETATO ? "" : "&calle=sombra_total_dic_09"), { timeout: 180000 });
    await conectado(p);
    await quieto(p, 5000);
    await p.getByRole("button", { name: "Edificios en 3D" }).click();
    await quieto(p, 15000);
    const caja = await p.locator(".maplibregl-canvas").boundingBox();
    await p.mouse.move(caja.x + caja.width / 2, caja.y + caja.height / 2);
    await p.mouse.wheel(0, -Number(process.env.ACERCAR || 600));
    await quieto(p, 12000);
    const medida = await p.evaluate(() => performance.getEntriesByName("mapo:sombra").map((e) => e.detail));
    anota(`## ${v}: escala ${await p.locator(".maplibregl-ctrl-scale").innerText().catch(() => "?")} · ` +
      `arboles.pmtiles ${JSON.stringify(Object.fromEntries(mosaicos))} · sombra ${JSON.stringify(medida.at(-1))}`);
    await p.screenshot({ path: path.join(dir, `dic09-${v}.png`) });
    await p.locator("#calle_sol_form label", { hasText: "Verano" }).click();
    await quieto(p, 3000);
    await p.locator("#calle_sol_minuto").fill("1020");
    await quieto(p, 6000);
    await p.screenshot({ path: path.join(dir, `jun17-${v}.png`) });
    const cinta = await p.locator("#cinta-calle").first().innerText().catch(() => "(sin cinta)");
    anota(`## cinta ${v}\n${cinta}`);
    await p.close();
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|consola)/.test(t)), textos.filter((t) => /pmtiles/.test(t)));
})();
