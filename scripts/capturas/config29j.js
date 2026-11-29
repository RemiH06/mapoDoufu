// Sesión 29j: /configuracion con su barra lateral, cada apartado, y las
// preferencias de accesibilidad puestas (daltonismo y alto contraste en /riesgos).
//
//   node config29j.js <corrida> [apartados|preferencias|equipos]
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const corrida = process.argv[2] || "29j";
const que = process.argv[3] || "apartados";
const APARTADOS = ["cuenta", "seguridad", "apariencia", "formato", "ayuda", ...(process.env.EXTRA || "").split(",").filter(Boolean)];

async function preferencias(p, valores) {
  await p.goto(BASE + "/configuracion/apariencia");
  await conectado(p);
  for (const [campo, valor] of Object.entries(valores)) {
    await p.locator(`#pref_accesibilidad input[name="preferencias[${campo}]"][value="${valor}"]`).check();
    await p.waitForTimeout(400);
  }
}

(async () => {
  const { browser, estado } = await iniciarSinIds();
  const dir = carpeta(corrida);

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const nombre = (n) => path.join(dir, `${n}-${tn}-${modo}.png`);

    if (que === "apartados") {
      for (const a of APARTADOS) {
        await p.goto(`${BASE}/configuracion/${a}`);
        await conectado(p);
        await quieto(p, a === "ayuda" ? 4000 : 1500);
        await p.screenshot({ path: nombre(a), fullPage: true });
      }
    }

    if (que === "preferencias") {
      await preferencias(p, { daltonismo: "true", contraste: "alto" });
      await quieto(p, 800);
      await p.screenshot({ path: nombre("apariencia-puestas"), fullPage: true });
      await p.goto(`${BASE}/riesgos?zona=mun:14039`);
      await conectado(p);
      await quieto(p, 8000);
      await p.screenshot({ path: nombre("riesgos-daltonismo") });
      await preferencias(p, { daltonismo: "false", contraste: "normal" });
      await p.goto(`${BASE}/riesgos?zona=mun:14039`);
      await conectado(p);
      await quieto(p, 8000);
      await p.screenshot({ path: nombre("riesgos-normal") });
    }

    if (que === "equipos") {
      await p.goto(`${BASE}/teams`);
      await conectado(p);
      for (const d of await p.locator("details.equipo-desplegable").all()) await d.evaluate((e) => (e.open = true));
      await quieto(p, 1500);
      await p.screenshot({ path: nombre("equipos"), fullPage: true });
    }

    await p.close();
  });

  await browser.close();
  console.log("listo:", dir);
})();
