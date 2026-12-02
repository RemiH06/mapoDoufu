// "Cómo citar" de /perfil y /buscador (sesión 32, docs/producto/citar.md):
// abre el perfil de Guadalajara y cita la cédula; resuelve una pregunta del
// buscador, revisa que la URL lleve la plantilla y cita la respuesta.
//
//   node citar32.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciar, porCadaVista, carpeta } = require("./comun");

const PERFIL = "/perfil?zona=mun:14039";
const BUSCADOR = "/buscador?q=" + encodeURIComponent("¿Cuántas farmacias hay en Guadalajara?");

(async () => {
  const dir = carpeta(process.argv[2] || "citar32");
  const { browser, estado } = await iniciar();
  const errores = [];
  const notas = [];

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    p.on("pageerror", (e) => errores.push(`${tn} ${modo}: ${e.message}`));

    await p.goto(BASE + PERFIL, { timeout: 120000 });
    await conectado(p);
    await p.waitForSelector("#documentos", { timeout: 180000 });
    await quieto(p, 1500);
    await p.locator("#citar-demografia").scrollIntoViewIfNeeded();
    await p.locator("#citar-demografia").click();
    await p.waitForSelector("#cita-demografia", { timeout: 60000 });
    await quieto(p, 600);
    await p.screenshot({ path: path.join(dir, `perfil-${tn}-${modo}.png`) });
    if (tn === "escritorio" && modo === "light")
      notas.push("Perfil:\n" + (await p.locator("#cita-demografia").innerText()));

    await p.goto(BASE + BUSCADOR, { timeout: 120000 });
    await conectado(p);
    await p.waitForSelector("#respuesta", { timeout: 180000 });
    await quieto(p, 2000);
    if (!p.url().includes("que=cuantos")) errores.push(`${tn} ${modo}: la URL no lleva la plantilla: ${p.url()}`);
    await p.locator("#citar-respuesta").scrollIntoViewIfNeeded();
    await p.locator("#citar-respuesta").click();
    await p.waitForSelector("#cita-respuesta", { timeout: 60000 });
    await p.locator("#cita-respuesta").scrollIntoViewIfNeeded();
    await quieto(p, 600);
    await p.screenshot({ path: path.join(dir, `buscador-${tn}-${modo}.png`) });
    if (tn === "escritorio" && modo === "light") {
      notas.push(`\nURL del buscador: ${p.url()}`);
      notas.push("\nBuscador:\n" + (await p.locator("#cita-respuesta").innerText()));
    }
    await p.close();
  });

  await browser.close();
  console.log(notas.join("\n"));
  console.log(errores.length ? "ERRORES:\n" + errores.join("\n") : "sin errores");
})();
