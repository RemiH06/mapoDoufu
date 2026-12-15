// Las tablas ligadas de /mapa (sesión 59e): los lugares de una meta y los municipios de
// Riesgos y de Servicios, en los dos sentidos, lo oculto y la descarga.
//   node tabla59e.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "tabla59e");
  const { browser, estado } = await iniciarSinIds();
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const di = (...x) => console.log(tn, modo, ...x);
    const foto = (n) => p.screenshot({ path: path.join(dir, `${n}-${tn}-${modo}.png`) });
    p.on("pageerror", (e) => di("ERROR", String(e)));
    p.on("console", (m) => { if (m.type() === "error") di("CONSOLA", m.text(), JSON.stringify(m.location())); });
    const texto = (sel) => p.locator(sel).first().innerText().catch(() => "no está");
    const datos = (id) => p.evaluate((i) => {
      const d = document.getElementById("mapa-tecnico").acetatosMapo()[i];
      return d && { elegidas: d.elegidas, ocultas: d.ocultas, tenues: d.tenues, elegible: d.elegible };
    }, id);
    // Toca el plano donde no hay papeles hasta que `listo` diga que pasó algo.
    const tocarHasta = async (listo) => {
      const hueco = await p.evaluate(() => {
        const puntos = [];
        for (let y = 60; y < innerHeight; y += 8) for (let x = 20; x < innerWidth; x += 8)
          if (document.elementFromPoint(x, y)?.classList.contains("maplibregl-canvas")) puntos.push([x, y]);
        return puntos;
      });
      for (let i = 0; i < hueco.length; i += 5) {
        const punto = hueco[(i * 37) % hueco.length];
        await p.mouse.click(...punto);
        await p.waitForTimeout(250);
        if (await listo()) return punto;
      }
      return null;
    };
    const ficha = () => texto(".maplibregl-popup");

    // --- Meta ---
    await p.goto(BASE + "/mapa?zona=zm:14.1.01&meta=escuela&meta_val=&ver=meta", { timeout: 120000 });
    await conectado(p);
    await p.waitForSelector("#lugares-cuenta", { timeout: 90000 });
    await quieto(p, 4000);
    di("meta:", await texto(".meta-suma"), "|", await texto("#lugares-cuenta"));
    di("encabezados:", JSON.stringify(await p.locator("#cinta-meta thead th").allInnerTexts()));
    di("primero:", JSON.stringify(await p.locator("#cinta-meta tbody tr").first().locator("td").allInnerTexts()));
    await foto("1-meta");
    await p.locator("#lugares-titulo").scrollIntoViewIfNeeded();
    const casillas = p.locator("#cinta-meta tbody input[type=checkbox]");
    await casillas.nth(0).check();
    await casillas.nth(1).check();
    await quieto(p, 1500);
    await p.locator("#lugares-cuenta").scrollIntoViewIfNeeded();
    await foto("2-meta-elegidas");
    await p.locator("#cinta-meta .tabla-acciones button").first().click();
    await quieto(p, 800);
    di("ocultas:", await texto("#lugares-cuenta"), p.url(), JSON.stringify(await datos("meta")));
    const elegida = () => p.locator("#cinta-meta tr.elegida").evaluateAll((f) => f.map((x) => x.id));
    const punto = await tocarHasta(async () => (await elegida()).length);
    di("desde el plano:", await elegida(), JSON.stringify(await ficha()));
    await quieto(p, 600);
    await foto("3-meta-plano");
    if (punto) {
      await p.mouse.click(...punto);
      await p.waitForTimeout(500);
      di("soltada:", await elegida(), "ficha:", await p.locator(".maplibregl-popup").count());
    }
    await p.locator("#cinta-meta thead button").last().click();
    await p.waitForTimeout(600);
    di("ordenada:", JSON.stringify(await p.locator("#cinta-meta tbody tr").first().locator("td").allInnerTexts()), p.url().includes("meta_orden"));
    await p.locator("#cinta-meta .ocultas-titulo").click();
    await quieto(p, 600);
    await p.locator("#lugares-ocultas").scrollIntoViewIfNeeded();
    await foto("4-meta-oculto");
    if (tn === "escritorio") {
      await p.locator("#abrir-lamina").click();
      await p.waitForTimeout(1500);
      await p.locator("#pestana-datos").click();
      await p.waitForTimeout(500);
      di("datos:", JSON.stringify(await texto("[data-lista-datos]")), await texto("[data-incluir-oculto]"));
      await p.locator("[data-cerrar]").click();
    }
    await p.reload({ timeout: 120000 });
    await conectado(p);
    await p.waitForSelector("#lugares-cuenta", { timeout: 90000 });
    await quieto(p, 2000);
    di("recargada:", await texto("#lugares-cuenta"), JSON.stringify(await datos("meta")));

    // --- Riesgos y Servicios ---
    for (const [n, url, boton] of [
      ["riesgos", "/mapa?zona=zm:14.1.01&riesgos=descargas,retc&tabla=1&ver=riesgos", "#ver-tabla-riesgos"],
      ["servicios", "/mapa?zona=zm:14.1.01&servicio=centro_salud&stabla=1&ver=servicios", "#ver-tabla-servicios"],
    ]) {
      await p.goto(BASE + url, { timeout: 120000 });
      await conectado(p);
      await p.waitForSelector("#matriz tbody input", { timeout: 90000 });
      await quieto(p, 4000);
      const caja = `#cinta-${n}`;
      di(n, await texto("#municipios-cuenta"), JSON.stringify(await datos("municipios")));
      await p.locator("#elegir-14120").check();
      await p.locator("#elegir-14098").check();
      await quieto(p, 1200);
      await p.locator("#municipios-cuenta").scrollIntoViewIfNeeded();
      await foto(`5-${n}-elegidos`);
      await p.locator(`${caja} .tabla-acciones button`).first().click();
      await quieto(p, 1200);
      di(n, "ocultos:", await texto("#municipios-cuenta"), p.url(), await p.locator("#matriz-14120").count());
      await foto(`6-${n}-ocultos`);
      const filas = () => p.locator("#matriz tr.elegida").evaluateAll((f) => f.map((x) => x.id));
      await tocarHasta(async () => (await filas()).length);
      di(n, "desde el plano:", await filas(), JSON.stringify((await ficha()).slice(0, 90)));
      await foto(`7-${n}-plano`);
      if (tn === "escritorio") {
        await p.locator("#abrir-lamina").click();
        await p.waitForTimeout(1500);
        await p.locator("#pestana-datos").click();
        await p.waitForTimeout(500);
        di(n, "datos:", JSON.stringify(await texto("[data-lista-datos]")), await texto("[data-incluir-oculto]"));
        await p.locator("[name=incluir_oculto]").check();
        di(n, "con lo oculto:", JSON.stringify(await texto("[data-lista-datos]")));
        await p.locator("[data-cerrar]").click();
        await p.locator("#vista-mapas").click();
        await quieto(p, 1500);
        await foto(`8-${n}-mapas`);
      }
      await p.locator(boton).click();
      await quieto(p, 600);
      di(n, "cerrada:", JSON.stringify(await datos("municipios")), p.url().includes("ocultos"));
    }
    di("ancho de más:", await p.evaluate(() => document.documentElement.scrollWidth - innerWidth));
    await p.close();
  });
  await browser.close();
  console.log(dir);
})();
