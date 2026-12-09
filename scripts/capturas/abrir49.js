// Sesión 49: "Abrir en el mapa" en /datos. En la tabla de capas, un enlace directo si solo
// /mapa la dibuja y un menú con /mapa y /riesgos o /accesibilidad si no; en la de fuentes, el
// menú por capa. Sigue dos enlaces y anota a dónde llegó. Junta errores y scroll lateral.
//
//   node abrir49.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "abrir49");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  const anota = (t) => textos.push(t);
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const v = `${tn}-${modo}`;
    const p = await ctx.newPage();
    p.on("pageerror", (e) => anota(`## error ${v}: ${e}`));
    p.on("console", (m) => { if (m.type() === "error") anota(`## consola ${v}: ${m.text()}`) });

    // Tabla de capas: el menú de un peligro y el del acetato Servicios.
    await p.goto(BASE + "/datos?fuente=censo_ageb&lugar=14039&ver=capas", { timeout: 180000 });
    await conectado(p);
    await p.locator("#tabla-capas").waitFor({ timeout: 60000 }).catch(() => anota(`## sin tabla de capas ${v}`));
    await p.locator("#abrir-peligro-fuego > summary").scrollIntoViewIfNeeded();
    await p.locator("#abrir-peligro-fuego > summary").click();
    await p.locator("#abrir-servicios > summary").click();
    await quieto(p, 1500);
    anota(`## menú fuego ${v}: ${(await p.locator("#abrir-peligro-fuego a").allInnerTexts()).join(" | ")}`);
    await p.locator("#capa-peligro-fuego").screenshot({ path: path.join(dir, `capa-fuego-${v}.png`) });
    await p.locator("#capa-servicios").screenshot({ path: path.join(dir, `capa-servicios-${v}.png`) });
    let lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
    if (lateral > 0) anota(`## scroll lateral capas ${lateral}px ${v}`);

    // Seguir "Riesgos, solo este peligro".
    await p.locator("#abrir-peligro-fuego a", { hasText: "Riesgos" }).click();
    await p.waitForURL(/\/riesgos/, { timeout: 60000 }).catch(() => anota(`## no llegó a riesgos ${v}`));
    await conectado(p);
    await quieto(p, 6000);
    anota(`## llegó ${v}: ${p.url().replace(BASE, "")}`);
    await p.screenshot({ path: path.join(dir, `riesgos-fuego-${v}.png`) });

    // Tabla de fuentes: el menú de DENUE (varias capas) y seguir el súper en /mapa.
    await p.goto(BASE + "/datos?fuente=denue&lugar=14039&ver=fuentes", { timeout: 180000 });
    await conectado(p);
    await p.locator("#abrir-denue > summary").scrollIntoViewIfNeeded().catch(() => anota(`## sin menú denue ${v}`));
    await p.locator("#abrir-denue > summary").click();
    await quieto(p, 1500);
    anota(`## menú denue ${v}: ${(await p.locator("#abrir-denue a").evaluateAll((as) => as.map((a) => a.getAttribute("aria-label")))).join(" | ")}`);
    await p.locator("#fila-denue").screenshot({ path: path.join(dir, `fuente-denue-${v}.png`) });
    lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
    if (lateral > 0) anota(`## scroll lateral fuentes ${lateral}px ${v}`);
    await p.locator('#abrir-denue a[aria-label="Supermercado: Mapa"]').click();
    await p.waitForURL(/\/mapa/, { timeout: 60000 }).catch(() => anota(`## no llegó al mapa ${v}`));
    await conectado(p);
    await quieto(p, 8000);
    anota(`## llegó ${v}: ${p.url().replace(BASE, "")}`);
    await p.screenshot({ path: path.join(dir, `mapa-super-${v}.png`) });
    await p.close();
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|consola|sin|no llegó|scroll)/.test(t)));
})();
