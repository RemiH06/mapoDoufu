// Sesión 33, paso 7: el acetato "Rezago y marginación" de /mapa. Rezago social en
// Guadalajara e Iztapalapa y marginación urbana en Juárez, con su leyenda de grados y la
// ficha de una AGEB. Junta los errores de la página y los avisos.
//
//   node grados33.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const CASOS = [
  ["rezago-gdl", "/mapa?zona=mun:14039&grado=rezago&ver=grados"],
  ["rezago-iztapalapa", "/mapa?zona=mun:09007&grado=rezago&ver=grados"],
  ["marginacion-juarez", "/mapa?zona=mun:08037&grado=marginacion&ver=grados"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "grados33");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta] of CASOS) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e}`));
      await p.goto(BASE + ruta, { timeout: 120000 });
      await conectado(p);
      await p.locator("#cinta-grados .cinta-clases").waitFor({ timeout: 120000 }).catch(() => textos.push(`## sin leyenda: ${nombre}`));
      await quieto(p, 5000);
      const flash = await p.locator("#flash-group").innerText().catch(() => "");
      if (flash.trim()) textos.push(`## aviso ${nombre} ${tn}: ${flash.trim()}`);
      textos.push(`## leyenda ${nombre} ${tn} ${modo}\n` + await p.locator("#cinta-grados .cinta-clases").innerText().catch(() => ""));
      await p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
      // La ficha de la AGEB del centro del plano.
      const plano = await p.locator("#mapa-tecnico").boundingBox();
      if (plano) {
        await p.mouse.click(plano.x + plano.width * 0.6, plano.y + plano.height * 0.5);
        await quieto(p, 1500);
        textos.push(`## ficha ${nombre} ${tn} ${modo}: ` + await p.locator(".maplibregl-popup").first().innerText().catch(() => "sin ficha"));
        await p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}-ficha.png`) });
      }
      const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
      if (lateral > 0) textos.push(`## scroll lateral ${lateral}px: ${nombre} ${tn} ${modo}`);
      await p.close();
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|sin|scroll|aviso)/.test(t)));
})();
