// El acetato "Zonas candidatas" de /mapa (sesión 59b): del buscador al mapa, la tabla
// ligada en la cinta y la descarga sin lo oculto.
//   node zonas59.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "zonas59");
  const { browser, estado } = await iniciarSinIds();
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const di = (...x) => console.log(tn, modo, ...x);
    const foto = (n) => p.screenshot({ path: path.join(dir, `${n}-${tn}-${modo}.png`) });
    p.on("pageerror", (e) => di("ERROR", String(e)));
    p.on("console", (m) => { if (m.type() === "error") di("CONSOLA", m.text(), JSON.stringify(m.location())); });
    const dibujadas = () => p.evaluate(() => document.getElementById("mapa-tecnico").acetatosMapo().zonas?.geojson.features.length);

    await p.goto(BASE + "/buscador?zona=mun:14120&que=donde_poner&rubro=floreria&minimo=4000", { timeout: 120000 });
    await conectado(p);
    await p.waitForSelector(".tabla-ligada", { timeout: 90000 });
    const enBuscador = await p.locator("#zonas-cuenta").innerText();
    await foto("0-buscador");
    await p.locator("#al-mapa").click();
    await p.waitForSelector("#cinta-zonas .tabla-ligada", { timeout: 90000 });
    await quieto(p, 4000);
    di("igual que en el buscador:", enBuscador === (await p.locator("#zonas-cuenta").innerText()), enBuscador);
    di("dibujadas:", await dibujadas(), p.url());
    await foto("1-mapa");

    const casillas = p.locator("#cinta-zonas tbody input[type=checkbox]");
    await casillas.nth(0).check();
    await casillas.nth(1).check();
    await quieto(p, 1500);
    await foto("2-elegidas");
    await p.locator('#cinta-zonas .tabla-acciones button:has-text("Ocultar")').click();
    await quieto(p, 800);
    di("ocultas:", await p.locator("#zonas-cuenta").innerText(), p.url());

    // Del plano a la tabla: se toca donde hay plano hasta dar con una candidata.
    const elegidas = () => p.locator("#cinta-zonas tr.elegida").evaluateAll((f) => f.map((x) => x.id));
    const hueco = await p.evaluate(() => {
      const puntos = [];
      for (let y = 60; y < innerHeight; y += 8) for (let x = 20; x < innerWidth; x += 8)
        if (document.elementFromPoint(x, y)?.classList.contains("maplibregl-canvas")) puntos.push([x, y]);
      return puntos;
    });
    for (let i = 0; i < hueco.length && !(await elegidas()).length; i += 5) {
      await p.mouse.click(...hueco[(i * 37) % hueco.length]);
      await p.waitForTimeout(250);
    }
    di("desde el plano:", await elegidas(), await p.locator(".maplibregl-popup").first().innerText().catch(() => "sin ficha"));
    await quieto(p, 800);
    await foto("2b-plano");

    await p.locator('#criterios_form [name="criterios[minimo]"]').fill("6000");
    await p.waitForFunction(() => /c_minimo=6000/.test(location.href), null, { timeout: 30000 });
    await quieto(p, 3000);
    di("con mínimo 6000:", await p.locator("#zonas-cuenta").innerText(), "dibujadas:", await dibujadas());

    if (tn === "escritorio") {
      await p.locator("#abrir-lamina").click();
      await p.waitForTimeout(1500);
      await p.locator("#pestana-datos").click();
      await p.waitForTimeout(500);
      const lista = () => p.locator("[data-lista-datos]").innerText();
      di("datos sin lo oculto:", JSON.stringify(await lista()));
      await foto("3-datos");
      await p.locator("[name=formato_datos][value=csv]").check();
      const baja = async (n) => {
        const [d] = await Promise.all([p.waitForEvent("download", { timeout: 60000 }), p.locator("[data-bajar-datos]").click()]);
        await d.saveAs(path.join(dir, n));
      };
      await baja("sin-oculto.zip");
      await p.locator("[name=incluir_oculto]").check();
      di("con lo oculto:", JSON.stringify(await lista()));
      await baja("con-oculto.zip");
      await p.locator("[data-cerrar]").click();
      await p.locator("#cinta-zonas .asa").count();
      await p.locator("#citar-zonas").click();
      di("cita:", (await p.locator("#cita-zonas").innerText()).slice(0, 400));
    }
    await p.reload({ timeout: 120000 });
    await conectado(p);
    await p.waitForSelector("#cinta-zonas .tabla-ligada", { timeout: 90000 });
    await quieto(p, 3000);
    di("recargado:", await p.locator("#zonas-cuenta").innerText());
    di("ancho de más:", await p.evaluate(() => document.documentElement.scrollWidth - innerWidth));
    await p.locator("#cinta-zonas [phx-click=quitar_zonas]").click();
    await quieto(p, 800);
    di("quitado:", await p.evaluate(() => document.getElementById("mapa-tecnico").acetatosMapo().zonas), p.url());
    await p.locator("#cinta-zonas [popovertarget=menu-rubros-mapa]").click();
    await p.locator("#menu-rubros-mapa input").fill("farmacia");
    await p.waitForTimeout(300);
    await foto("4-menu");
    await p.keyboard.press("Enter");
    await p.waitForSelector("#cinta-zonas .tabla-ligada", { timeout: 90000 });
    di("farmacias:", await p.locator("#zonas-cuenta").innerText(), p.url());
    await p.close();
  });
  await browser.close();
  console.log(dir);
})();
