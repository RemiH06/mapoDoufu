// Sesión 49: la charola con "Añadir capa". Guadalajara sin nada puesto (solo Tus marcas,
// Descargar y Añadir capa), el catálogo abierto, un peligro añadido (Riesgos puesto y su
// cinta) y un servicio (Servicios puesto). Junta errores, scroll lateral y las pestañas.
//
//   node anadir49.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "anadir49");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  const anota = (t) => textos.push(t);
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const v = `${tn}-${modo}`;
    const p = await ctx.newPage();
    p.on("pageerror", (e) => anota(`## error ${v}: ${e}`));
    p.on("console", (m) => { if (m.type() === "error") anota(`## consola ${v}: ${m.text()} ${m.location().url || ""}`) });
    const pestanas = async () => (await p.locator("#charola .pestana b").allInnerTexts()).join(" | ");
    // En celular la charola se pliega: hay que abrirla antes de tocar una pestaña.
    const abrirCharola = async () => {
      const boton = p.locator(".charola-boton");
      if (await boton.isVisible() && (await boton.getAttribute("aria-expanded")) !== "true") await boton.click();
    };
    const anadir = async (id) => {
      await abrirCharola();
      await p.locator("#pestana-anadir").click();
      await p.locator("#cinta-anadir:not([hidden])").waitFor({ timeout: 10000 });
      await p.locator(`#anadir-${id}`).scrollIntoViewIfNeeded();
      await p.locator(`#anadir-${id}`).click();
    };

    await p.goto(BASE + "/mapa?zona=mun:14039", { timeout: 180000 });
    await conectado(p);
    await quieto(p, 6000);
    anota(`## al abrir ${v}: ${await pestanas()}`);
    await abrirCharola();
    await p.screenshot({ path: path.join(dir, `vacia-${v}.png`) });

    await p.locator("#pestana-anadir").click();
    await p.locator("#cinta-anadir:not([hidden])").waitFor({ timeout: 10000 }).catch(() => anota(`## sin cinta de añadir ${v}`));
    await quieto(p, 2500);
    anota(`## catálogo ${v}: ${await p.locator("#cinta-anadir .anadir-capa").count()} capas · sin dato aquí: ${(await p.locator("#cinta-anadir .anadir-capa.sin-dato b").allInnerTexts()).join(", ")}`);
    await p.screenshot({ path: path.join(dir, `catalogo-${v}.png`) });
    await p.locator("#anadir-grupo-servicios").scrollIntoViewIfNeeded();
    await p.screenshot({ path: path.join(dir, `catalogo-abajo-${v}.png`) });

    await p.locator("#anadir-peligro-fuego").scrollIntoViewIfNeeded();
    await p.locator("#anadir-peligro-fuego").click();
    await p.locator("#cinta-riesgos:not([hidden])").waitFor({ timeout: 60000 }).catch(() => anota(`## no abrió riesgos ${v}`));
    await quieto(p, 6000);
    anota(`## con fuego ${v}: ${await pestanas()} · ${p.url().replace(BASE, "")}`);
    await p.screenshot({ path: path.join(dir, `fuego-${v}.png`) });

    await anadir("peligro-sequia");
    await quieto(p, 6000);
    anota(`## con sequía ${v}: ${p.url().replace(BASE, "")}`);

    await anadir("servicio-supermercado");
    await p.locator("#cinta-servicios:not([hidden])").waitFor({ timeout: 60000 }).catch(() => anota(`## no abrió servicios ${v}`));
    await quieto(p, 8000);
    anota(`## con súper ${v}: ${await pestanas()} · ${p.url().replace(BASE, "")}`);
    await abrirCharola();
    await p.screenshot({ path: path.join(dir, `super-${v}.png`) });

    const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
    if (lateral > 0) anota(`## scroll lateral ${lateral}px ${v}`);
    await p.close();
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|consola|sin|no abrió|scroll)/.test(t)));
})();
