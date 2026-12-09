// Sesión 49: /accesibilidad como plantilla de /mapa. Un enlace viejo de /accesibilidad
// llega a /mapa con la tabla de Servicios abierta; la lista de Guadalajara, otro servicio
// en el plano, la matriz de la metrópoli con Guadalajara fija y los mapas chicos. Al final
// abre la tabla de Riesgos: la de Servicios se cierra. Junta errores y scroll lateral.
//
//   node servicios49.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "servicios49");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  const anota = (t) => textos.push(t);
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const v = `${tn}-${modo}`;
    const p = await ctx.newPage();
    p.on("pageerror", (e) => anota(`## error ${v}: ${e}`));
    p.on("console", (m) => { if (m.type() === "error") anota(`## consola ${v}: ${m.text()} ${m.location().url || ""}`) });
    const resultado = async () => {
      await p.locator("#tabla-servicios .cotejo-barra").waitFor({ timeout: 120000 }).catch(() => anota(`## sin resultado ${v}`));
      await quieto(p, 5000);
    };

    await p.goto(BASE + "/accesibilidad?ent=14&mun=039&modo=pie&umbral=15", { timeout: 180000 });
    await conectado(p);
    await resultado();
    const c = await p.locator("#cinta-servicios").boundingBox();
    anota(`## enlace viejo ${v}: ${p.url().replace(BASE, "")} · cinta de ${c ? Math.round(c.width) : "sin cinta"} px`);
    await p.locator("#tabla-servicios").scrollIntoViewIfNeeded();
    await p.screenshot({ path: path.join(dir, `lista-${v}.png`) });

    await p.locator("#ver-supermercado").scrollIntoViewIfNeeded();
    await p.locator("#ver-supermercado").click();
    await p.waitForURL(/servicio=supermercado/, { timeout: 120000 }).catch(() => anota(`## no cambió el servicio ${v}`));
    await quieto(p, 6000);
    anota(`## súper ${v}: ${p.url().replace(BASE, "")}`);
    await p.screenshot({ path: path.join(dir, `super-${v}.png`) });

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
  console.log(dir, textos.filter((t) => /^## (error|consola|sin|no cambió|scroll)/.test(t)));
})();
