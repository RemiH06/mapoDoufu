// Mapas ligados (sesión 61): los mismos criterios en otra ciudad, en /buscador y en /mapa.
// Cambia la zona del ligado, cambia el criterio del original, lo trae y dice si la zona se quedó.
//   node ciudades61.js <corrida>
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const CASOS = [
  {
    que: "buscador",
    antes: "/buscador?q=d%C3%B3nde%20poner%20una%20florer%C3%ADa%20en%20Zapopan&zona=mun:14120&que=donde_poner&rubro=floreria&minimo=4000",
    otra: "/buscador?zona=mun:14039&que=donde_poner&rubro=floreria&minimo=4000",
    despues: "/buscador?zona=mun:14120&que=donde_poner&rubro=floreria&minimo=3000",
  },
  {
    que: "mapa",
    antes: "/mapa?zona=mun:14120&riesgos=retc&cerca=500&candidatas=rubro:floreria&c_minimo=4000",
    otra: "/mapa?zona=mun:14039&riesgos=retc&cerca=500&candidatas=rubro:floreria&c_minimo=4000",
    despues: "/mapa?zona=mun:14120&riesgos=retc&cerca=200&candidatas=rubro:floreria&c_minimo=3000",
  },
];

(async () => {
  const dir = carpeta(process.argv[2] || "ciudades61");
  const { browser, estado } = await iniciarSinIds();
  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const c of CASOS) {
      const p = await ctx.newPage();
      const di = (...x) => console.log(tn, modo, c.que, ...x);
      p.on("pageerror", (e) => di("ERROR", String(e)));
      const ir = async (url) => { await p.goto(BASE + url, { timeout: 120000 }); await conectado(p); await quieto(p, 12000); };
      const papel = async () => {
        if (tn !== "escritorio" && c.que === "mapa") await p.locator(".charola-boton").click();
        await p.locator("[popovertarget=guardar-mapa]:visible").first().click();
        await p.waitForTimeout(400);
      };
      const id = () => new URL(p.url()).searchParams.get("mapa");
      const estadoPapel = async () => (await p.locator("#guardar-abierto").innerText()).replace(/\n+/g, " | ");

      await ir(c.antes);
      await papel();
      await p.locator("#guardar_mapa_form input[type=text]").fill(`Ciudad ${c.que} ${Date.now() % 100000}`);
      await p.locator("#guardar_mapa_form button").click();
      await p.waitForSelector("#guardar-abierto", { timeout: 20000 });
      await quieto(p, 800);
      const original = id();

      await ir(`/mapas/${original}/seguir`);
      await p.locator("#seguir input[value=zona]").uncheck();
      await quieto(p, 600);
      await p.locator("#seguir button.primario").click();
      await p.waitForURL(new RegExp(`/${c.que}\\?`), { timeout: 60000 });
      await conectado(p);
      await quieto(p, 12000);
      const ligado = id();
      await papel();
      di("recién ligado:", await estadoPapel());

      await ir(`${c.otra}&mapa=${ligado}`);
      await papel();
      di("otra ciudad:", await estadoPapel());
      await p.locator("[phx-click=guardar_cambios]").click();
      await quieto(p, 800);

      await ir(`${c.despues}&mapa=${original}`);
      await papel();
      await p.locator("[phx-click=guardar_cambios]").click();
      await quieto(p, 800);

      await ir("/mapas");
      await p.locator(`#mapa-${ligado} .lista-enlace`).click();
      await p.waitForURL(new RegExp(`/${c.que}\\?`));
      await conectado(p);
      await quieto(p, 12000);
      await papel();
      await p.locator("#ligado-partes summary").click();
      await p.waitForTimeout(300);
      di("por traer:", await estadoPapel());
      await p.screenshot({ path: path.join(dir, `${c.que}-1-${tn}-${modo}.png`) });
      await p.locator("#ligado-cambios button").click();
      await p.waitForURL(/minimo=3000/, { timeout: 30000 });
      await conectado(p);
      await quieto(p, 12000);
      di("traído:", decodeURIComponent(p.url()));
      await papel();
      di("después:", await estadoPapel());
      await p.screenshot({ path: path.join(dir, `${c.que}-2-${tn}-${modo}.png`) });
      await p.close();
    }
  });
  await browser.close();
  console.log(dir);
})();
