// Sesión 38: las seis metrópolis nuevas de calor, dosel, altura y sombra (Querétaro, Tijuana,
// Juárez, San Luis Potosí, Toluca y Aguascalientes) en "Calle a pie" de /mapa y en la libreta
// de /perfil; con "3d", los edificios en 3D de Tijuana, prendidos con su botón.
// Junta los errores de la página, los avisos, las leyendas y las fichas.
//
//   node calle38.js <corrida> [3d]
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const TRES_D = process.argv[3] === "3d";
const MAPA = TRES_D ? [
  ["3d-tij", "/mapa?zona=mun:02004&ver=calle"],
] : [
  ["sombra-dic09-tij", "/mapa?zona=mun:02004&calle=sombra_dic_09&ver=calle"],
  ["temperatura-qro", "/mapa?zona=mun:22014&calle=temperatura&ver=calle"],
  ["dosel-tol", "/mapa?zona=mun:15106&calle=dosel&ver=calle"],
  ["altura-jua", "/mapa?zona=mun:08037&calle=altura&ver=calle"],
];
const PERFIL = TRES_D ? [] : [
  ["perfil-slp", "/perfil?zona=mun:24028"],
  ["perfil-ags", "/perfil?zona=mun:01001"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "calle38");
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
