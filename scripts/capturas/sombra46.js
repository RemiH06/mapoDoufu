// Sesión 46: la sombra de los edificios en 3D (Three.js, mapa de sombras) y el viento de ERA5.
// Prende los edificios con su botón, se acerca un paso, prende el viento y captura diciembre a
// las 9 h, junio a las 12 h y diciembre a las 15 h, cambiadas con el selector. Junta los errores
// de la página y de la consola, las leyendas, el enlace y lo que tarda leer las huellas.
//
//   node sombra46.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

// CIUDADES=gdl,tijuana recorta la corrida: el Chromium de Playwright dibuja por software, y
// con la sombra y el viento cada vista tarda minutos.
const TODAS = [
  ["gdl", "/mapa?zona=mun:14039&ver=calle"],
  ["cuauhtemoc", "/mapa?zona=mun:09015&ver=calle"],
  ["tijuana", "/mapa?zona=mun:02004&ver=calle"],
];
const MAPA = process.env.CIUDADES ? TODAS.filter(([n]) => process.env.CIUDADES.split(",").includes(n)) : TODAS;

(async () => {
  const dir = carpeta(process.argv[2] || "sombra46");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta] of MAPA) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e}`));
      p.on("console", (m) => { if (m.type() === "error") textos.push(`## consola ${nombre} ${tn} ${modo}: ${m.text()}`) });
      await p.goto(BASE + ruta, { timeout: 180000 });
      await conectado(p);
      await quieto(p, 4000);
      if (await p.locator("#calle_sol_form").count()) textos.push(`## selector sin 3D: ${nombre}`);
      await p.getByRole("button", { name: "Edificios en 3D" }).click();
      await p.locator("#calle_sol_form").waitFor({ timeout: 60000 }).catch(() => textos.push(`## sin selector: ${nombre}`));
      await quieto(p, 6000);
      const plano = await p.locator("#mapa-tecnico").boundingBox();
      await p.mouse.move(plano.x + plano.width * 0.6, plano.y + plano.height * 0.5);
      await p.mouse.wheel(0, -300);
      await quieto(p, 12000);
      await p.screenshot({ path: path.join(dir, `${nombre}-dic09-${tn}-${modo}.png`) });
      await p.getByRole("button", { name: "Viento", exact: true }).click();
      await quieto(p, 5000);
      await p.screenshot({ path: path.join(dir, `${nombre}-dic09-viento-${tn}-${modo}.png`) });
      textos.push(`## leyenda ${nombre} ${tn} ${modo}\n` + await p.locator("#cinta-calle").innerText().catch(() => ""));
      for (const hora of (process.env.HORAS || "jun_12,dic_15").split(",")) {
        await p.locator("#calle_sol_form select").selectOption(hora);
        await quieto(p, 5000);
        await p.screenshot({ path: path.join(dir, `${nombre}-${hora}-viento-${tn}-${modo}.png`) });
      }
      textos.push(`## enlace ${nombre} ${tn} ${modo}: ${p.url()}`);
      textos.push(`## cálculo ${nombre} ${tn} ${modo}: ${JSON.stringify(await p.evaluate(() =>
        performance.getEntriesByName("mapo:sombra").map((m) => ({ms: Math.round(m.duration), ...m.detail}))))}`);
      const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
      if (lateral > 0) textos.push(`## scroll lateral ${lateral}px: ${nombre} ${tn} ${modo}`);
      await p.close();
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|consola|sin|selector|scroll|cálculo)/.test(t)));
})();
