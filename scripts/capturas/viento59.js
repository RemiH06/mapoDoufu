// Sesión 59: el viento cubre lo que se ve y sigue al plano. Captura de cerca, tras arrastrar
// y de dos distancias más lejos.
//
//   node viento59.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const RUTA = process.env.RUTA || "/mapa?zona=mun:14039&ver=calle";

(async () => {
  const dir = carpeta(process.argv[2] || "viento59");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    p.on("pageerror", (e) => textos.push(`## error ${tn} ${modo}: ${e}`));
    p.on("console", (m) => { if (m.type() === "error") textos.push(`## consola ${tn} ${modo}: ${m.text()}`); });
    await p.goto(BASE + RUTA, { timeout: 180000 });
    await conectado(p);
    await quieto(p, 4000);
    await p.getByRole("button", { name: "Edificios en 3D" }).click();
    await p.locator("#calle_sol_form").waitFor({ timeout: 60000 });
    await quieto(p, 6000);
    const plano = await p.locator("#mapa-tecnico").boundingBox();
    const cx = plano.x + plano.width * 0.5, cy = plano.y + plano.height * 0.5;
    const foto = async (nombre) => p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`), timeout: 240000 });
    const arrastrar = async (dx, dy, veces) => {
      for (let i = 0; i < veces; i++) {
        await p.mouse.move(cx, cy);
        await p.mouse.down();
        await p.mouse.move(cx + dx, cy + dy, { steps: 6 });
        await p.mouse.up();
        await quieto(p, 800);
      }
    };
    await p.mouse.move(cx, cy);
    await p.mouse.wheel(0, -300);
    await quieto(p, 12000);
    await p.getByRole("button", { name: "Viento", exact: true }).click();
    await quieto(p, 6000);
    await foto("1-cerca");
    await arrastrar(-Math.min(250, plano.width * 0.4), 60, 3);
    await quieto(p, 9000);
    await foto("2-arrastrado");
    await p.mouse.move(cx, cy);
    await p.mouse.wheel(0, 900);
    await quieto(p, 9000);
    await foto("3-lejos");
    await p.mouse.wheel(0, 900);
    await quieto(p, 9000);
    await foto("4-mas-lejos");
    textos.push(`## leyenda ${tn} ${modo}\n` + await p.locator("#cinta-calle").innerText().catch(() => ""));
    textos.push(`## cálculos ${tn} ${modo}: ` + await p.evaluate(() => performance.getEntriesByName("mapo:sombra").length));
    const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
    if (lateral > 0) textos.push(`## scroll lateral ${lateral}px ${tn} ${modo}`);
    await p.close();
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos);
})();
