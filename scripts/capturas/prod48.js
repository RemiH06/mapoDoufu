// Sesión 48: la hora del día en 3D (sesión 47) revisada en producción, sin cuenta. Verano a
// mano, el sol bajo (sombra del suelo desvanecida), "Recorrer el día" con la temperatura que
// sigue al reloj, invierno ya de noche y el "Qué" con una sola "Sombra en la banqueta".
// Junta errores de página y de consola.
//
//   MAPO_URL=http://127.0.0.1:1865 node prod48.js <corrida>
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, porCadaVista, carpeta } = require("./comun");

const ARGS = process.platform === "win32" ? [] : ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"];

(async () => {
  const dir = carpeta(process.argv[2] || "prod48");
  const browser = await chromium.launch({ args: ARGS });
  const textos = [];
  const anota = (t) => textos.push(t);
  await porCadaVista(browser, undefined, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const v = `${tn} ${modo}`;
    p.on("pageerror", (e) => anota(`## error ${v}: ${e}`));
    p.on("console", (m) => { if (m.type() === "error") anota(`## consola ${v}: ${m.text()}`) });
    await p.goto(BASE + "/mapa?zona=mun:14039&ver=calle", { timeout: 180000 });
    await conectado(p);
    await quieto(p, 4000);

    // "Qué" con una sola sombra: al elegirla salen "Sombra de" y "Hora".
    const que = p.locator('#calle_capa_form select[name$="[indicador]"]');
    const opciones = await que.locator("option").allInnerTexts();
    anota(`## qué ${v}: ${opciones.filter((o) => /ombra/.test(o)).join(" | ")}`);
    await que.selectOption({ label: "Sombra en la banqueta" }).catch((e) => anota(`## sin opción de sombra ${v}: ${e.message.split("\n")[0]}`));
    await quieto(p, 2000);
    for (const campo of ["de", "hora"]) {
      const sel = p.locator(`#calle_capa_form select[name$="[${campo}]"]`);
      if (await sel.count()) anota(`## ${campo} ${v}: ${(await sel.locator("option").allInnerTexts()).join(" | ")}`);
      else anota(`## sin select ${campo} ${v}`);
    }
    await p.locator("#calle_capa_form button", { hasText: /Poner|Actualizar/ }).click();
    await quieto(p, 8000);
    anota(`## enlace sombra ${v}: ${p.url()}`);
    await p.screenshot({ path: path.join(dir, `que-sombra-${v.replace(" ", "-")}.png`) });

    // 3D, viento y verano a las 7:30.
    await p.getByRole("button", { name: "Edificios en 3D" }).click();
    await p.locator("#calle_sol_form").waitFor({ timeout: 60000 }).catch(() => anota(`## sin barra ${v}`));
    await quieto(p, 12000);
    await p.getByRole("button", { name: "Viento", exact: true }).click();
    await quieto(p, 3000);
    await p.locator("#calle_sol_form label", { hasText: "Verano" }).click();
    await quieto(p, 3000);
    const barra = p.locator("#calle_sol_minuto");
    await barra.fill("450");
    await quieto(p, 6000);
    anota(`## barra ${v}: ${await barra.evaluate((r) => `${r.min} a ${r.max}`)} · ${await p.locator("[data-dia]").innerText()}`);
    anota(`## leyenda 7:30 ${v}: ${(await p.locator("#calle_clima_ahora").innerText().catch(() => "sin clima")).replace(/\n/g, " ")}`);
    await p.screenshot({ path: path.join(dir, `jun0730-${v.replace(" ", "-")}.png`) });

    // Sol bajo: diez minutos después de la salida.
    const min = Number(await barra.evaluate((r) => r.min));
    await barra.fill(String(min + 10));
    await quieto(p, 6000);
    anota(`## sol bajo ${v}: ${await p.locator("[data-reloj]").innerText()}`);
    await p.screenshot({ path: path.join(dir, `sol-bajo-${v.replace(" ", "-")}.png`) });

    // Recorrer el día: la temperatura sigue al reloj.
    const boton = p.getByRole("button", { name: "Recorrer el día" });
    if (await boton.isVisible()) {
      await boton.click();
      for (const ms of [2500, 2500]) {
        await p.waitForTimeout(ms);
        anota(`## recorriendo ${v}: ${await p.locator("[data-reloj]").innerText()} · ${(await p.locator("#calle_clima_ahora").innerText()).replace(/\n/g, " ")}`);
      }
      await p.screenshot({ path: path.join(dir, `recorriendo-${v.replace(" ", "-")}.png`) });
      await p.getByRole("button", { name: "Recorrer el día" }).waitFor({ timeout: 120000 }).catch(() => anota(`## no terminó ${v}`));
      await quieto(p, 4000);
      await p.locator("#calle_sol_form label", { hasText: "Invierno" }).click();
      await quieto(p, 4000);
      anota(`## invierno ya de noche ${v}: ${await p.locator("[data-reloj]").innerText()} ${p.url()}`);
      await p.screenshot({ path: path.join(dir, `invierno-${v.replace(" ", "-")}.png`) });
    } else anota(`## sin botón de recorrer ${v}`);

    const lateral = await p.evaluate(() => document.documentElement.scrollWidth - innerWidth);
    if (lateral > 0) anota(`## scroll lateral ${lateral}px ${v}`);
    await p.close();
  });
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir, textos.filter((t) => /^## (error|consola|sin|no terminó|scroll)/.test(t)));
})();
