// Mapa completo (sesión 29l): el diálogo de /mapa con su vista previa, y las
// descargas en PNG, PDF y SVG en carta técnico, tabloide horizontal en
// infografía y 1080 x 1350. Deja las descargas junto a las capturas y en
// textos.md lo que dijo el estado y los errores de la página.
//
//   node lamina29l.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const RUTA = "/mapa?ent=14&mun=039&censo=pobtot&transporte=1&ver=coropleta";

(async () => {
  const dir = carpeta(process.argv[2] || "lamina29l");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const errores = [];
    p.on("pageerror", (e) => errores.push(String(e)));
    p.on("console", (m) => { if (["error", "warning"].includes(m.type())) errores.push(`${m.type()}: ${m.text()}`) });
    await p.goto(BASE + RUTA);
    await conectado(p);
    await quieto(p, 6000);
    await p.screenshot({ path: path.join(dir, `mapa-${tn}-${modo}.png`) });
    if (tn !== "escritorio") await p.locator(".charola-boton").click().catch(() => {});
    await p.locator("[data-abrir-lamina]:visible").first().click();
    await p.locator("[data-hoja] svg").waitFor({ timeout: 120000 }).catch(() => {});
    await quieto(p, 2000);
    await p.screenshot({ path: path.join(dir, `dialogo-${tn}-${modo}.png`) });

    const bajar = async (formato, nombre) => {
      const [d] = await Promise.all([
        p.waitForEvent("download", { timeout: 240000 }),
        p.locator(`[data-formato=${formato}]`).click(),
      ]);
      await d.saveAs(path.join(dir, nombre));
      textos.push(`${nombre}: ${await p.locator("[data-estado]").innerText()}`);
    };

    if (tn === "escritorio") {
      const sufijo = modo === "light" ? "" : "-oscuro";
      await bajar("png", `carta-tecnico${sufijo}.png`);
      if (modo === "light") {
        await bajar("pdf", "carta-tecnico.pdf");
        await bajar("svg", "carta-tecnico.svg");
        textos.push("## leyenda leída de las cintas\n" + await p.evaluate(() => document.querySelector("[data-hoja] svg").textContent.slice(0, 3000)));

        // Infografía en tabloide horizontal, con otra letra y color.
        await p.locator("input[name=modo][value=infografia]").check();
        await p.locator("select[name=tamano]").selectOption("tabloide");
        await p.locator("input[name=orientacion][value=horizontal]").check();
        await p.locator("select[name=tipografia]").selectOption("Special Elite");
        await p.locator("input[name=color]").fill("#1e5f66");
        await p.locator("textarea[name=bajada]").fill("Cuánta gente vive en cada AGEB y por dónde pasa el transporte público.");
        await quieto(p, 4000);
        await p.screenshot({ path: path.join(dir, `dialogo-infografia.png`) });
        await bajar("png", "tabloide-infografia.png");

        await p.locator("select[name=tamano]").selectOption("social");
        await quieto(p, 4000);
        await p.screenshot({ path: path.join(dir, `dialogo-social.png`) });
        await bajar("png", "social.png");
      }
    }
    if (errores.length) textos.push(`## errores ${tn} ${modo}\n` + errores.join("\n"));
    await p.close();
  });

  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir);
})();
