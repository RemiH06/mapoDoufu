// Sesión 43: el alumbrado de la calle, de cualquier lado, en "Calle a pie" de /mapa. En
// Guadalajara y en Monterrey (otro estado), con sus clases y su cita. Junta errores y la
// leyenda de cada vista.
//
//   node alumbrado43.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const CASOS = [
  ["gdl", "/mapa?zona=mun:14039&calle=alumbrado_calle"],
  ["mty", "/mapa?zona=mun:19039&calle=alumbrado_calle"],
  ["gdl-censo", "/mapa?zona=mun:14039&calle=alumbrado"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "alumbrado43");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta] of CASOS) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${tn} ${modo}: ${e}`));
      await p.goto(BASE + ruta, { timeout: 180000 });
      await conectado(p);
      await quieto(p, 10000);
      const clases = await p.locator("#cinta-calle .cinta-clases").first().innerText().catch(() => "(sin clases)");
      textos.push(`## ${nombre} ${tn} ${modo}\n${clases}`);
      await p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
      await p.close();
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|sin)/.test(t)));
})();
