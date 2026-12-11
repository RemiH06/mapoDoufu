// Sesión 56: "En transporte público" en Servicios, revisado en producción sin cuenta. Por
// zona: la cinta y la tabla en transporte y a pie, para comparar; un municipio sin GTFS
// (dice por qué no se calcula). Junta textos, errores de página y de consola.
//
//   MAPO_URL=https://mapo.remlam.dev node servicios56.js <corrida>
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, porCadaVista, carpeta } = require("./comun");

const ZONAS = (process.env.ZONA || "mun:01001,mun:14120,mun:09015,mun:01002").split(",");

(async () => {
  const dir = carpeta(process.argv[2] || "servicios56");
  const browser = await chromium.launch();
  const textos = [];
  const anota = (t) => textos.push(t);
  await porCadaVista(browser, undefined, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const v = `${tn}-${modo}`;
    p.on("pageerror", (e) => anota(`## error ${v}: ${e}`));
    p.on("console", (m) => { if (m.type() === "error") anota(`## consola ${v}: ${m.text()}`) });
    for (const zona of ZONAS) {
      for (const como of ["tp", "pie"]) {
        const nombre = `${zona.replace(":", "")}-${como}-${v}`;
        await p.goto(`${BASE}/mapa?zona=${zona}&servicio=hospital_publico&modo=${como}&umbral=30&ver=servicios&stabla=lista`,
                     { timeout: 180000 });
        await conectado(p);
        await quieto(p, 8000);
        const cinta = p.locator("#cinta-servicios");
        const sel = await p.locator('#servicios_capa_form select[name$="[modo]"] option:checked').innerText()
          .catch(() => "sin select");
        anota(`## ${nombre} · cómo se llega: ${sel}`);
        anota((await cinta.innerText().catch(() => "sin cinta")).replace(/\n+/g, " / ").slice(0, 2500));
        await p.screenshot({ path: path.join(dir, `${nombre}.png`), fullPage: false });
      }
    }
  });
  await browser.close();
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  console.log(`listo: ${dir}`);
})();
