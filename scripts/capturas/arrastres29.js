// Arrastres de la sesión 29: el 3x3 en oscuro, la cinta con dos indicadores
// ahora que es columna (cuánto mide y si se recorre), la escala propia de
// Servicios y las zonas fijas de /riesgos en el enlace.
//
//   node arrastres29.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const ZMG = "zona=zm:14.1.01";
const CASOS = [
  ["bivariado", `/mapa?${ZMG}&censo=vph_inter&como=pct&censo2=graproes&ver=coropleta`],
  ["circulos", `/mapa?${ZMG}&censo=vph_inter&como=pct&censo2=pobtot&esc=ylgnbu:cuantiles:5&ver=coropleta`],
  ["servicios", `/mapa?zona=mun:14039&servicio=centro_salud&modo=pie&umbral=15&ver=servicios`],
  ["servicios-viridis", `/mapa?zona=mun:14039&servicio=centro_salud&modo=pie&umbral=15&sesc=viridis:cuantiles:5&ver=servicios`],
  ["riesgos-fijas", `/riesgos?zona=mun:14039&cerca=1000&vista=matriz&fijas=mun:14120~mun:14098`],
];

(async () => {
  const dir = carpeta(process.argv[2] || "arrastres29");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta] of CASOS) {
      if (tn !== "escritorio" && !["bivariado", "circulos"].includes(nombre)) continue;
      const p = await ctx.newPage();
      const errores = [];
      p.on("pageerror", (e) => errores.push(String(e)));
      p.on("console", (m) => { if (m.type() === "error") errores.push(m.text()) });
      await p.goto(BASE + ruta, { timeout: 120000 });
      await conectado(p);
      await quieto(p, nombre === "riesgos-fijas" ? 20000 : 9000);
      await p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
      // La cinta en columna: su alto contra el de la ventana y si se recorre.
      const medida = await p.evaluate(() => {
        const c = document.querySelector(".cinta:not([hidden]), [id^=cinta-]:not([hidden])");
        return c && { alto: Math.round(c.scrollHeight), visible: Math.round(c.clientHeight), ventana: innerHeight };
      });
      textos.push(`${nombre} ${tn} ${modo}: cinta ${JSON.stringify(medida)}`);
      if (nombre === "riesgos-fijas") textos.push(`  filas: ${(await p.locator("#matriz tr .cotejo-zona").allInnerTexts()).join(" | ")}\n  url: ${decodeURIComponent(p.url())}`);
      if (errores.length) textos.push(`## errores ${nombre} ${tn} ${modo}\n` + errores.join("\n"));
      await p.close();
    }
  });

  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir);
})();
