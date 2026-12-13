// Tabla de zonas candidatas ligada al plano (sesión 59): elegir en la tabla,
// elegir en el plano, ocultar, "Oculto" desplegado y el enlace.
//   node tabla59.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "tabla59");
  const { browser, estado } = await iniciarSinIds();
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const di = (...x) => console.log(tn, modo, ...x);
    const foto = (n) => p.screenshot({ path: path.join(dir, `${n}-${tn}-${modo}.png`) });
    const cuenta = () => p.locator("#zonas-cuenta").innerText();
    const elegidas = () => p.locator(".tabla-ligada tr.elegida").evaluateAll((t) => t.map((x) => x.id));
    p.on("pageerror", (e) => di("ERROR", String(e)));
    p.on("console", (m) => { if (m.type() === "error") di("CONSOLA", m.text(), JSON.stringify(m.location())); });
    await p.goto(BASE + "/buscador?zona=mun:14120&que=donde_poner&rubro=floreria", { timeout: 120000 });
    await conectado(p);
    await p.waitForSelector(".tabla-ligada", { timeout: 90000 });
    await quieto(p, 5000);
    di(await cuenta());
    // De la tabla al plano
    for (const n of [0, 1, 2]) await p.locator(".tabla-ligada tbody label").nth(n).click();
    await quieto(p, 3000);
    di("tabla:", await elegidas());
    await foto("1-tabla");
    await p.locator("[phx-click=tabla_soltar], .tabla-acciones button").nth(1).click();
    await quieto(p, 800);
    // Del plano a la tabla: se busca una candidata a la vista
    const hueco = await p.evaluate(() => {
      const puntos = [];
      for (let y = 60; y < innerHeight; y += 14) for (let x = 20; x < innerWidth; x += 14)
        if (document.elementFromPoint(x, y)?.classList.contains("maplibregl-canvas")) puntos.push([x, y]);
      return puntos;
    });
    let tocada = null;
    for (let i = 0; i < hueco.length && !tocada; i += 7) {
      const [x, y] = hueco[(i * 37) % hueco.length];
      await p.mouse.click(x, y);
      await p.waitForTimeout(350);
      if ((await elegidas()).length) tocada = [x, y];
    }
    await quieto(p, 1500);
    const ids = await elegidas();
    di("plano:", tocada, ids);
    if (ids[0]) di("a la vista:", await p.evaluate((id) => {
      const r = document.getElementById(id).getBoundingClientRect(), c = document.querySelector(".respuesta").getBoundingClientRect();
      return r.top >= c.top && r.bottom <= c.bottom;
    }, ids[0]));
    await foto("2-plano");
    // Ocultar lo elegido y otra
    await p.locator(".tabla-ligada tbody label").nth(0).click();
    await p.locator(".tabla-acciones button").first().click();
    await quieto(p, 1500);
    di(await cuenta(), "foco:", await p.evaluate(() => document.activeElement.id));
    await p.locator(".ocultas-titulo").click();
    await quieto(p, 1500);
    await p.locator(".ocultas").scrollIntoViewIfNeeded();
    await foto("3-oculto");
    di(p.url());
    // El enlace regresa lo mismo
    await p.goto(p.url(), { timeout: 120000 });
    await conectado(p);
    await p.waitForSelector(".ocultas", { timeout: 90000 });
    di("enlace:", await cuenta());
    // Teclado
    await p.locator("#zonas-todas").focus();
    await p.keyboard.press("Space");
    await quieto(p, 1000);
    di("todas con teclado:", (await elegidas()).length);
    await p.close();
  });
  await browser.close();
  console.log(dir);
})();
