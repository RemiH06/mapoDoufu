// Cobertura en /mapa: al elegir zona, cada pestaña de la charola dice si hay dato
// ("sin dato aquí", "en parte") y la cinta nombra las fuentes que faltan. Jalisco
// completo con calle a pie (la sombra solo está en la ZMG), Guadalajara con transporte y
// riesgos, y Acatic, sin transporte.
//
//   node cobertura42.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const CASOS = [
  ["jalisco-calle", "/mapa?zona=ent:14&ver=calle", "calle"],
  ["gdl-transporte", "/mapa?zona=mun:14039&ver=transporte", "transporte"],
  ["gdl-riesgos", "/mapa?zona=mun:14039&ver=riesgos", "riesgos"],
  ["acatic-transporte", "/mapa?zona=mun:14001&ver=transporte", "transporte"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "cobertura42");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta, capa] of CASOS) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${tn} ${modo}: ${e}`));
      await p.goto(BASE + ruta, { timeout: 180000 });
      await conectado(p);
      await quieto(p, 8000);
      const pestanas = await p.locator("#charola .pestana[data-capa]").evaluateAll((bs) =>
        bs.map((b) => `${b.dataset.capa}: ${b.querySelector("em").innerText}${b.classList.contains("sin-dato") ? " (apagada)" : ""}`));
      const aviso = await p.locator(`#cinta-${capa} .cobertura`).innerText().catch(() => "(sin aviso)");
      textos.push(`## ${nombre} ${tn} ${modo}\n${pestanas.join("\n")}\n-- cinta: ${aviso}`);
      await p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
      await p.close();
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|sin)/.test(t)));
})();
