// Sesión 40: en /datos, cada fuente dice dónde se usa. La ficha de Guadalajara con sus
// enlaces, y dos de ellos seguidos (Perfil y el acetato del censo en /mapa): deben abrir
// ya en Guadalajara. Junta errores, la URL de llegada y el título de cada vista.
//
//   node usos40.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const ENLACES = [
  ["perfil", "#fuente-censo_ageb .inv-usos a:has-text('Perfil')", /\/perfil\?zona=mun%3A14039/],
  ["mapa", "#fuente-censo_ageb .inv-usos a:has-text('Mapa')", /\/mapa\?.*ver=coropleta/],
];

(async () => {
  const dir = carpeta(process.argv[2] || "usos40");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const abrir = async () => {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${tn} ${modo}: ${e}`));
      await p.goto(BASE + "/datos?fuente=censo_ageb&lugar=14039", { timeout: 180000 });
      await conectado(p);
      await p.locator("#fuente-censo_ageb .inv-usos").waitFor({ timeout: 60000 }).catch(() => textos.push(`## sin usos ${tn} ${modo}`));
      return p;
    };
    const p = await abrir();
    await quieto(p, 2000);
    textos.push(`## usos ${tn} ${modo}\n` + (await p.locator(".inv-usos").allInnerTexts()).join("\n"));
    await p.locator("#fuente-censo_ageb").scrollIntoViewIfNeeded();
    await p.screenshot({ path: path.join(dir, `ficha-${tn}-${modo}.png`) });
    await p.close();
    for (const [nombre, sel, url] of ENLACES) {
      const q = await abrir();
      await q.locator(sel).first().click();
      await q.waitForURL(url, { timeout: 30000 }).catch(() => textos.push(`## sin llegar a ${nombre} ${tn} ${modo}: ${q.url()}`));
      await conectado(q);
      await quieto(q, 8000);
      textos.push(`## ${nombre} ${tn} ${modo}: ${q.url()} / ` + (await q.locator("#t-hoja, h1").first().innerText().catch(() => "")));
      await q.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
      await q.close();
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|sin)/.test(t)));
})();
