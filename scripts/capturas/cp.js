// Códigos postales de SEPOMEX en el selector de zona: busca un CP en /mapa sin
// cuenta, lo elige y deja la captura con su polígono en el plano.
//
//   node cp.js <corrida> [cp ...]
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");

const BASE = process.env.MAPO_URL || "http://127.0.0.1:1864";
const [corrida = "cp", ...cps] = process.argv.slice(2);
const salida = path.join(__dirname, "salida", corrida);
fs.mkdirSync(salida, { recursive: true });

(async () => {
  const browser = await chromium.launch();
  const p = await browser.newPage({ viewport: { width: 1440, height: 900 } });
  const errores = [];
  p.on("pageerror", (e) => errores.push(String(e)));
  for (const cp of cps.length ? cps : ["44160", "06000"]) {
    await p.goto(BASE + "/mapa");
    await p.waitForSelector("[data-phx-main].phx-connected");
    await p.locator("#zona-q").fill(cp);
    await p.locator("#zona-lista").waitFor({ timeout: 15000 });
    const opciones = await p.locator("#zona-lista").innerText();
    console.log(cp, "sugerencias:", JSON.stringify(opciones.replace(/\s+/g, " ").trim()));
    await p.locator("#zona-lista [role=option], #zona-lista button, #zona-lista li").first().click();
    await p.waitForTimeout(4000);
    console.log(cp, "membrete:", JSON.stringify((await p.locator(".ubicacion").innerText()).replace(/\s+/g, " ").trim()));
    await p.screenshot({ path: path.join(salida, `${cp}.png`) });
  }
  console.log("errores:", errores);
  await browser.close();
})();
