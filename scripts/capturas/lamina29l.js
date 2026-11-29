// "Descargar" de /mapa (sesión 29l): el diálogo con su vista previa viva, el
// área movida a mano, la lámina en PNG, PDF y SVG (carta técnico, tabloide
// horizontal en infografía y 1080 x 1350) y los datos en los ocho formatos.
// Deja las descargas junto a las capturas y en textos.md el estado y los
// errores de la página.
//
//   node lamina29l.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const RUTA = "/mapa?ent=14&mun=039&censo=pobtot&transporte=1&ver=coropleta";
const FORMATOS_DATOS = ["csv", "xlsx", "gpkg", "geojson", "shp", "parquet", "sql", "tsv"];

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
    await quieto(p, 3000);
    await p.screenshot({ path: path.join(dir, `dialogo-${tn}-${modo}.png`) });

    const bajar = async (boton, nombre, estadoSel = "[data-estado]") => {
      try {
        const [d] = await Promise.all([p.waitForEvent("download", { timeout: 90000 }), p.locator(boton).click()]);
        await d.saveAs(path.join(dir, nombre));
      } catch (e) {
        textos.push(`${nombre}: SIN DESCARGA (${e.name})`);
      }
      textos.push(`${nombre}: ${await p.locator(estadoSel).innerText()}`);
    };

    if (tn === "escritorio") {
      const sufijo = modo === "light" ? "" : "-oscuro";
      if (modo === "light") {
        // El área a mano: arrastrar el plano vivo y acercar con la rueda.
        const caja = await p.locator("[data-vivo]").boundingBox();
        const cx = caja.x + caja.width / 2, cy = caja.y + caja.height / 2;
        await p.mouse.move(cx, cy);
        await p.mouse.wheel(0, -600);
        await p.waitForTimeout(800);
        await p.mouse.down();
        await p.mouse.move(cx - 120, cy - 60, { steps: 8 });
        await p.mouse.up();
        await quieto(p, 2500);
        await p.screenshot({ path: path.join(dir, "dialogo-area-movida.png") });
      }
      await bajar("[data-formato=png]", `carta-tecnico${sufijo}.png`);
      if (modo === "light") {
        await bajar("[data-formato=pdf]", "carta-tecnico.pdf");
        await bajar("[data-formato=svg]", "carta-tecnico.svg");

        await p.locator("input[name=modo][value=infografia]").check({ force: true });
        await p.locator("select[name=tamano]").selectOption("tabloide");
        await p.locator("input[name=orientacion][value=horizontal]").check({ force: true });
        await p.locator("select[name=tipografia]").selectOption("Special Elite");
        await p.locator("input[name=color]").fill("#1e5f66");
        await p.locator("textarea[name=bajada]").fill("Cuánta gente vive en cada AGEB y por dónde pasa el transporte público.");
        await p.locator("[data-encuadre=zona]").click();
        await quieto(p, 4000);
        await p.screenshot({ path: path.join(dir, "dialogo-infografia.png") });
        await bajar("[data-formato=png]", "tabloide-infografia.png");

        await p.locator("select[name=tamano]").selectOption("social");
        await quieto(p, 4000);
        await p.screenshot({ path: path.join(dir, "dialogo-social.png") });
        await bajar("[data-formato=png]", "social.png");

        // Datos.
        await p.locator("[role=tab][data-pestana=datos]").click();
        await quieto(p, 1000);
        await p.screenshot({ path: path.join(dir, "dialogo-datos.png") });
        textos.push("## acetatos para datos\n" + await p.locator("[data-lista-datos]").innerText());
        for (const f of FORMATOS_DATOS) {
          await p.locator(`input[name=formato_datos][value=${f}]`).check();
          await bajar("[data-bajar-datos]", `datos.${f}`, "[data-estado-datos]");
        }
      }
    }
    if (tn !== "escritorio" && modo === "light") {
      await p.locator("[role=tab][data-pestana=datos]").click();
      await quieto(p, 800);
      await p.screenshot({ path: path.join(dir, `dialogo-datos-${tn}.png`) });
    }
    if (errores.length) textos.push(`## errores ${tn} ${modo}\n` + errores.join("\n"));
    await p.close();
  });

  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir);
})();
