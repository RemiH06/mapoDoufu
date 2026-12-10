// Sesión 53: la noche con el alumbrado del censo. Prende el 3D en Guadalajara, acerca, pasa a
// "Noche" y junta la leyenda, errores y las peticiones a alumbrado.pmtiles; luego vuelve al día y
// abre el enlace con noche=1. Sin cuenta.
//
//   MAPO_URL=... [ACERCAR=600] [ZONA=mun:14039] node noche53.js <corrida>
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, porCadaVista, carpeta } = require("./comun");

const ARGS = ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"];

(async () => {
  const dir = carpeta(process.argv[2] || "noche53");
  const browser = await chromium.launch({ args: ARGS });
  const textos = [];
  const anota = (t) => textos.push(t);
  const zona = process.env.ZONA || "mun:14039";
  await porCadaVista(browser, undefined, async (ctx, tn, modo) => {
    const v = `${tn}-${modo}`;
    const p = await ctx.newPage();
    const mosaicos = new Map();
    p.on("pageerror", (e) => anota(`## error ${v}: ${e}`));
    p.on("console", (m) => { if (m.type() === "error") anota(`## consola ${v}: ${m.text()}`) });
    p.on("response", (r) => {
      if (r.url().includes("alumbrado.pmtiles")) mosaicos.set(r.status(), (mosaicos.get(r.status()) || 0) + 1);
    });
    await p.goto(BASE + "/mapa?zona=" + zona + "&ver=calle", { timeout: 180000 });
    await conectado(p);
    await quieto(p, 5000);
    await p.getByRole("button", { name: "Edificios en 3D" }).click();
    await quieto(p, 12000);
    const caja = await p.locator(".maplibregl-canvas").boundingBox();
    await p.mouse.move(caja.x + caja.width / 2, caja.y + caja.height / 2);
    await p.mouse.wheel(0, -Number(process.env.ACERCAR || 600));
    await quieto(p, 8000);
    await p.getByRole("button", { name: "Noche" }).click();
    await quieto(p, 12000);
    anota(`## ${v}: alumbrado.pmtiles ${JSON.stringify(Object.fromEntries(mosaicos))} · url ${p.url().split("?")[1]}` +
      ` · barra apagada ${await p.locator("#calle_sol_minuto").isDisabled()}`);
    await p.screenshot({ path: path.join(dir, `noche-${v}.png`) });
    anota(`## cinta ${v}\n${await p.locator("#cinta-calle").first().innerText().catch(() => "(sin cinta)")}`);
    await p.getByRole("button", { name: "Volver al día" }).click();
    await quieto(p, 6000);
    await p.screenshot({ path: path.join(dir, `dia-${v}.png`) });
    await p.goto(BASE + "/mapa?zona=" + zona + "&ver=calle&edificios=1&noche=1", { timeout: 180000 });
    await conectado(p);
    await quieto(p, 15000);
    await p.screenshot({ path: path.join(dir, `enlace-${v}.png`) });
    await p.close();
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|consola)/.test(t)), textos.filter((t) => /pmtiles/.test(t)));
})();
