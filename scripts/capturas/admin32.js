// /reportes y el selector de rol de /teams/:id (sesión 32). La cuenta de
// capturas tiene que estar en MAPO_ADMINS de pruebas.
//
//   EQUIPO=5 node admin32.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciar, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "admin32");
  const { browser, estado } = await iniciar();
  const errores = [];
  const notas = [];

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    p.on("pageerror", (e) => errores.push(`${tn} ${modo}: ${e.message}`));

    await p.goto(BASE + "/reportes", { timeout: 120000 });
    await conectado(p);
    await quieto(p, 800);
    await p.screenshot({ path: path.join(dir, `reportes-${tn}-${modo}.png`), fullPage: true });
    if (tn === "escritorio" && modo === "light") {
      notas.push("Reportes:\n" + (await p.locator("main").innerText()));
      const menu = await p.locator(".cuenta-opciones").innerText();
      notas.push("\nMenú de cuenta:\n" + menu);
    }

    await p.goto(BASE + "/teams/" + (process.env.EQUIPO || "5"), { timeout: 120000 });
    await conectado(p);
    await quieto(p, 800);
    await p.screenshot({ path: path.join(dir, `equipo-${tn}-${modo}.png`) });
    if (tn === "escritorio" && modo === "light")
      notas.push("\nSelectores de rol: " + (await p.locator("form[phx-change=cambiar_rol]").count()));
    await p.close();
  });

  await browser.close();
  console.log(notas.join("\n"));
  console.log(errores.length ? "ERRORES:\n" + errores.join("\n") : "sin errores");
})();
