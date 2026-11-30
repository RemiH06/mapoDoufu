// El console.error de MapLibre que sale salteado en las capturas (sesión 29):
// abre varias veces las vistas con plano y guarda mensaje, pila y URL de cada
// error, no solo "Error". En textos.md.
//
//   node errores29.js <corrida> [vueltas]
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const VISTAS = [
  ["buscador", "/buscador?q=" + encodeURIComponent("dónde poner una papelería en Zapopan")],
  ["perfil", "/perfil?zona=mun:14039"],
  ["accesibilidad", "/accesibilidad?zona=mun:14039&modo=pie&umbral=15"],
  ["logistica", "/logistica"],
  ["sesion", "/sesiones/2"],
  ["mapa", "/mapa?zona=mun:14039&censo=pobtot&como=km2&ver=coropleta"],
];

(async () => {
  const [corrida = "errores29", vueltas = "3"] = process.argv.slice(2);
  const dir = carpeta(corrida);
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  let paginas = 0;

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (let v = 0; v < +vueltas; v++) {
      for (const [nombre, ruta] of VISTAS) {
        const p = await ctx.newPage();
        paginas++;
        const fallas = [];
        // Lo que no llega: mosaicos, fuentes, estilos.
        // Cada pedazo del mapa base por su rango: si uno falla, ¿se vuelve a pedir y llega?
        const rangos = new Map();
        const rango = (r) => r.headers()["range"] || "";
        p.on("requestfailed", (r) => {
          fallas.push(`red: ${r.failure()?.errorText} ${r.url()} ${rango(r)}`);
          if (r.url().includes("pmtiles")) rangos.set(rango(r), (rangos.get(rango(r)) || "") + "F");
        });
        p.on("requestfinished", (r) => { if (r.url().includes("pmtiles")) rangos.set(rango(r), (rangos.get(rango(r)) || "") + "ok") });
        p.on("close", () => {
          const fallidos = [...rangos].filter(([, v]) => v.includes("F"));
          if (fallidos.length) textos.push(`### ${nombre} ${tn} ${modo} vuelta ${v}: rangos que fallaron y qué pasó después\n` + fallidos.map(([k, x]) => `${k} ${x}`).join("\n"));
        });
        p.on("response", (r) => { if (r.status() >= 400) fallas.push(`http ${r.status()} ${r.url()}`) });
        p.on("console", async (m) => {
          if (m.type() !== "error") return;
          const detalle = await Promise.all(m.args().map((a) => a.evaluate((x) =>
            x instanceof Error ? `${x.name}: ${x.message}\n${x.stack}` : typeof x === "object" ? JSON.stringify(x) : String(x)).catch(() => "?")));
          textos.push(`## ${nombre} ${tn} ${modo} vuelta ${v}\n${detalle.join("\n")}\n(${m.location().url}:${m.location().lineNumber})\n${fallas.slice(-5).join("\n")}`);
        });
        await p.goto(BASE + ruta);
        await conectado(p);
        await quieto(p, 6000);
        await p.close();
      }
    }
  });

  textos.unshift(`${paginas} páginas abiertas, ${textos.length} errores`);
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n") + "\n");
  await browser.close();
  console.log(dir);
})();
