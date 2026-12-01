// /mapa sin cuenta (docs/producto/mapa-sin-cuenta.md): abre sin iniciar sesión, con
// un acetato puesto por enlace, y las cintas de "Tus datos" y "Tus marcas".
// Uso: node sin_cuenta.js <nombre-de-corrida>
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");

const BASE = process.env.MAPO_URL || "http://127.0.0.1:1864";
const [corrida = "sin-cuenta"] = process.argv.slice(2);
const salida = path.join(__dirname, "salida", corrida);
fs.mkdirSync(salida, { recursive: true });

const tamanos = { telefono: [390, 844], tableta: [820, 1180], escritorio: [1440, 900] };

(async () => {
  const browser = await chromium.launch();
  for (const [nombre, [w, h]] of Object.entries(tamanos)) {
    const p = await browser.newPage({ viewport: { width: w, height: h } });
    const errores = [];
    p.on("console", (m) => m.type() === "error" && errores.push(m.text()));
    p.on("pageerror", (e) => errores.push(String(e)));

    await p.goto(`${BASE}/mapa?zona=mun:14039&municipios=1&ver=coloreado`);
    await p.waitForSelector("[data-phx-main].phx-connected");
    await p.waitForTimeout(4000);
    console.log(nombre, "url:", p.url());
    await p.screenshot({ path: path.join(salida, `${nombre}-coloreado.png`) });

    for (const capa of ["propios", "marcas"]) {
      if (await p.locator(".charola-boton").isVisible()) {
        await p.click(".charola-boton");
        await p.waitForTimeout(300);
      }
      await p.click(`.pestana[aria-controls=cinta-${capa}]`);
      await p.waitForTimeout(800);
      const texto = await p.textContent(`#cinta-${capa}`);
      console.log(nombre, capa, JSON.stringify(texto.replace(/\s+/g, " ").trim()));
      await p.screenshot({ path: path.join(salida, `${nombre}-${capa}.png`) });
    }
    console.log(nombre, "descargar:", await p.locator("#abrir-lamina").count(), "errores:", errores);
    await p.close();
  }
  await browser.close();
})();
