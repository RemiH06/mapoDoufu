// "Descargar" en /riesgos, /accesibilidad y /logistica (sesión 29): el diálogo
// con la leyenda de lo que se ve en el plano, la lámina en PNG y los datos en
// GeoPackage y CSV. En textos.md, la lista de capas para datos, el estado y los
// errores de la página.
//
//   node lamina29.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const GDL = [[-103.42, 20.72], [-103.35, 20.67], [-103.3, 20.65], [-103.38, 20.6], [-103.45, 20.68]];

async function logistica(p, tactil) {
  await p.waitForFunction(() => document.querySelector("#logistica-map")?.planoMapo?.loaded(), null, { timeout: 120000 });
  await p.evaluate(() => document.querySelector("#logistica-map").planoMapo.jumpTo({ center: [-103.37, 20.67], zoom: 10.4 }));
  const [hx, hy] = await p.evaluate(() => {
    const h = document.getElementById("hoja").getBoundingClientRect();
    if (h.top > innerHeight / 3) return [innerWidth / 2, h.top / 2 + 30];
    return [(h.right + innerWidth) / 2, innerHeight / 2];
  });
  await p.evaluate(([x, y]) => {
    const m = document.querySelector("#logistica-map").planoMapo, c = m.getCanvas().getBoundingClientRect();
    m.panBy([c.width / 2 - x, c.height / 2 - y], { animate: false });
  }, [hx, hy]);
  for (const c of GDL) {
    const q = await p.evaluate((c) => {
      const m = document.querySelector("#logistica-map").planoMapo;
      const r = m.getContainer().getBoundingClientRect(), q = m.project(c);
      return { x: r.left + q.x, y: r.top + q.y };
    }, c);
    if (tactil) await p.touchscreen.tap(q.x, q.y);
    else await p.mouse.click(q.x, q.y);
    await p.waitForTimeout(500);
  }
  await p.keyboard.press("Escape");
  await p.locator("button", { hasText: "Calcular rutas" }).click();
  await p.locator("#abrir-lamina").waitFor({ timeout: 120000 });
}

const VISTAS = [
  ["riesgos", "/riesgos?zona=mun:14039"],
  ["accesibilidad", "/accesibilidad?zona=mun:14039&modo=pie&umbral=15"],
  ["logistica", "/logistica"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "lamina29");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta] of VISTAS) {
      if (tn !== "escritorio" && modo !== "light") continue;
      // Acostado, la hoja de logística tapa el hueco para poner paradas a clics.
      if (nombre === "logistica" && tn === "acostado") continue;
      const p = await ctx.newPage();
      const errores = [];
      p.on("pageerror", (e) => errores.push(String(e)));
      p.on("console", (m) => { if (m.type() === "error") errores.push(`${m.type()}: ${m.text()}`) });
      await p.goto(BASE + ruta, { timeout: 120000 });
      await conectado(p);
      if (nombre === "logistica") await logistica(p, tn !== "escritorio");
      else await p.locator("#abrir-lamina").waitFor({ timeout: 180000 });
      await quieto(p, 6000);
      await p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
      await p.locator("#abrir-lamina").click();
      await p.locator("[data-hoja] svg").waitFor({ timeout: 120000 }).catch(() => {});
      await quieto(p, 4000);
      await p.screenshot({ path: path.join(dir, `${nombre}-dialogo-${tn}-${modo}.png`) });

      const bajar = async (boton, archivo, estadoSel = "#lamina [data-estado]") => {
        try {
          const [d] = await Promise.all([p.waitForEvent("download", { timeout: 120000 }), p.locator(boton).click()]);
          await d.saveAs(path.join(dir, archivo));
        } catch (e) {
          textos.push(`${archivo}: SIN DESCARGA (${e.name})`);
        }
        textos.push(`${archivo}: ${await p.locator(estadoSel).innerText()}`);
      };
      if (tn === "escritorio") {
        await bajar("[data-formato=png]", `${nombre}-carta-${modo}.png`);
        if (modo === "light") {
          await p.locator("[role=tab][data-pestana=datos]").click();
          await quieto(p, 1000);
          await p.screenshot({ path: path.join(dir, `${nombre}-datos.png`) });
          textos.push(`## ${nombre}: capas para datos\n` + await p.locator("[data-lista-datos]").innerText());
          for (const f of ["gpkg", "csv"]) {
            await p.locator(`input[name=formato_datos][value=${f}]`).check();
            await bajar("[data-bajar-datos]", `${nombre}-datos.${f}`, "#lamina [data-estado-datos]");
          }
        }
      }
      if (errores.length) textos.push(`## errores ${nombre} ${tn} ${modo}\n` + errores.join("\n"));
      await p.close();
    }
  });

  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir);
})();
