// Sesión 37: edificios, sombra y viento en el acetato "Calle a pie" de /mapa y en la
// libreta de /perfil; con "3d", solo los edificios en 3D (piden edificios.pmtiles), prendidos
// con su botón.
// Junta los errores de la página, los avisos, las leyendas y las fichas.
//
//   node calle37.js <corrida> [3d]
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const TRES_D = process.argv[3] === "3d";
const MAPA = TRES_D ? [
  ["3d-gdl", "/mapa?zona=mun:14039&ver=calle"],
  ["3d-sombra-gdl", "/mapa?zona=mun:14039&calle=sombra_dic_09&ver=calle"],
] : [
  ["sombra-dic09-gdl", "/mapa?zona=mun:14039&calle=sombra_dic_09&ver=calle"],
  ["sombra-jun12-gdl", "/mapa?zona=mun:14039&calle=sombra_jun_12&ver=calle"],
  ["altura-gdl", "/mapa?zona=mun:14039&calle=altura&ver=calle"],
  ["viento-mty", "/mapa?zona=mun:19039&calle=viento&ver=calle"],
  ["viento-torreon", "/mapa?zona=mun:05035&calle=viento&ver=calle"],
];
const PERFIL = TRES_D ? [] : [
  ["perfil-gdl", "/perfil?zona=mun:14039"],
  ["perfil-torreon", "/perfil?zona=mun:05035"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "calle37");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta] of MAPA) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e}`));
      await p.goto(BASE + ruta, { timeout: 180000 });
      await conectado(p);
      // El botón inclina y acerca; desde el enlace solo se prende la capa.
      if (TRES_D) {
        await quieto(p, 4000);
        await p.getByRole("button", { name: "Edificios en 3D" }).click();
      }
      await p.locator(TRES_D ? "#cinta-calle [aria-label='Altura de los edificios']" : "#cinta-calle .cinta-clases").waitFor({ timeout: 180000 }).catch(() => textos.push(`## sin leyenda: ${nombre}`));
      await quieto(p, TRES_D ? 12000 : 6000);
      const flash = await p.locator("#flash-group").innerText().catch(() => "");
      if (flash.trim()) textos.push(`## aviso ${nombre} ${tn}: ${flash.trim()}`);
      textos.push(`## leyenda ${nombre} ${tn} ${modo}\n` + await p.locator("#cinta-calle").innerText().catch(() => ""));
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
