// Sesión 34, paso 1: la vista explotada de la lámina de /mapa. Tres acetatos reales
// (población, transporte y rezago social en Guadalajara): la vista previa en carta
// vertical y tabloide horizontal, y las descargas en PNG, PDF y SVG. Junta el estado
// del diálogo y los errores de la página en textos.md.
//
//   TAM=escritorio node explotada34.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const RUTA = process.env.RUTA || "/mapa?zona=mun:14039&censo=pobtot&transporte=1&grado=rezago&ver=coropleta";

(async () => {
  const dir = carpeta(process.argv[2] || "explotada34");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const errores = [];
    p.on("pageerror", (e) => errores.push(String(e)));
    p.on("console", (m) => { if (["error", "warning"].includes(m.type())) errores.push(`${m.type()}: ${m.text()}`) });
    await p.goto(BASE + RUTA, { timeout: 120000 });
    await conectado(p);
    await quieto(p, 8000);
    textos.push(`## pila ${tn} ${modo}: ` + await p.locator("#charola .pestana[data-capa][aria-pressed=true]").evaluateAll((ps) => ps.map((x) => x.dataset.capa).join(", ")));
    await p.screenshot({ path: path.join(dir, `mapa-${tn}-${modo}.png`) });
    if (tn !== "escritorio") await p.locator(".charola-boton").click().catch(() => {});
    await p.locator("[data-abrir-lamina]:visible").first().click();
    await p.locator("[data-hoja] svg").waitFor({ timeout: 120000 }).catch(() => {});
    await quieto(p, 3000);
    await p.locator("input[name=vista][value=explotada]").check({ force: true });
    await p.locator("[data-hoja] [data-explotada]").waitFor({ timeout: 180000 }).catch(() => textos.push(`## sin hojas ${tn} ${modo}`));
    await quieto(p, 2000);
    textos.push(`## estado ${tn} ${modo}: ` + await p.locator("[data-estado]").innerText());
    await p.screenshot({ path: path.join(dir, `dialogo-explotada-${tn}-${modo}.png`) });

    const bajar = async (nombre, formato) => {
      try {
        const [d] = await Promise.all([p.waitForEvent("download", { timeout: 180000 }), p.locator(`[data-formato=${formato}]`).click()]);
        await d.saveAs(path.join(dir, nombre));
      } catch (e) {
        textos.push(`${nombre}: SIN DESCARGA (${e.name})`);
      }
      textos.push(`${nombre}: ${await p.locator("[data-estado]").innerText()}`);
    };

    if (tn === "escritorio") {
      await bajar(`carta-explotada-${modo}.png`, "png");
      if (modo === "light") {
        await bajar("carta-explotada.svg", "svg");
        await bajar("carta-explotada.pdf", "pdf");
        await p.locator("select[name=tamano]").selectOption("tabloide");
        await p.locator("input[name=orientacion][value=horizontal]").check({ force: true });
        await p.locator("[data-hoja] [data-explotada]").waitFor({ timeout: 180000 }).catch(() => {});
        await quieto(p, 6000);
        await p.screenshot({ path: path.join(dir, "dialogo-explotada-tabloide.png") });
        await bajar("tabloide-explotada.png", "png");
        // De vuelta en planta: el plano vivo regresa y el aviso se va.
        await p.locator("input[name=vista][value=planta]").check({ force: true });
        await quieto(p, 4000);
        textos.push("## de vuelta en planta: " + await p.locator("[data-estado]").innerText() + ` · vivo oculto: ${await p.locator("[data-vivo]").evaluate((el) => el.hidden)}`);
        await p.screenshot({ path: path.join(dir, "dialogo-planta-de-vuelta.png") });
      }
    }
    if (errores.length) textos.push(`## errores ${tn} ${modo}\n` + errores.join("\n"));
    await p.close();
  });

  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir);
})();
