// Sesión 45: lo demás del censo en metros de frente, de su lado, en "Calle a pie" de /mapa,
// en Guadalajara, con sus clases con nombre. Junta errores y la
// leyenda de cada vista.
//
//   node calle45.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const CASOS = ["banqueta", "rampa", "paso_peatonal", "arboles", "restriccion_peatones"].map((e) => [
  e,
  `/mapa?zona=mun:14039&calle=${e}_metros`,
]);

(async () => {
  const dir = carpeta(process.argv[2] || "calle45");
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
