// /buscador con la zona común (sesión 29): el selector en el membrete, una
// pregunta que nombra un municipio, la metrópoli que llena el hueco y una
// colonia que no se ofrece. En textos.md, la URL y los errores.
//
//   node buscador29.js <corrida>
const fs = require("fs");
const path = require("path");
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

(async () => {
  const dir = carpeta(process.argv[2] || "buscador29");
  const { browser, estado } = await iniciarSinIds();
  const textos = [];

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const errores = [];
    p.on("pageerror", (e) => errores.push(String(e)));
    p.on("console", (m) => { if (m.type() === "error") errores.push(m.text()) });
    const foto = (n) => p.screenshot({ path: path.join(dir, `${n}-${tn}-${modo}.png`) });

    // Enlace viejo: solo ?q=.
    await p.goto(BASE + "/buscador?q=" + encodeURIComponent("¿Cuántas farmacias hay en Zapopan?"), { timeout: 120000 });
    await conectado(p);
    await quieto(p, 8000);
    await foto("1-enlace-viejo");
    textos.push(`${tn} ${modo} zona tras ?q=: ${await p.locator("#zona .zona-nombre").innerText().catch(() => "(sin zona)")}`);

    // La metrópoli desde el selector.
    if (tn !== "escritorio") await p.locator(".membrete-menu, [data-membrete-abrir]").first().click().catch(() => {});
    await p.locator("#zona-cambiar").click();
    await p.locator("#zona-q").fill("zona metropolitana de guadalajara");
    await p.waitForSelector("#zona-lista button", { timeout: 20000 }).catch(() => {});
    await foto("2-sugerencias");
    await p.keyboard.press("Enter");
    await quieto(p, 8000);
    await foto("3-metropoli");
    textos.push(`${tn} ${modo} recortes: ${(await p.locator(".recorte").allInnerTexts()).join(" | ")}`);

    // Una colonia: no se ofrece y se dice por qué.
    await p.locator("#zona-cambiar").click().catch(() => {});
    await p.locator("#zona-q").fill("americana");
    await p.waitForTimeout(2500);
    await foto("4-colonia");
    textos.push(`${tn} ${modo} aviso colonia: ${await p.locator("#zona").innerText()}`);

    // Pregunta sin municipio: el enlace lleva la zona.
    await p.locator("#zona-cancelar").click().catch(() => {});
    await p.locator("#pregunta-texto").fill("¿Cuántas farmacias hay?");
    await p.keyboard.press("Enter");
    await quieto(p, 8000);
    await foto("5-sin-municipio");
    textos.push(`${tn} ${modo} url: ${decodeURIComponent(p.url())}`);
    if (errores.length) textos.push(`## errores ${tn} ${modo}\n` + errores.join("\n"));
    await p.close();
  });

  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n\n"));
  await browser.close();
  console.log(dir);
})();
