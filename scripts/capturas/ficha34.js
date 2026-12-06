// Sesión 34, paso 2: la ficha A4 de /perfil. Para un municipio, una colonia y una
// metrópoli: el botón, la hoja en PDF A4 (con la hoja de impresión) y lo que dice.
//
//   TAM=escritorio MODO=light node ficha34.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const CASOS = [
  ["guadalajara", "/perfil?zona=mun:14039"],
  ["colonia", "/perfil?zona=col:14098_0135"],
  ["zmg", "/perfil?zona=zm:14.1.01"],
];

(async () => {
  const dir = carpeta(process.argv[2] || "ficha34");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta] of CASOS) {
      const p = await ctx.newPage();
      p.on("pageerror", (e) => textos.push(`## error ${nombre}: ${e}`));
      await p.goto(BASE + ruta, { timeout: 180000 });
      await conectado(p);
      await p.locator("#ficha-imprimir").waitFor({ timeout: 180000 }).catch(() => textos.push(`## sin botón: ${nombre}`));
      await quieto(p, 3000);
      // Sin diálogo de imprimir: la copia se queda y el PDF sale con la hoja de impresión.
      await p.evaluate(() => { window.print = () => {} });
      await p.locator("#ficha-imprimir").click().catch(() => {});
      await p.waitForTimeout(500);
      await p.pdf({ path: path.join(dir, `ficha-${nombre}-${modo}.pdf`), format: "A4", printBackground: true });
      // page.pdf dispara afterprint, que quita la copia: el PDF es la prueba.
      textos.push(`## ${nombre} ${modo}: copia quitada al terminar: ${await p.locator("#impresion").count() === 0}`);
      await p.close();
    }
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir);
})();
