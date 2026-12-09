// Sesión 48: ¿"Edificios en 3D" acerca al zoom 15? Con y sin poner antes la sombra. Sin cuenta.
//   MAPO_URL=... node zoom48.js <corrida>
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, carpeta } = require("./comun");

const ARGS = ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"];

(async () => {
  const dir = carpeta(process.argv[2] || "zoom48");
  const browser = await chromium.launch({ args: ARGS });
  for (const poner of [false, true]) {
    const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 } });
    const p = await ctx.newPage();
    await p.goto(BASE + "/mapa?zona=mun:14039&ver=calle", { timeout: 180000 });
    await conectado(p);
    await quieto(p, 4000);
    if (poner) {
      await p.locator('#calle_capa_form select[name$="[indicador]"]').selectOption({ label: "Sombra en la banqueta" });
      await quieto(p, 2000);
      await p.locator("#calle_capa_form button", { hasText: /Poner|Actualizar/ }).click();
      await quieto(p, 8000);
    }
    await p.getByRole("button", { name: "Edificios en 3D" }).click();
    for (const s of [3, 15]) {
      await p.waitForTimeout(s * 1000 - (s === 15 ? 3000 : 0));
      const escala = await p.locator(".maplibregl-ctrl-scale").innerText().catch(() => "?");
      console.log(`poner=${poner} a ${s}s: escala ${escala} url ${p.url()}`);
      await p.screenshot({ path: path.join(dir, `poner-${poner}-${s}s.png`) });
    }
    const escala = async (que) => {
      await quieto(p, 4000);
      console.log(`poner=${poner} tras ${que}: escala ${await p.locator(".maplibregl-ctrl-scale").innerText().catch(() => "?")}`);
    };
    await p.getByRole("button", { name: "Viento", exact: true }).click();
    await escala("viento");
    await p.locator("#calle_sol_form label", { hasText: "Verano" }).click();
    await escala("verano");
    await p.locator("#calle_sol_minuto").fill("450");
    await escala("barra");
    await ctx.close();
  }
  await browser.close();
})();
