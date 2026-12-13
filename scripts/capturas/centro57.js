// Sesión 57, después: "Edificios en 3D" desde el municipio entero, en los que tienen campo en el centro.
// Anota a dónde mandó el servidor el plano (null: ya había gente en el centro) y toma la captura.
//
//   node centro57.js <corrida>      # ZONAS=25006,02002 para elegir municipios
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, porCadaVista, carpeta } = require("./comun");

const ZONAS = (process.env.ZONAS || "25006,02002,08019,05035,16053,14039").split(",");

(async () => {
  const dir = carpeta(process.argv[2] || "centro57");
  const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  await porCadaVista(browser, undefined, async (ctx, tn, modo) => {
    for (const z of ZONAS) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => console.log("ERROR", z, e.message));
      p.on("websocket", (ws) => ws.on("framereceived", ({ payload }) => {
        const m = String(payload).match(/"centro":(null|\[[^\]]*\])/);
        if (m) console.log(z, tn, modo, "centro", m[1]);
      }));
      await p.goto(`${BASE}/mapa?zona=mun:${z}&ver=calle`, { timeout: 180000 });
      await conectado(p);
      await quieto(p, 4000);
      await p.getByRole("button", { name: "Edificios en 3D" }).click();
      await quieto(p, 15000);
      await p.screenshot({ path: path.join(dir, `${z}-${tn}-${modo}.png`) });
      await p.close();
    }
  });
  await browser.close();
})();
