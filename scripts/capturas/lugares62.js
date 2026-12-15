// Sesión 62: las metrópolis nuevas en "Calle a pie" de /mapa (calor, copa y sombra), su 3D y la
// libreta de /perfil. Sirve para cualquier municipio: se dan sus claves.
// Junta los errores de la página, los avisos, las leyendas y cuánto tardó en salir cada acetato.
//
//   node lugares62.js <corrida> 28038,02001 [plano|3d|perfil]   (sin el último: las tres)
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const MUNS = (process.argv[3] || "28038,02001").split(",");
const CUAL = process.argv[4];
const va = (parte) => !CUAL || CUAL === parte;
const ACETATOS = ["temperatura", "copa", "sombra_total_dic_09"];

(async () => {
  const dir = carpeta(process.argv[2] || "lugares62");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const abrir = async (nombre, ruta) => {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e.stack || e}`));
      await p.goto(BASE + ruta, { timeout: 180000 });
      await conectado(p);
      return p;
    };
    const cerrar = async (p, nombre) => {
      const flash = await p.locator("#flash-group").innerText().catch(() => "");
      if (flash.trim()) textos.push(`## aviso ${nombre} ${tn}: ${flash.trim()}`);
      const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
      if (lateral > 0) textos.push(`## scroll lateral ${lateral}px: ${nombre} ${tn} ${modo}`);
      await p.close();
    };
    for (const mun of MUNS) {
      for (const calle of va("plano") ? ACETATOS : []) {
        const nombre = `${calle}-${mun}`;
        const t0 = Date.now();
        const p = await abrir(nombre, `/mapa?zona=mun:${mun}&calle=${calle}&ver=calle`);
        await p.locator("#cinta-calle .cinta-clases").first().waitFor({ timeout: 180000 })
          .catch(() => textos.push(`## sin leyenda: ${nombre}`));
        textos.push(`## leyenda ${nombre} ${tn} ${modo}, ${Date.now() - t0} ms\n` + await p.locator("#cinta-calle").innerText().catch(() => ""));
        await quieto(p, 6000);
        await p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
        await cerrar(p, nombre);
      }
      if (va("3d")) {
        const nombre = `3d-${mun}`;
        const p = await abrir(nombre, `/mapa?zona=mun:${mun}&ver=calle`);
        await quieto(p, 4000);
        await p.getByRole("button", { name: "Edificios en 3D" }).click();
        await p.locator("#cinta-calle [aria-label='Altura de los edificios']").waitFor({ timeout: 180000 })
          .catch(() => textos.push(`## sin leyenda: ${nombre}`));
        await quieto(p, 12000);
        textos.push(`## leyenda ${nombre} ${tn} ${modo}\n` + await p.locator("#cinta-calle").innerText().catch(() => ""));
        await p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
        await cerrar(p, nombre);
      }
      if (va("perfil")) {
        const nombre = `perfil-${mun}`;
        const p = await abrir(nombre, `/perfil?zona=mun:${mun}`);
        const doc = p.locator("#doc-calle");
        await doc.waitFor({ timeout: 180000 }).catch(() => textos.push(`## sin libreta: ${nombre}`));
        await quieto(p, 3000);
        textos.push(`## libreta ${nombre} ${tn} ${modo}\n` + await doc.innerText().catch(() => ""));
        await doc.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) }).catch(() => {});
        await cerrar(p, nombre);
      }
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|sin|scroll|aviso)/.test(t)), textos.filter((t) => / ms\n/.test(t)).map((t) => t.split("\n")[0]));
})();
