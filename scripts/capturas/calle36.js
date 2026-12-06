// Sesión 36: caminabilidad en Mapo. El acetato "Calle a pie" de /mapa (banqueta y
// temperatura por manzana, cruces por AGEB) y la libreta de levantamiento de /perfil.
// Junta los errores de la página, los avisos, las leyendas y las fichas.
//
//   node calle36.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const MAPA = [
  ["banqueta-gdl", "/mapa?zona=mun:14039&calle=banqueta&ver=calle"],
  ["temperatura-gdl", "/mapa?zona=mun:14039&calle=temperatura&ver=calle"],
  ["cruces-zapopan", "/mapa?zona=mun:14120&calle=cruces&ver=calle"],
];
const PERFIL = [
  ["perfil-gdl", "/perfil?zona=mun:14039"],
  ["perfil-tlajomulco", "/perfil?zona=mun:14097"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "calle36");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta] of MAPA) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e}`));
      await p.goto(BASE + ruta, { timeout: 180000 });
      await conectado(p);
      await p.locator("#cinta-calle .cinta-clases").waitFor({ timeout: 180000 }).catch(() => textos.push(`## sin leyenda: ${nombre}`));
      await quieto(p, 6000);
      const flash = await p.locator("#flash-group").innerText().catch(() => "");
      if (flash.trim()) textos.push(`## aviso ${nombre} ${tn}: ${flash.trim()}`);
      textos.push(`## leyenda ${nombre} ${tn} ${modo}\n` + await p.locator("#cinta-calle .cinta-clases").innerText().catch(() => ""));
      await p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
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
    for (const [nombre, ruta] of PERFIL) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e}`));
      await p.goto(BASE + ruta, { timeout: 180000 });
      await conectado(p);
      const doc = p.locator("#doc-calle");
      await doc.waitFor({ timeout: 180000 }).catch(() => textos.push(`## sin libreta: ${nombre}`));
      await quieto(p, 3000);
      textos.push(`## libreta ${nombre} ${tn} ${modo}\n` + await doc.innerText().catch(() => ""));
      await doc.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) }).catch(() => {});
      const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
      if (lateral > 0) textos.push(`## scroll lateral ${lateral}px: ${nombre} ${tn} ${modo}`);
      await p.close();
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|sin|scroll|aviso)/.test(t)));
})();
