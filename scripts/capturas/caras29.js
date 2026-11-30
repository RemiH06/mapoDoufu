// Foto de perfil y caras en una sesión (sesión 29). Dos cuentas del mismo
// equipo: cada una sube su foto desde la configuración (pasa por el recorte del
// navegador, assets/js/foto_perfil.js); la segunda entra a /mapa con la sesión y
// la primera la ve en "Viendo ahora" de /sesiones/:id.
//
//   MAPO_CORREO2=... MAPO_CLAVE2=... SESION=2 node caras29.js <corrida> <foto1.png> <foto2.png>
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");
const { BASE, conectado, quieto, entrar, carpeta } = require("./comun");

(async () => {
  const [corrida = "caras29", foto1, foto2] = process.argv.slice(2);
  const dir = carpeta(corrida);
  const textos = [];
  const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });

  const subir = async (p, foto, nombre) => {
    const errores = [];
    p.on("pageerror", (e) => errores.push(String(e)));
    await p.goto(BASE + "/configuracion/cuenta");
    await conectado(p);
    await p.locator("[data-foto]").setInputFiles(foto);
    await p.locator(".cara-grande img").waitFor({ timeout: 30000 }).catch(() => textos.push(`${nombre}: no apareció la foto`));
    await quieto(p, 1500);
    await p.screenshot({ path: path.join(dir, `config-${nombre}.png`) });
    textos.push(`${nombre}: ${(await p.locator(".foto-perfil").innerText()).replace(/\s+/g, " ")}; errores: ${errores.join(" | ") || "ninguno"}`);
  };

  const a = await entrar(browser);
  await subir(a.p, foto1, "duena");

  // La segunda cuenta: mismas credenciales de comun.js, con las de MAPO_*2.
  process.env.MAPO_CORREO = process.env.MAPO_CORREO2;
  const ctxB = await browser.newContext();
  const pB = await ctxB.newPage();
  await pB.goto(BASE + "/users/log-in");
  await conectado(pB);
  const f = pB.locator("#login_form_password");
  await f.locator("input[type=email]").fill(process.env.MAPO_CORREO2);
  await f.locator("input[type=password]").fill(process.env.MAPO_CLAVE2);
  await Promise.all([pB.waitForURL((u) => !u.pathname.includes("log-in"), { timeout: 120000 }), f.locator("button").last().click()]);
  await subir(pB, foto2, "companera");
  await pB.goto(`${BASE}/mapa?sesion=${process.env.SESION}`);
  await conectado(pB);

  await a.p.goto(`${BASE}/sesiones/${process.env.SESION}`);
  await conectado(a.p);
  await quieto(a.p, 4000);
  await a.p.screenshot({ path: path.join(dir, "sesion-con-companera.png") });
  textos.push(`sesión: ${(await a.p.locator(".presentes").innerText()).replace(/\s+/g, " ")}`);

  // Y al revés: la segunda ve a la primera en "Tus marcas" de /mapa.
  await quieto(pB, 2000);
  await pB.screenshot({ path: path.join(dir, "mapa-marcas-companera.png") });
  textos.push(`mapa: ${(await pB.locator("#cinta-marcas .presentes").innerText().catch(() => "(sin presentes)")).replace(/\s+/g, " ")}`);

  fs.writeFileSync(path.join(dir, "textos.md"), textos.join("\n") + "\n");
  await browser.close();
})();
