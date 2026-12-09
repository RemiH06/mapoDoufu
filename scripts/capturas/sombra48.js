// Sesión 48: la sombra sin selector de hora. Sin 3D, la temporada y la barra salen con la
// sombra puesta y se detienen en 9, 12 y 15 h; con 3D, la barra va de la salida a la puesta y
// cambiar de temporada entre marcas cambia el mes de la sombra. Sin cuenta.
//
//   node sombra48.js <corrida>
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, porCadaVista, carpeta } = require("./comun");

const ARGS = ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"];

(async () => {
  const dir = carpeta(process.argv[2] || "sombra48");
  const browser = await chromium.launch({ args: ARGS });
  const textos = [];
  const anota = (t) => textos.push(t);
  await porCadaVista(browser, undefined, async (ctx, tn, modo) => {
    const v = `${tn}-${modo}`;
    const p = await ctx.newPage();
    p.on("pageerror", (e) => anota(`## error ${v}: ${e}`));
    p.on("console", (m) => { if (m.type() === "error") anota(`## consola ${v}: ${m.text()}`) });
    await p.goto(BASE + "/mapa?zona=mun:14039&calle=sombra_total_dic_09&ver=calle", { timeout: 180000 });
    await conectado(p);
    await quieto(p, 5000);
    const barra = p.locator("#calle_sol_minuto");
    const rango = async () => barra.evaluate((r) => `${r.min} a ${r.max} cada ${r.step}`).catch(() => "sin barra");
    anota(`## sin 3D ${v}: selector de hora ${await p.locator('#calle_capa_form select[name$="[hora]"]').count()} · barra ${await rango()} · recorrer ${await p.locator("[data-recorrer]").count()}`);
    await p.screenshot({ path: path.join(dir, `sin3d-${v}.png`) });
    await p.locator("#calle_sol_form label", { hasText: "Verano" }).click();
    await quieto(p, Number(process.env.ESPERA || 3000));
    await barra.fill("900");
    await quieto(p, 5000);
    anota(`## verano 15 h sin 3D ${v}: ${p.url()} · ${await p.locator("[data-reloj]").innerText()}`);
    await p.screenshot({ path: path.join(dir, `sin3d-jun15-${v}.png`) });

    await p.getByRole("button", { name: "Edificios en 3D" }).click();
    await quieto(p, 10000);
    anota(`## con 3D ${v}: barra ${await rango()} · recorrer ${await p.locator("[data-recorrer]").count()}`);
    await barra.fill("750");
    await quieto(p, 4000);
    await p.locator("#calle_sol_form label", { hasText: "Invierno" }).click();
    await quieto(p, 6000);
    anota(`## invierno entre marcas ${v}: ${p.url()} · escala ${await p.locator(".maplibregl-ctrl-scale").innerText().catch(() => "?")}`);
    await p.screenshot({ path: path.join(dir, `con3d-invierno-${v}.png`) });
    const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
    if (lateral > 0) anota(`## scroll lateral ${lateral}px ${v}`);
    await p.close();
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|consola|scroll)/.test(t)));
})();
