// Compartir la vista en una sesión (sesión 32). La primera cuenta pone una zona
// y un acetato en /mapa y comparte; la segunda, en /mapa y en /sesiones/:id con
// la misma sesión, ve el aviso y abre la vista.
//
//   MAPO_CORREO2=... MAPO_CLAVE2=... node compartir32.js <corrida>
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, entrar, descubrir, carpeta } = require("./comun");

const VISTA = "/mapa?zona=mun:14039&municipios=1";

(async () => {
  const dir = carpeta(process.argv[2] || "compartir32");
  const textos = [];
  const errores = [];
  const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });

  const a = await entrar(browser);
  const { sesion } = await descubrir(a.p);
  if (!sesion) throw new Error("la cuenta no tiene sesión de equipo");

  const ctxB = await browser.newContext({ viewport: { width: 1280, height: 800 } });
  const pB = await ctxB.newPage();
  pB.on("pageerror", (e) => errores.push(`B: ${e}`));
  await pB.goto(BASE + "/users/log-in");
  await conectado(pB);
  const f = pB.locator("#login_form_password");
  await f.locator("input[type=email]").fill(process.env.MAPO_CORREO2);
  await f.locator("input[type=password]").fill(process.env.MAPO_CLAVE2);
  await Promise.all([pB.waitForURL((u) => !u.pathname.includes("log-in"), { timeout: 120000 }), f.locator("button").last().click()]);
  await pB.goto(`${BASE}/mapa?sesion=${sesion}`);
  await conectado(pB);
  const pB2 = await ctxB.newPage();
  await pB2.goto(`${BASE}/sesiones/${sesion}`);
  await conectado(pB2);

  a.p.on("pageerror", (e) => errores.push(`A: ${e}`));
  await a.p.goto(`${BASE}${VISTA}&sesion=${sesion}`);
  await conectado(a.p);
  await quieto(a.p, 3000);
  textos.push(`URL de A: ${a.p.url()}`);
  await a.p.screenshot({ path: path.join(dir, "a-antes.png") });
  textos.push(`cinta de marcas oculta: ${await a.p.locator("#cinta-marcas").getAttribute("hidden")}; botón: ${await a.p.locator("#compartir-vista").count()}`);
  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n") + "\n");
  await a.p.locator("#compartir-vista").click({ timeout: 20000 });
  await quieto(a.p, 1500);
  await a.p.screenshot({ path: path.join(dir, "a-compartio.png") });

  for (const [p, nombre] of [[pB, "b-mapa"], [pB2, "b-sesion"]]) {
    await p.locator("#vista-ofrecida").waitFor({ timeout: 30000 }).catch(() => errores.push(`${nombre}: no llegó el aviso`));
    await quieto(p, 800);
    await p.screenshot({ path: path.join(dir, `${nombre}.png`) });
    textos.push(`${nombre}: ${(await p.locator("#vista-ofrecida").innerText().catch(() => "")).replace(/\s+/g, " ")}`);
  }

  await pB.locator("#vista-ofrecida a").click();
  await pB.waitForURL((u) => u.search.includes("zona="), { timeout: 60000 }).catch(() => errores.push("B no abrió la vista"));
  await conectado(pB);
  await quieto(pB, 4000);
  await pB.screenshot({ path: path.join(dir, "b-abrio.png") });
  textos.push(`URL de B al abrir: ${pB.url()}`);

  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n") + "\n");
  console.log(textos.join("\n"));
  console.log(errores.length ? "ERRORES:\n" + errores.join("\n") : "sin errores");
  await browser.close();
})();
