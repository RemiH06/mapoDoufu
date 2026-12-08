// Sesión 45: la copa (CHMv2) de "Calle a pie" en producción, fuera de Jalisco (en pruebas solo
// hay manzanas de Jalisco). Sin cuenta: /mapa se abre sin sesión. Junta errores y la leyenda.
//
//   MAPO_URL=http://127.0.0.1:1865 node copa45.js <corrida>
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, porCadaVista, carpeta } = require("./comun");

const CASOS = [
  ["mty", "/mapa?zona=mun:19039&calle=copa"],
  ["cuauhtemoc", "/mapa?zona=mun:09015&calle=copa"],
  ["neza", "/mapa?zona=mun:15058&calle=copa"],
  ["gdl", "/mapa?zona=mun:14039&calle=copa"],
];

const ARGS = process.platform === "win32" ? [] : ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"];

(async () => {
  const dir = carpeta(process.argv[2] || "copa45");
  const browser = await chromium.launch({ args: ARGS });
  const textos = [];
  await porCadaVista(browser, undefined, async (ctx, tn, modo) => {
    for (const [nombre, ruta] of CASOS) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e}`));
      await p.goto(BASE + ruta, { timeout: 180000 });
      await conectado(p);
      await quieto(p, 12000);
      const clases = await p.locator("#cinta-calle .cinta-clases").first().innerText().catch(() => "(sin clases)");
      const cinta = await p.locator("#cinta-calle").first().innerText().catch(() => "(sin cinta)");
      textos.push(`## ${nombre} ${tn} ${modo}\n${clases}\n---\n${cinta}`);
      await p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
      await p.close();
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## error|sin clases/.test(t)));
})();
