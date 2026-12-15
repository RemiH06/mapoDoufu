// Mapas ligados (sesión 61): ligar, cambiar el original, traer, tocar lo propio y volver.
//   node seguir61.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "seguir61");
  const { browser, estado } = await iniciarSinIds();
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const di = (...x) => console.log(tn, modo, ...x);
    const foto = (n) => p.screenshot({ path: path.join(dir, `${n}-${tn}-${modo}.png`) });
    p.on("pageerror", (e) => di("ERROR", String(e)));
    p.on("console", (m) => { if (m.type() === "error") di("CONSOLA", m.text(), JSON.stringify(m.location())); });
    const ir = async (url, ms = 3500) => { await p.goto(BASE + url, { timeout: 120000 }); await conectado(p); await quieto(p, ms); };
    const papel = async () => {
      if (tn !== "escritorio") await p.locator(".charola-boton").click().catch((e) => di(String(e)));
      await p.locator("[popovertarget=guardar-mapa]:visible").first().click();
      await p.waitForTimeout(400);
    };
    const cambiar = async () => { await p.locator("[phx-click=guardar_cambios]").click(); await quieto(p, 800); };
    const ancho = async (n) => di(n, "ancho de más:", await p.evaluate(() => document.documentElement.scrollWidth - innerWidth));
    const sinMapa = (u) => u.split("?")[1].split("&").filter((x) => !x.startsWith("mapa=")).join("&");

    const nombre = `Base ${tn} ${modo} ${Date.now() % 100000}`;
    await ir("/mapa?zona=mun:14120&censo=pobtot");
    await papel();
    await p.locator("#guardar_mapa_form input[type=text]").fill(nombre);
    await p.locator("#guardar_mapa_form button").click();
    await p.waitForSelector("#guardar-abierto", { timeout: 20000 });
    await quieto(p, 800);
    const original = new URL(p.url()).searchParams.get("mapa");

    await ir(`/mapas/${original}/seguir`, 800);
    await foto("1-seguir");
    await ancho("seguir");
    await p.locator("#seguir button.primario").click();
    await p.waitForURL(/\/mapa\?/, { timeout: 60000 });
    await conectado(p);
    await quieto(p, 3000);
    const ligado = new URL(p.url()).searchParams.get("mapa");
    di("ligado:", sinMapa(p.url()));

    // El original cambia: otro indicador y un acetato más.
    await ir(`/mapa?zona=mun:14120&censo=p_60ymas&municipios=1&mapa=${original}`);
    await papel();
    await cambiar();

    await ir("/mapas", 800);
    di("lista:", (await p.locator(`#mapa-${ligado}`).innerText()).replace(/\n+/g, " | "));
    await foto("2-lista");
    await ancho("lista");

    await p.locator(`#mapa-${ligado} .lista-enlace`).click();
    await p.waitForURL(/\/mapa\?/);
    await conectado(p);
    await quieto(p, 3500);
    await foto("3-aviso");
    await papel();
    await p.locator("#ligado-partes summary").click();
    await p.waitForTimeout(300);
    di("papel:", (await p.locator("#ligado").innerText()).replace(/\n+/g, " | "));
    await foto("4-papel");
    await p.locator("#ligado-cambios button").click();
    await p.waitForURL(/municipios=1/, { timeout: 30000 });
    await conectado(p);
    await quieto(p, 3500);
    di("traído:", sinMapa(p.url()));
    await foto("5-traido");

    // Tocar el censo en el ligado: queda propio, y se puede volver.
    await ir(`/mapa?zona=mun:14120&censo=pobtot&municipios=1&mapa=${ligado}`);
    await papel();
    await cambiar();
    await p.locator("#ligado-partes summary").click();
    await p.waitForTimeout(300);
    di("tocado:", (await p.locator("#ligado").innerText()).replace(/\n+/g, " | "));
    await foto("6-propia");
    await p.locator("#ligado-coropleta button").click();
    await p.waitForURL(/p_60ymas/, { timeout: 30000 });
    await conectado(p);
    await quieto(p, 2500);
    di("vuelto:", sinMapa(p.url()));

    // Sin el original.
    await ir("/mapas", 800);
    p.once("dialog", (d) => d.accept());
    await p.locator(`#mapa-${original} summary`).click();
    await p.locator(`#mapa-${original} [phx-click=borrar]`).click();
    await quieto(p, 1000);
    di("sin original:", (await p.locator(`#mapa-${ligado}`).innerText()).replace(/\n+/g, " | "));
    await p.close();
  });
  await browser.close();
  console.log(dir);
})();
