// Sesión 57: algunas de las nueve metrópolis nuevas de calor, dosel, altura y sombra (Cancún, Culiacán,
// Mexicali, Chihuahua y La Laguna) y la de Villahermosa en "Calle a pie" de /mapa y en la libreta
// de /perfil; con "3d", los edificios en 3D de Cancún y Culiacán, prendidos con su botón.
// Junta los errores de la página, los avisos, las leyendas y las fichas.
//
//   node calle57.js <corrida> [3d|cam|cam3d]   (cam: Campeche, de la sesión 59)
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const CUAL = process.argv[3];
const TRES_D = CUAL === "3d" || CUAL === "cam3d";
const MAPA = CUAL === "cam3d" ? [
  ["3d-cam", "/mapa?zona=mun:04002&ver=calle"],
] : CUAL === "cam" ? [
  ["copa-cam", "/mapa?zona=mun:04002&calle=copa&ver=calle"],
  ["sombra-total-cam", "/mapa?zona=mun:04002&calle=sombra_total_dic_09&ver=calle"],
  ["altura-cam", "/mapa?zona=mun:04002&calle=altura&ver=calle"],
] : TRES_D ? [
  ["3d-can", "/mapa?zona=mun:23005&ver=calle"],
  ["3d-cul", "/mapa?zona=mun:25006&ver=calle"],
] : [
  ["sombra-total-can", "/mapa?zona=mun:23005&calle=sombra_total_dic_09&ver=calle"],
  ["temperatura-mxl", "/mapa?zona=mun:02002&calle=temperatura&ver=calle"],
  ["dosel-cul", "/mapa?zona=mun:25006&calle=dosel&ver=calle"],
  ["altura-chi", "/mapa?zona=mun:08019&calle=altura&ver=calle"],
];
const PERFIL = TRES_D ? [] : CUAL === "cam" ? [["perfil-cam", "/perfil?zona=mun:04002"]] : [
  ["perfil-lag", "/perfil?zona=mun:05035"],
  ["perfil-vil", "/perfil?zona=mun:27004"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "calle57");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta] of MAPA) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e.stack || e}`));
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
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e.stack || e}`));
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
