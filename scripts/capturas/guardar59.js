// Mapas guardados (sesión 59b): guardar desde /buscador y /mapa, la lista y abrirlos.
//   node guardar59.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "guardar59");
  const { browser, estado } = await iniciarSinIds();
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const di = (...x) => console.log(tn, modo, ...x);
    const foto = (n) => p.screenshot({ path: path.join(dir, `${n}-${tn}-${modo}.png`) });
    p.on("pageerror", (e) => di("ERROR", String(e)));
    p.on("console", (m) => { if (m.type() === "error") di("CONSOLA", m.text(), JSON.stringify(m.location())); });
    await p.goto(BASE + "/buscador?zona=mun:14120&que=donde_poner&rubro=floreria&minimo=4000", { timeout: 120000 });
    await conectado(p);
    await p.waitForSelector(".tabla-ligada", { timeout: 90000 });
    await quieto(p, 3000);
    await p.locator("#guardar-respuesta").click();
    await p.waitForTimeout(400);
    await foto("1-papel");
    await p.locator("#guardar_mapa_form input[type=text]").fill(`Florerías ${tn} ${modo}`);
    await p.locator("#guardar_mapa_form button").click();
    await p.waitForSelector("#guardar-abierto", { timeout: 20000 });
    await quieto(p, 800);
    di("abierto:", await p.locator("#guardar-abierto").innerText(), p.url());
    await foto("2-guardado");
    await p.goto(BASE + "/mapa?zona=mun:14120&censo=pobtot&municipios=1", { timeout: 120000 });
    await conectado(p);
    await quieto(p, 4000);
    if (tn !== "escritorio") await p.locator(".charola-boton").click().catch((e) => di(String(e)));
    await p.waitForTimeout(400);
    await foto("3-mapa");
    await p.locator("[popovertarget=guardar-mapa]:visible").first().click();
    await p.locator("#guardar_mapa_form button").click();
    await p.waitForSelector("#guardar-abierto", { timeout: 20000 });
    di("mapa:", await p.locator("#guardar-abierto").innerText(), p.url());
    await p.goto(BASE + "/mapas", { timeout: 120000 });
    await conectado(p);
    await p.locator(".mapa-opciones summary").first().click();
    await p.waitForTimeout(300);
    await foto("4-lista");
    di("ancho de más:", await p.evaluate(() => document.documentElement.scrollWidth - innerWidth));
    await p.locator("#mapas-mios .lista-enlace", { hasText: `Florerías ${tn} ${modo}` }).first().click();
    await p.waitForSelector(".tabla-ligada", { timeout: 90000 });
    di("reabierto:", p.url(), await p.locator("#zonas-cuenta").innerText());
    await p.close();
  });
  await browser.close();
  console.log(dir);
})();
