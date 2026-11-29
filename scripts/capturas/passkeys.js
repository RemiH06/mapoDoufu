// Passkeys: agregar una con el autenticador virtual de Chromium (WebAuthn por
// CDP: huella y PIN simulados), ponerle nombre, salir, entrar con ella sin
// escribir el correo y quitarla. Deja la cuenta como estaba.
//
//   MAPO_URL=http://localhost:4000 node passkeys.js <corrida> [segundo]
//
// Con `segundo`, además: activa la app de autenticación, entra con contraseña
// y hace el segundo paso con la passkey; después desactiva la app con un
// código de recuperación.
//
// Con localhost y no 127.0.0.1: WebAuthn no acepta una IP como dominio.
const path = require("path");
const crypto = require("crypto");

// TOTP de RFC 6238 (SHA-1, 6 cifras, 30 s), como en config29j.js.
function totp(base32, t = Date.now() / 1000) {
  const alfabeto = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
  let bits = "";
  for (const c of base32.replace(/ /g, "")) bits += alfabeto.indexOf(c).toString(2).padStart(5, "0");
  const llave = Buffer.from(bits.match(/.{8}/g).map((b) => parseInt(b, 2)));
  const contador = Buffer.alloc(8);
  contador.writeBigUInt64BE(BigInt(Math.floor(t / 30)));
  const h = crypto.createHmac("sha1", llave).update(contador).digest();
  const o = h[19] & 0xf;
  return String((h.readUInt32BE(o) & 0x7fffffff) % 1e6).padStart(6, "0");
}
const { BASE, conectado, quieto, iniciarSinIds, porCadaVista, carpeta } = require("./comun");

const corrida = process.argv[2] || "passkeys";
const segundo = process.argv[3] === "segundo";

async function seccionSegundo(p, ctx, nombre) {
  await p.getByRole("button", { name: "Activar segundo factor" }).click();
  const clave = (await p.locator(".config-clave").textContent()).trim();
  await p.fill("#totp_activar input", totp(clave));
  await p.locator("#totp_activar button").click();
  await p.waitForSelector("#codigos-recuperacion");
  const codigo = (await p.locator("#codigos-recuperacion li").first().textContent()).trim();
  await p.getByRole("button", { name: "Ya los guardé" }).click();

  await ctx.clearCookies();
  await p.goto(`${BASE}/users/log-in?sin_sugerencia=1`);
  await conectado(p);
  const f = p.locator("#login_form_password");
  await f.locator("input[type=email]").fill(process.env.MAPO_CORREO);
  await f.locator("input[type=password]").fill(process.env.MAPO_CLAVE);
  await Promise.all([p.waitForURL(/segundo-paso/), f.locator("button").last().click()]);
  await p.waitForSelector("#segundo-passkey:not([hidden])");
  await quieto(p, 800);
  await p.screenshot({ path: nombre("segundo-paso"), fullPage: true });
  await Promise.all([
    p.waitForURL((u) => !u.pathname.includes("segundo-paso"), { waitUntil: "domcontentloaded" }),
    p.getByRole("button", { name: "Usar una passkey" }).click(),
  ]);

  await p.goto(`${BASE}/configuracion/seguridad`);
  await conectado(p);
  await p.locator("#registro-actividad >> text=Entró con contraseña y passkey (Laptop de pruebas)").first().waitFor();
  await p.fill("#totp_desactivar input", codigo);
  await p.locator("#totp_desactivar button").click();
  await p.getByRole("button", { name: "Activar segundo factor" }).waitFor();
  p.once("dialog", (d) => d.accept());
  await p.locator("#passkeys").getByRole("button", { name: "Quitar" }).click();
  await p.waitForSelector("#lista-passkeys", { state: "detached" });
  console.log("segundo paso con passkey: entró; app y passkey quitadas");
}

(async () => {
  if (!BASE.includes("localhost")) {
    console.error("MAPO_URL tiene que ser con localhost, no con una IP.");
    process.exit(1);
  }
  const { browser, estado } = await iniciarSinIds();
  const dir = carpeta(corrida);

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const nombre = (n) => path.join(dir, `${n}-${tn}-${modo}.png`);
    const seccion = p.locator("#passkeys");

    // El autenticador virtual acepta solo la sugerencia del campo de correo (uno
    // real espera a que se elija): con ?sin_sugerencia se apaga para probar botones.
    await ctx.addInitScript(() => {
      if (location.search.includes("sin_sugerencia") && window.PublicKeyCredential)
        PublicKeyCredential.isConditionalMediationAvailable = async () => false
    })
    const cdp = await ctx.newCDPSession(p);
    await cdp.send("WebAuthn.enable");
    await cdp.send("WebAuthn.addVirtualAuthenticator", {
      options: {
        protocol: "ctap2",
        transport: "internal",
        hasResidentKey: true,
        hasUserVerification: true,
        isUserVerified: true,
        automaticPresenceSimulation: true,
      },
    });

    await p.goto(`${BASE}/configuracion/seguridad`);
    await conectado(p);
    await seccion.scrollIntoViewIfNeeded();
    await quieto(p, 800);
    await seccion.screenshot({ path: nombre("sin-passkeys") });

    await seccion.getByRole("button", { name: "Agregar passkey" }).click();
    await p.waitForSelector("#lista-passkeys form");
    await quieto(p, 500);
    await seccion.screenshot({ path: nombre("recien-agregada") });

    await seccion.locator("input[name='passkey[nombre]']").fill("Laptop de pruebas");
    await seccion.getByRole("button", { name: "Guardar" }).click();
    await p.waitForSelector("#lista-passkeys >> text=Laptop de pruebas");
    await quieto(p, 500);
    await seccion.screenshot({ path: nombre("con-passkey") });

    if (segundo) {
      await seccionSegundo(p, ctx, nombre);
      return;
    }

    // Salir (sin cookies) y entrar con el botón.
    await ctx.clearCookies();
    await p.goto(`${BASE}/users/log-in?sin_sugerencia=1`);
    await conectado(p);
    await p.waitForSelector("#entrar-passkey:not([hidden])");
    await quieto(p, 800);
    await p.screenshot({ path: nombre("entrar"), fullPage: true });

    await Promise.all([
      p.waitForURL((u) => !u.pathname.includes("log-in"), { waitUntil: "domcontentloaded" }),
      p.getByRole("button", { name: "Entrar con passkey" }).click(),
    ]);

    // Y con la sugerencia: entra sin tocar nada más.
    await ctx.clearCookies();
    await p.goto(`${BASE}/users/log-in`);
    await p.waitForURL((u) => !u.pathname.includes("log-in"), { waitUntil: "domcontentloaded" });

    await p.goto(`${BASE}/configuracion/seguridad`);
    await conectado(p);
    const registro = p.locator("#registro-actividad");
    await registro.locator("text=Entró con passkey (Laptop de pruebas)").nth(1).waitFor();
    await registro.scrollIntoViewIfNeeded();
    await quieto(p, 500);
    await registro.screenshot({ path: nombre("registro") });

    // La entrada con passkey cuenta para el modo sudo: se puede quitar ya.
    p.once("dialog", (d) => d.accept());
    await seccion.getByRole("button", { name: "Quitar" }).click();
    await p.waitForSelector("#lista-passkeys", { state: "detached" });
    console.log(`${tn} ${modo}: agregada, entró con ella y quitada`);
  });

  await browser.close();
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
