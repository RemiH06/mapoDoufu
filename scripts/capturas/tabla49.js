// Sesión 49: /riesgos como plantilla de /mapa. Un enlace viejo de /riesgos llega a /mapa
// con la tabla abierta; la lista de Guadalajara, un peligro solo en el plano, la matriz de
// la metrópoli con Guadalajara fija y los mapas chicos. Junta errores y scroll lateral.
//
//   node tabla49.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "tabla49");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  const anota = (t) => textos.push(t);
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const v = `${tn}-${modo}`;
    const p = await ctx.newPage();
    p.on("pageerror", (e) => anota(`## error ${v}: ${e}`));
    p.on("console", (m) => { if (m.type() === "error") anota(`## consola ${v}: ${m.text()} ${m.location().url || ""}`) });
    const resultado = async () => {
      await p.locator("#tabla-riesgos .cotejo-barra").waitFor({ timeout: 120000 }).catch(() => anota(`## sin resultado ${v}`));
      await quieto(p, 5000);
    };
    const ancho = async () => {
      const c = await p.locator("#cinta-riesgos").boundingBox();
      return c ? Math.round(c.width) : "sin cinta";
    };

    // Un enlace citado de antes: llega a /mapa con la tabla.
    await p.goto(BASE + "/riesgos?modo=municipio&ent=14&mun=039&cerca=1000", { timeout: 180000 });
    await conectado(p);
    await resultado();
    anota(`## enlace viejo ${v}: ${p.url().replace(BASE, "")} · cinta de ${await ancho()} px`);
    await p.screenshot({ path: path.join(dir, `lista-${v}.png`) });

    await p.locator("#ver-agua_superficial").scrollIntoViewIfNeeded();
    await p.locator("#ver-agua_superficial").click();
    await quieto(p, 6000);
    anota(`## solo agua ${v}: ${p.url().replace(BASE, "")}`);
    await p.screenshot({ path: path.join(dir, `solo-agua-${v}.png`) });

    await p.locator("#ver-agua_superficial").click();
    await quieto(p, 5000);
    anota(`## de regreso ${v}: ${p.url().replace(BASE, "")}`);

    // La matriz de la metrópoli con Guadalajara fija.
    await p.locator("#vista-matriz").click();
    await quieto(p, 1500);
    await p.locator("#fijar").click();
    await quieto(p, 1500);
    await p.goto(BASE + "/mapa?" + new URL(p.url()).search.slice(1).replace(/zona=[^&]+/, "zona=zm:14.1.01"), { timeout: 180000 });
    await conectado(p);
    await resultado();
    anota(`## matriz ${v}: ${await p.locator("#matriz tbody tr").count()} renglones · ${p.url().replace(BASE, "")}`);
    await p.locator("#matriz").scrollIntoViewIfNeeded();
    await p.screenshot({ path: path.join(dir, `matriz-${v}.png`) });

    await p.locator("#vista-mapas").click();
    await quieto(p, 6000);
    anota(`## mapas chicos ${v}: ${await p.locator("#mapas-chicos canvas").count()}`);
    await p.locator("#mapas-chicos").scrollIntoViewIfNeeded();
    await p.screenshot({ path: path.join(dir, `mapas-${v}.png`) });

    const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
    if (lateral > 0) anota(`## scroll lateral ${lateral}px ${v}`);
    await p.close();
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|consola|sin|scroll)/.test(t)));
})();
