// Metas guiadas de /mapa (sesión 29m): en escritorio claro, el flujo entero de
// la del restaurante (plantilla, punto con clic, calcular, apagar y resaltar un
// criterio, ficha de un AGEB y la lámina en PNG); en las demás vistas, las otras
// cuatro plantillas abiertas desde un enlace. Errores de la página en textos.md.
//
//   node metas29m.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const ZONA = "zona=zm:14.1.01";
const ENLACES = {
  transporte: "meta=transporte&meta_val=densos:,frecuente:10,sin_auto:",
  brechas: "meta=brechas&meta_val=salud:30,primaria:20,super:30,sin_afiliacion:",
  proteccion_civil: "meta=proteccion_civil&meta_val=peligro:1000,hospital:20,mayores:,discapacidad:,escuela:15",
  sucursal: "meta=sucursal&meta_giro=farmacia&meta_val=gente:,competencia:3,ocupada:,lejos:15",
};

(async () => {
  const dir = carpeta(process.argv[2] || "metas29m");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const errores = [];
    p.on("pageerror", (e) => errores.push(String(e)));
    p.on("console", (m) => { if (m.type() === "error") errores.push(`${m.type()}: ${m.text()}`) });
    const foto = (nombre) => p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
    const suma = async (que) => textos.push(`${tn} ${modo} ${que}: ${await p.locator(".meta-suma").innerText().catch(() => "(sin suma)")}`);

    if (tn === "escritorio" && modo === "light") {
      await p.goto(`${BASE}/mapa?${ZONA}&ver=meta`);
      await conectado(p);
      await quieto(p, 4000);
      await p.locator("#meta_form select[name='meta[plantilla]']").selectOption("restaurante");
      await quieto(p, 800);
      await foto("formulario");
      await p.locator("#meta_form button", { hasText: "Elegir en el plano" }).click();
      await quieto(p, 500);
      // El centro del plano, a la derecha de la cinta.
      const caja = await p.locator("#mapa-tecnico").boundingBox();
      await p.mouse.click(caja.x + caja.width * 0.62, caja.y + caja.height * 0.4);
      await quieto(p, 1000);
      await p.locator("#meta_form button.primario").click();
      await p.locator(".meta-suma").waitFor({ timeout: 120000 });
      await quieto(p, 8000);
      await foto("restaurante");
      await suma("restaurante");
      await p.locator(".meta-prender[phx-value-id=desocupados]").click();
      await p.locator(".meta-resaltar[phx-value-id=parada]").click();
      await quieto(p, 2500);
      await foto("restaurante-apagado-resalte");
      await suma("restaurante sin desocupados");
      // Ficha de un lugar: los AGEB que cumplen junto a Tesistán, que quedan a la
      // derecha del punto elegido.
      await p.mouse.click(1150, 340);
      await quieto(p, 1500);
      await foto("ficha");
      textos.push(`URL: ${p.url()}`);
      // La lámina lee la leyenda de la cinta.
      await p.locator("[data-abrir-lamina]:visible").first().click();
      await p.locator("[data-hoja] svg").waitFor({ timeout: 120000 }).catch(() => {});
      await quieto(p, 3000);
      try {
        const [d] = await Promise.all([p.waitForEvent("download", { timeout: 90000 }), p.locator("[data-formato=png]").click()]);
        await d.saveAs(path.join(dir, "lamina-restaurante.png"));
      } catch (e) {
        textos.push(`lámina: SIN DESCARGA (${e.name})`);
      }
    } else {
      const nombres = Object.keys(ENLACES);
      const i = (["escritorio", "celular", "acostado"].indexOf(tn) * 2 + (modo === "dark" ? 1 : 0)) % nombres.length;
      const plantilla = nombres[i];
      await p.goto(`${BASE}/mapa?${ZONA}&${ENLACES[plantilla]}&ver=meta`);
      await conectado(p);
      await p.locator(".meta-suma").waitFor({ timeout: 120000 }).catch(() => {});
      await quieto(p, 8000);
      await foto(plantilla);
      await suma(plantilla);
      for (const c of await p.locator(".meta-criterios li").all()) textos.push(`  ${(await c.innerText()).replace(/\s+/g, " ")}`);
    }
    textos.push(`${tn} ${modo} errores: ${errores.length ? errores.join(" | ") : "ninguno"}`);
  });

  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n") + "\n");
  await browser.close();
})();
