// Lo que ha pasado cerca en /riesgos y en el acetato "Riesgos" de /mapa (sesión 32,
// docs/producto/vista-riesgos.md): Puerto Vallarta a 100 km, en lista con los
// ciclones en el plano, en matriz, en mapas chicos y en /mapa. Revisa que no haya
// desplazamiento lateral.
//
//   node riesgos32.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const ZONA = "zona=mun:14067&cerca=1000&alrededor=100";
const VISTAS = [
  ["lista", `/riesgos?${ZONA}&vista=lista&peligro=ciclones`, "#riesgos-resultado"],
  ["declaratorias", `/riesgos?${ZONA}&vista=lista&peligro=declaratorias`, "#riesgos-resultado"],
  ["matriz", `/riesgos?${ZONA}&vista=matriz`, "#riesgos-resultado"],
  ["mapas", `/riesgos?${ZONA}&vista=mapas`, "#riesgos-resultado"],
  ["mapa", `/mapa?${ZONA}&riesgos=sismos,volcanes,ciclones,declaratorias&ver=riesgos`, "#cinta-riesgos .cinta-fuentes"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "riesgos32");
  const { browser, estado } = await iniciarSinIds();
  const errores = [];
  const notas = [];

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    p.on("pageerror", (e) => errores.push(`${tn} ${modo}: ${e.message}`));
    for (const [nombre, ruta, espera] of VISTAS) {
      await p.goto(BASE + ruta, { timeout: 120000 });
      await conectado(p);
      await p.waitForSelector(espera, { timeout: 180000 });
      await quieto(p, 6000);
      if (nombre === "lista") {
        const grupo = p.getByText("Lo que ha pasado cerca").first();
        await grupo.scrollIntoViewIfNeeded().catch(() => {});
      }
      if (nombre === "declaratorias") {
        await p.locator("#lista-declaratorias summary").click().catch(() => {});
        await p.locator("#lista-declaratorias").scrollIntoViewIfNeeded().catch(() => {});
        await quieto(p, 600);
      }
      const lateral = await p.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
      if (lateral > 0) errores.push(`${tn} ${modo} ${nombre}: desplazamiento lateral de ${lateral} px`);
      await p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
      if (tn === "escritorio" && modo === "light" && nombre === "lista")
        notas.push(await p.locator("#riesgos-resultado").innerText());
    }
    await p.close();
  });

  await browser.close();
  console.log(notas.join("\n").slice(0, 6000));
  console.log(errores.length ? "ERRORES:\n" + errores.join("\n") : "sin errores");
})();
