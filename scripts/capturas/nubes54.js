// Las nubes de ERA5 en la sombra del 3D: la misma ciudad a mediodía en junio (cielo más
// cubierto) y en diciembre, y en junio a las 18 h (más nubes aún), con la frase de la leyenda.
// Junta los errores de la página y de la consola.
//
//   TAM=escritorio CIUDADES=gdl node nubes54.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const TODAS = [
  ["gdl", "mun:14039"],
  ["tijuana", "mun:02004"],
];
const MAPA = process.env.CIUDADES ? TODAS.filter(([n]) => process.env.CIUDADES.split(",").includes(n)) : TODAS;
const HORAS = [["Invierno", "720", "dic_12"], ["Verano", "720", "jun_12"], ["Verano", "1080", "jun_18"]];

(async () => {
  const dir = carpeta(process.argv[2] || "nubes54");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, zona] of MAPA) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre} ${tn} ${modo}: ${e}`));
      p.on("console", (m) => { if (m.type() === "error") textos.push(`## consola ${nombre} ${tn} ${modo}: ${m.text()} ${JSON.stringify(m.location())}`) });
      await p.goto(`${BASE}/mapa?zona=${zona}&ver=calle`, { timeout: 180000 });
      await conectado(p);
      await quieto(p, 5000);
      // El botón acerca al zoom 15 e inclina el plano; la rueda acerca más, donde hay sombra.
      await p.getByRole("button", { name: "Edificios en 3D" }).click();
      await quieto(p, 15000);
      const caja = await p.locator(".maplibregl-canvas").boundingBox();
      await p.mouse.move(caja.x + caja.width / 2, caja.y + caja.height / 2);
      await p.mouse.wheel(0, -600);
      await quieto(p, 12000);
      for (const [temporada, minuto, hora] of HORAS) {
        await p.locator("#calle_sol_form label", { hasText: temporada }).click();
        await quieto(p, 3000);
        await p.locator("#calle_sol_minuto").fill(minuto);
        await quieto(p, 6000);
        await p.screenshot({ path: path.join(dir, `${nombre}-${hora}-${tn}-${modo}.png`) });
        textos.push(`## ${nombre} ${hora} ${tn} ${modo}: ${await p.locator("#calle_clima_ahora").innerText().catch(() => "sin frase")}`);
      }
      await p.close();
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos);
})();
