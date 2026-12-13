// Sesión 59d: guardar un plan de /logistica, abrirlo, ver dos juntos y recalcularlos en uno.
//   node planes59.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const GDL = "paradas=20.6736,-103.344,d1;20.701,-103.376,3;20.642,-103.312,2,540-780;20.72,-103.31,4;20.61,-103.4,1&flota=van,2,100,8,1&jornada=8&servicio=10&rutas=1";
const ZAP = "paradas=20.7211,-103.3913,d1;20.75,-103.42,3;20.69,-103.43,2;20.735,-103.36,1&flota=moto,2,10,30,1&servicio=5&rutas=1";

(async () => {
  const dir = carpeta(process.argv[2] || "planes59");
  const { browser, estado } = await iniciarSinIds();
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const di = (...x) => console.log(tn, modo, ...x);
    const foto = (n) => p.screenshot({ path: path.join(dir, `${n}-${tn}-${modo}.png`), timeout: 120000 });
    const texto = async (s) => (await p.locator(s).innerText()).replace(/\s+/g, " ");
    p.on("pageerror", (e) => di("ERROR", String(e)));
    p.on("console", (m) => { if (m.type() === "error") di("CONSOLA", m.text(), JSON.stringify(m.location())); });
    const sello = `${tn} ${Date.now() % 100000}`;
    const guardar = async (plan, nombre) => {
      await p.goto(`${BASE}/logistica?${plan}`, { timeout: 120000 });
      await conectado(p);
      await p.waitForSelector("#hoja .sello", { timeout: 60000 });
      await quieto(p, 3000);
      await p.evaluate(() => document.getElementById("guardar-mapa").showPopover());
      await p.locator("#guardar_mapa_form input[type=text]").fill(nombre);
      await p.locator("#guardar_mapa_form button").click();
      await p.waitForSelector("#guardar-abierto", { timeout: 20000 });
      await p.evaluate(() => document.getElementById("guardar-mapa").hidePopover());
      return new URL(p.url()).searchParams.get("mapa");
    };
    const a = await guardar(GDL, `Centro ${sello}`);
    await foto("1-plan");
    di("plan:", p.url(), await texto("#hoja .resumen"));
    const b = await guardar(ZAP, `Norte ${sello}`);
    const combinar = async (cual) => {
      await p.goto(`${BASE}/mapas/combinar?a=${a}&b=${b}`, { timeout: 120000 });
      await conectado(p);
      await p.waitForSelector("#combinar-detalle", { timeout: 30000 });
      await p.locator(`input[name=modo][value=${cual}]`).check();
      await quieto(p, 800);
    };
    await combinar("juntos");
    di("juntos:", await texto("#combinar-detalle"));
    await p.locator("#combinar button.primario").click();
    await p.waitForURL(/\/logistica\/juntos/, { timeout: 60000 });
    await conectado(p);
    await p.waitForFunction(() => !document.querySelector("[phx-click=cancelar]") && document.querySelectorAll("#hoja dl").length === 2, null, { timeout: 90000 });
    await quieto(p, 5000);
    await foto("2-juntos");
    di("hoja:", await texto("#hoja .lista"), "tintas:", JSON.stringify(await p.evaluate(() => [...document.querySelectorAll(".marca-parada .pin")].map((e) => e.getAttribute("style")))));
    di("ancho de más:", await p.evaluate(() => document.documentElement.scrollWidth - innerWidth));
    await combinar("recalcular");
    await p.locator("input[name='elegido[opciones]'][value=a]").check();
    await quieto(p, 500);
    await p.screenshot({ path: path.join(dir, `3-recalcular-${tn}-${modo}.png`), fullPage: true });
    di("recalcular:", await texto("#combinar-detalle"));
    await p.locator("#combinar button.primario").click();
    await p.waitForURL(/\/logistica\?/, { timeout: 60000 });
    await conectado(p);
    await p.waitForSelector("#hoja .sello", { timeout: 90000 });
    await quieto(p, 4000);
    await foto("4-recalculado");
    di("recalculado:", await texto("#hoja .resumen"));
    await p.close();
  });
  await browser.close();
  console.log(dir);
})();
