// Sesión 59c: combinar dos mapas guardados. Guarda una respuesta del buscador y un mapa, los
// agrega y los cruza, y abre los dos resultados.
//   node combinar59.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "combinar59");
  const { browser, estado } = await iniciarSinIds();
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const di = (...x) => console.log(tn, modo, ...x);
    const foto = (n) => p.screenshot({ path: path.join(dir, `${n}-${tn}-${modo}.png`), timeout: 120000 });
    p.on("pageerror", (e) => di("ERROR", String(e)));
    p.on("console", (m) => { if (m.type() === "error") di("CONSOLA", m.text(), JSON.stringify(m.location())); });
    const sello = `${tn} ${modo} ${Date.now() % 100000}`;
    const guardar = async (ruta, nombre, listo) => {
      await p.goto(BASE + ruta, { timeout: 120000 });
      await conectado(p);
      if (listo) await p.waitForSelector(listo, { timeout: 90000 });
      await quieto(p, 3000);
      await p.evaluate(() => document.getElementById("guardar-mapa").showPopover());
      await p.locator("#guardar_mapa_form input[type=text]").fill(nombre);
      await p.locator("#guardar_mapa_form button").click();
      await p.waitForSelector("#guardar-abierto", { timeout: 20000 });
      return new URL(p.url()).searchParams.get("mapa");
    };
    const a = await guardar("/buscador?zona=mun:14120&que=donde_poner&rubro=floreria&minimo=4000", `Florerías ${sello}`, ".tabla-ligada");
    const b = await guardar("/mapa?zona=mun:14039&servicio=centro_salud&modo=pie&umbral=15&riesgos=retc&cerca=1000&ver=servicios", `Salud ${sello}`);
    await p.goto(`${BASE}/mapas/combinar?a=${a}&b=${b}`, { timeout: 120000 });
    await conectado(p);
    await p.waitForSelector("#combinar-detalle", { timeout: 30000 });
    await foto("1-agregar");
    di("agregar:", (await p.locator("#combinar-detalle").innerText()).replace(/\s+/g, " "));
    await p.locator("input[name=zona][value=juntas]").check();
    await p.locator("#combinar button.primario").click();
    await p.waitForURL(/\/mapa\?/, { timeout: 60000 });
    await conectado(p);
    await quieto(p, 8000);
    await foto("2-agregado");
    di("agregado:", p.url());
    await p.goto(`${BASE}/mapas/combinar?a=${a}&b=${b}`, { timeout: 120000 });
    await conectado(p);
    await p.waitForSelector("#combinar-detalle", { timeout: 30000 });
    await p.locator("input[name=modo][value=cruzar]").check();
    await p.locator("input[name=zona][value=juntas]").check();
    await p.locator("select[name='lado[3]']").selectOption("lejos");
    await quieto(p, 800);
    di("cruzar:", (await p.locator("#combinar-detalle").innerText()).replace(/\s+/g, " "));
    await p.screenshot({ path: path.join(dir, `3-cruzar-${tn}-${modo}.png`), fullPage: true });
    di("ancho de más:", await p.evaluate(() => document.documentElement.scrollWidth - innerWidth));
    await p.locator("#combinar button.primario").click();
    await p.waitForURL(/\/mapa\?/, { timeout: 60000 });
    await conectado(p);
    await p.waitForSelector(".meta-criterios", { timeout: 60000 });
    await quieto(p, 5000);
    await foto("4-cruce");
    di("cruce:", p.url(), (await p.locator(".meta-resultado").innerText()).replace(/\s+/g, " "));
    await p.locator(".meta-prender").nth(1).click();
    await quieto(p, 1500);
    di("sin el segundo:", await p.locator(".meta-suma").innerText(), p.url().includes("meta_fuera=c_b"));
    await p.close();
  });
  await browser.close();
  console.log(dir);
})();
