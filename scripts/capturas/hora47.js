// La hora de los edificios en 3D: el interruptor de verano e invierno, la barra de la salida a la
// puesta del sol, la hora a mano, el botón que recorre el día (captura a medio camino y al
// final), el paso a invierno ya de noche (la hora se recorta a la puesta) y la leyenda con la
// temperatura y el viento de ERA5.
// Junta los errores de la página y de la consola, las leyendas y el enlace.
//
//   CIUDADES=gdl node hora47.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const TODAS = [
  ["gdl", "/mapa?zona=mun:14039&ver=calle"],
  ["tijuana", "/mapa?zona=mun:02004&ver=calle"],
];
const MAPA = process.env.CIUDADES ? TODAS.filter(([n]) => process.env.CIUDADES.split(",").includes(n)) : TODAS;

(async () => {
  const dir = carpeta(process.argv[2] || "hora47");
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
      // El botón acerca al zoom 15 e inclina el plano: ahí hay sombra.
      await p.getByRole("button", { name: "Edificios en 3D" }).click();
      await p.locator("#calle_sol_form").waitFor({ timeout: 60000 }).catch(() => textos.push(`## sin barra: ${nombre}`));
      await quieto(p, 12000);
      await p.getByRole("button", { name: "Viento", exact: true }).click();
      await quieto(p, 3000);
      // Verano a las 7:30, a mano.
      await p.locator("#calle_sol_form label", { hasText: "Verano" }).click();
      await quieto(p, 3000);
      await p.locator("#calle_sol_minuto").fill("450");
      await quieto(p, 6000);
      textos.push(`## barra ${nombre} ${tn} ${modo}: ${await p.locator("#calle_sol_minuto").evaluate((r) => `${r.min} a ${r.max}`)} · ${await p.locator("[data-dia]").innerText()}`);
      await p.screenshot({ path: path.join(dir, `${nombre}-jun0730-${tn}-${modo}.png`) });
      textos.push(`## leyenda ${nombre} ${tn} ${modo}\n` + await p.locator("#calle_sol_form").evaluate((f) => f.parentElement.innerText).catch(() => ""));
      textos.push(`## enlace a mano ${nombre} ${tn} ${modo}: ${p.url()}`);
      // Recorrer el día: a medio camino y al final (el botón no sale con movimiento reducido).
      const boton = p.getByRole("button", { name: "Recorrer el día" });
      if (await boton.isVisible()) {
        await boton.click();
        await p.waitForTimeout(3000);
        textos.push(`## recorriendo ${nombre} ${tn} ${modo}: ${await p.locator("[data-reloj]").innerText()} · ${await p.locator("#calle_clima_ahora").innerText()}`);
        await p.screenshot({ path: path.join(dir, `${nombre}-recorriendo-${tn}-${modo}.png`) });
        await p.getByRole("button", { name: "Recorrer el día" }).waitFor({ timeout: 120000 }).catch(() => textos.push(`## no terminó: ${nombre}`));
        await quieto(p, 4000);
        textos.push(`## al terminar ${nombre} ${tn} ${modo}: ${await p.locator("[data-reloj]").innerText()} ${p.url()}`);
        await p.screenshot({ path: path.join(dir, `${nombre}-fin-${tn}-${modo}.png`) });
        await p.locator("#calle_sol_form label", { hasText: "Invierno" }).click();
        await quieto(p, 4000);
        textos.push(`## invierno ya de noche ${nombre} ${tn} ${modo}: ${await p.locator("[data-reloj]").innerText()} ${p.url()}`);
        await p.screenshot({ path: path.join(dir, `${nombre}-invierno-${tn}-${modo}.png`) });
      } else textos.push(`## sin botón de recorrer: ${nombre} ${tn} ${modo}`);
      const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
      if (lateral > 0) textos.push(`## scroll lateral ${lateral}px: ${nombre} ${tn} ${modo}`);
      await p.close();
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|consola|sin|no terminó|scroll)/.test(t)));
})();
