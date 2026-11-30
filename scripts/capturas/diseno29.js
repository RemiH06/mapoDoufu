// Pasada de diseño (sesión 29): todas las pantallas, con una zona puesta donde
// aplica, para comparar antes y después de cada tramo. En /mapa también toca una
// ruta de transporte (el resalte va al clic). Las del equipo (equipo, sesión,
// datos, cruce) salen de los ids de la cuenta; la portada y la entrada, también
// sin sesión. Errores de la página en textos.md.
//
//   node diseno29.js <corrida> [filtro]
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciar, porCadaVista, carpeta } = require("./comun");

const ZMG = "zona=zm:14.1.01";
const PANTALLAS = [
  ["portada", "/"],
  ["mapa", `/mapa?${ZMG}&transporte=1&ver=transporte`],
  ["mapa-censo", `/mapa?zona=mun:14039&censo=pobtot&como=km2&ver=coropleta`],
  ["mapa-meta", `/mapa?${ZMG}&meta=transporte&meta_val=densos:,frecuente:10,sin_auto:&ver=meta`],
  ["mapa-giro", `/mapa?zona=mun:14039&ver=voronoi`],
  ["buscador", "/buscador?q=" + encodeURIComponent("dónde poner una papelería en Zapopan")],
  ["perfil", `/perfil?zona=mun:14039`],
  ["riesgos", `/riesgos?zona=mun:14039`],
  ["accesibilidad", `/accesibilidad?zona=mun:14039&modo=pie&umbral=15`],
  ["logistica", "/logistica"],
  ["configuracion", "/configuracion/cuenta"],
  ["configuracion-apariencia", "/configuracion/apariencia"],
  ["configuracion-uso", "/configuracion/uso"],
  ["configuracion-ayuda", "/configuracion/ayuda"],
  ["equipos", "/teams"],
];

// Las del equipo de la cuenta, si las tiene.
const delEquipo = (ids) => [
  ids.equipo && ["equipo", `/teams/${ids.equipo}`],
  ids.equipo && ["datos", `/teams/${ids.equipo}/datos`],
  ids.cruzable && ["cruce", `/teams/${ids.equipo}/datos/${ids.cruzable}/cruce`],
  ids.sesion && ["sesion", `/sesiones/${ids.sesion}`],
].filter(Boolean);

// Al final, sin la cookie de sesión.
const SIN_SESION = [
  ["portada-sin-sesion", "/"],
  ["entrar", "/users/log-in"],
];
const NO_LIVE = new Set(["portada", "portada-sin-sesion"]);

(async () => {
  const [corrida = "diseno29", filtro = ""] = process.argv.slice(2);
  const dir = carpeta(corrida);
  const { browser, estado, ids } = await iniciar();
  const textos = [`ids: ${JSON.stringify(ids)}`];
  const todas = [...PANTALLAS, ...delEquipo(ids), ...SIN_SESION];

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    for (const [nombre, ruta] of todas.filter(([n]) => n.includes(filtro))) {
      if (SIN_SESION.some(([n]) => n === nombre)) await ctx.clearCookies();
      const p = await ctx.newPage();
      const errores = [];
      p.on("pageerror", (e) => errores.push(String(e)));
      p.on("console", (m) => { if (m.type() === "error") errores.push(`${m.text()} (${m.location().url}:${m.location().lineNumber})`) });
      await p.goto(BASE + ruta);
      // La portada no es LiveView: no hay conexión que esperar.
      if (!NO_LIVE.has(nombre)) await conectado(p);
      await quieto(p, nombre.startsWith("mapa") || nombre === "riesgos" || nombre === "accesibilidad" ? 8000 : 2500);
      await p.screenshot({ path: path.join(dir, `${nombre}-${tn}-${modo}.png`) });
      if (nombre === "mapa-giro") {
        await p.locator("#cinta-voronoi .elegir-de-lista").click()
        await p.locator("#menu-rubros-mapa input").fill("farma")
        await quieto(p, 800)
        await p.screenshot({ path: path.join(dir, `mapa-giro-menu-${tn}-${modo}.png`) })
        await p.locator("#menu-rubros-mapa li:not([hidden]) button").first().click()
        await quieto(p, 800)
        await p.screenshot({ path: path.join(dir, `mapa-giro-elegido-${tn}-${modo}.png`) })
      }
      if (nombre === "mapa" && tn === "escritorio") {
        // Mover el cursor ya no resalta nada; el clic en una ruta sí.
        // El centro de la ZMG queda a la derecha de la cinta: se acerca ahí.
        const [x, y] = [1050, 380];
        await p.mouse.move(x, y);
        for (let i = 0; i < 4; i++) { await p.mouse.wheel(0, -400); await p.waitForTimeout(400) }
        await quieto(p, 2500);
        await p.mouse.move(x + 20, y + 10);
        await quieto(p, 800);
        await p.screenshot({ path: path.join(dir, `mapa-cursor-${tn}-${modo}.png`) });
        await p.mouse.click(720, 239);
        await quieto(p, 1200);
        await p.screenshot({ path: path.join(dir, `mapa-clic-${tn}-${modo}.png`) });
      }
      textos.push(`${nombre} ${tn} ${modo}: ${errores.length ? errores.join(" | ") : "sin errores"}`);
      await p.close();
    }
  });

  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n") + "\n");
  await browser.close();
})();
