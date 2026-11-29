// Sesión 29i: /logistica con flota mixta, dos depósitos, horario y tipos en una
// parada, una entrega lejos (cuotas y casetas) y la zona de reparto.
//
//   node logistica29i.js <corrida> [paradas|zona]
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const MAPA = "#logistica-map";
const GDL = [
  [-103.42, 20.72], // depósito 1, Zapopan
  [-103.35, 20.67],
  [-103.3, 20.65],
  [-103.38, 20.6],
  [-103.45, 20.68],
  [-103.33, 20.72],
];
const COLIMA = [-103.725, 19.243];

const planoListo = (p) =>
  p.waitForFunction((s) => { const m = document.querySelector(s)?.planoMapo; return m && m.loaded(); }, MAPA, { timeout: 120000 });

async function clicEn(p, lonlat, tactil) {
  const punto = await p.evaluate(([s, c]) => {
    const m = document.querySelector(s).planoMapo;
    const r = m.getContainer().getBoundingClientRect(), q = m.project(c);
    return { x: r.left + q.x, y: r.top + q.y };
  }, [MAPA, lonlat]);
  if (tactil) await p.touchscreen.tap(punto.x, punto.y);
  else await p.mouse.click(punto.x, punto.y);
  await p.waitForTimeout(500);
}

const centrar = (p, centro, zoom) =>
  p.evaluate(([s, c, z]) => document.querySelector(s).planoMapo.jumpTo({ center: c, zoom: z }), [MAPA, centro, zoom]);

// La hoja tapa parte del plano: los clics van al hueco visible.
async function hueco(p) {
  return p.evaluate(() => {
    const h = document.getElementById("hoja").getBoundingClientRect();
    if (h.top > innerHeight / 3) return [innerWidth / 2, h.top / 2 + 30];
    if (h.left > innerWidth / 3) return [h.left / 2, innerHeight / 2];
    return [(h.right + innerWidth) / 2, innerHeight / 2];
  });
}

async function paradas(p, tn, dir, textos, nombre) {
  const tactil = tn !== "escritorio";
  await centrar(p, [-103.37, 20.67], 10.4);
  // Centra el grupo en el hueco que deja la hoja.
  const [hx, hy] = await hueco(p);
  await p.evaluate(([s, x, y]) => {
    const m = document.querySelector(s).planoMapo, c = m.getCanvas().getBoundingClientRect();
    m.panBy([c.width / 2 - x, c.height / 2 - y], { animate: false });
  }, [MAPA, hx, hy]);
  for (const c of GDL) await clicEn(p, c, tactil);
  // Un segundo depósito y otro tipo de vehículo que sale de él.
  await p.locator("button", { hasText: "Agregar otro tipo de vehículo" }).click();
  await p.waitForTimeout(600);
  const ficha = p.locator(".maplibregl-popup");
  await clicEn(p, GDL[5], tactil);
  await ficha.locator("button", { hasText: "Volverla depósito" }).click().catch(() => textos.push(`## sin ficha D2 ${nombre}`));
  await p.waitForTimeout(600);
  await p.locator("#grupo-2 select[name='g[dep]']").selectOption("2").catch(() => {});
  await p.locator("#op-jornada").selectOption("8");
  // Horario y solo camioneta en la parada 2.
  await clicEn(p, GDL[1], tactil);
  await ficha.locator("input[data-campo=ini]").fill("09:00").catch(() => textos.push(`## sin ficha ${nombre}`));
  await ficha.locator("input[data-campo=fin]").fill("12:00").catch(() => {});
  await ficha.locator("input[data-campo=fin]").dispatchEvent("change").catch(() => {});
  await ficha.locator("input[data-tipo=moto]").uncheck().catch(() => {});
  await p.waitForTimeout(600);
  await p.keyboard.press("Escape");
  await p.screenshot({ path: path.join(dir, `${nombre}-armada.png`) });
  // Una entrega en Colima: cuotas, casetas y la ruta libre.
  await centrar(p, COLIMA, 10);
  const [x, y] = await hueco(p);
  if (tactil) await p.touchscreen.tap(x, y);
  else await p.mouse.click(x, y);
  await p.waitForTimeout(600);
  await p.locator("button", { hasText: "Calcular rutas" }).click();
  await p.locator(".grupo[data-ruta], .hoja .aviso").first().waitFor({ timeout: 150000 })
    .catch(() => textos.push(`## sin rutas ${nombre}`));
  await quieto(p, 4000);
  await p.screenshot({ path: path.join(dir, `${nombre}-rutas.png`) });
  if (tn === "escritorio") {
    await p.locator(".lista").evaluate((l) => l.scrollTo(0, l.scrollHeight));
    await p.screenshot({ path: path.join(dir, `${nombre}-rutas-abajo.png`) });
  }
  return p.locator("#hoja").innerText();
}

async function zona(p, tn, dir, textos, nombre) {
  const tactil = tn !== "escritorio";
  await p.locator("#modo-zona").click();
  await p.locator("#zona-q").fill("Guadalajara");
  await p.locator("#zona-lista").waitFor({ timeout: 30000 }).catch(() => {});
  await p.locator("#zona-q").press("Enter");
  await p.locator(".zona-elegida").waitFor({ timeout: 60000 }).catch(() => textos.push(`## sin zona ${nombre}`));
  await quieto(p, 2500);
  await clicEn(p, [-103.4, 20.67], tactil);
  await p.locator("#reparto-form input[name='zona[entregas]']").fill("60");
  await p.locator("#reparto-form input[name='zona[cap]']").fill("25");
  await p.locator("#reparto-form button[type=submit]").click();
  await p.locator(".resultado-zona, #reparto-form .aviso").first().waitFor({ timeout: 180000 })
    .catch(() => textos.push(`## sin resultado ${nombre}`));
  await quieto(p, 4000);
  await p.screenshot({ path: path.join(dir, `${nombre}.png`) });
  if (tn === "escritorio") {
    await p.locator(".zona-reparto").evaluate((l) => l.scrollTo(0, l.scrollHeight));
    await p.screenshot({ path: path.join(dir, `${nombre}-abajo.png`) });
  }
  return p.locator("#hoja").innerText();
}

(async () => {
  const dir = carpeta(process.argv[2] || "logistica29i");
  const filtro = process.argv[3] || "";
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [caso, fn] of [["paradas", paradas], ["zona", zona]].filter(([n]) => n.includes(filtro))) {
      const nombre = `${caso}-${tn}-${modo}`;
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre}: ${e}`));
      p.on("console", (m) => m.type() === "error" && textos.push(`## consola ${nombre}: ${m.text()}`));
      await p.goto(`${BASE}/logistica`);
      await conectado(p);
      await planoListo(p);
      const texto = await fn(p, tn, dir, textos, nombre);
      const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
      if (lateral > 0) textos.push(`## scroll lateral ${lateral}px: ${nombre}`);
      if (tn === "escritorio" && modo === "light") textos.push(`## ${nombre}\n${texto}`);
      await p.close();
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|sin|scroll|consola)/.test(t)));
})();
