// Sesión 62: al poner un acetato por manzana en un municipio enorme, el plano va a la mancha donde
// vive la mayoría (donde_vive.js). Por enlace y con el formulario: no llegan en el mismo orden.
//
//   node acercar62.js <corrida> 02001,08019,28038
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, porCadaVista, carpeta } = require("./comun");

const MUNS = (process.argv[3] || "02001,08019,28038").split(",");

(async () => {
  const dir = carpeta(process.argv[2] || "acercar62");
  const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  await porCadaVista(browser, undefined, async (ctx, tn, modo) => {
    for (const mun of MUNS) for (const modoAbrir of ["enlace", "boton"]) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => console.log("ERROR", mun, e.message));
      await p.goto(`${BASE}/mapa?zona=mun:${mun}&ver=calle${modoAbrir === "enlace" ? "&calle=temperatura" : ""}`, { timeout: 180000 });
      await conectado(p);
      if (modoAbrir === "boton") {
        await quieto(p, 4000);
        await p.locator("#calle_capa_form select").first().selectOption("temperatura");
        await p.locator("#calle_capa_form button:has-text(\"Poner\")").click();
      }
      await p.locator("#cinta-calle .cinta-clases").first().waitFor({ timeout: 60000 }).catch(() => console.log("sin leyenda", mun));
      await quieto(p, 7000);
      console.log(mun, modoAbrir, tn, "escala", await p.locator(".maplibregl-ctrl-scale").first().innerText().catch(() => "?"));
      await p.screenshot({ path: path.join(dir, `${mun}-${modoAbrir}-${tn}-${modo}.png`) });
      await p.close();
    }
  });
  await browser.close();
})();
