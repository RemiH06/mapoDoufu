// Sesión 29j: /configuracion con su barra lateral, cada apartado, y las
// preferencias de accesibilidad puestas (daltonismo y alto contraste en /riesgos).
//
//   node config29j.js <corrida> [apartados|preferencias|segundo|baja|equipos]
const path = require("path");
const crypto = require("crypto");

// TOTP de RFC 6238 (SHA-1, 6 cifras, 30 s), para probar el segundo factor.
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

const corrida = process.argv[2] || "29j";
const que = process.argv[3] || "apartados";
const APARTADOS = (process.env.MODO_APARTADOS || "cuenta,seguridad,apariencia,formato,avisos,uso,datos,ayuda").split(",");

async function preferencias(p, valores) {
  await p.goto(BASE + "/configuracion/apariencia");
  await conectado(p);
  for (const [campo, valor] of Object.entries(valores)) {
    await p.locator(`#pref_accesibilidad input[name="preferencias[${campo}]"][value="${valor}"]`).check();
    await p.waitForTimeout(400);
  }
}

(async () => {
  const { browser, estado } = await iniciarSinIds();
  const dir = carpeta(corrida);

  await porCadaVista(browser, estado, async (ctx, tn, modo) => {
    const p = await ctx.newPage();
    const nombre = (n) => path.join(dir, `${n}-${tn}-${modo}.png`);

    if (que === "apartados") {
      for (const a of APARTADOS) {
        await p.goto(`${BASE}/configuracion/${a}`);
        await conectado(p);
        await quieto(p, a === "ayuda" ? 4000 : 1500);
        await p.screenshot({ path: nombre(a), fullPage: true });
      }
    }

    if (que === "preferencias") {
      await preferencias(p, { daltonismo: "true", contraste: "alto" });
      await quieto(p, 800);
      await p.screenshot({ path: nombre("apariencia-puestas"), fullPage: true });
      await p.goto(`${BASE}/riesgos?zona=mun:14039`);
      await conectado(p);
      await quieto(p, 8000);
      await p.screenshot({ path: nombre("riesgos-daltonismo") });
      await preferencias(p, { daltonismo: "false", contraste: "normal" });
      await p.goto(`${BASE}/riesgos?zona=mun:14039`);
      await conectado(p);
      await quieto(p, 8000);
      await p.screenshot({ path: nombre("riesgos-normal") });
    }

    if (que === "segundo" && tn === "escritorio" && modo === "light") {
      // Activar, salir, entrar con código (captura del segundo paso) y desactivar.
      await p.goto(`${BASE}/configuracion/seguridad`);
      await conectado(p);
      await p.getByRole("button", { name: "Activar segundo factor" }).click();
      await p.waitForSelector(".config-clave");
      await p.screenshot({ path: nombre("totp-qr"), fullPage: true });
      const clave = (await p.locator(".config-clave").textContent()).trim();
      await p.fill("#totp_activar input", totp(clave));
      await p.locator("#totp_activar button").click();
      await p.waitForSelector("#codigos-recuperacion");
      await p.screenshot({ path: nombre("totp-codigos"), fullPage: true });
      await p.getByRole("button", { name: "Ya los guardé" }).click();

      await p.goto(`${BASE}/`);
      await p.locator("summary", { hasText: "Cuenta" }).click();
      await p.getByRole("link", { name: "Salir" }).click();
      await p.waitForLoadState("domcontentloaded");
      await p.goto(`${BASE}/users/log-in`);
      await conectado(p);
      const f = p.locator("#login_form_password");
      await f.locator("input[type=email]").fill(process.env.MAPO_CORREO);
      await f.locator("input[type=password]").fill(process.env.MAPO_CLAVE);
      await Promise.all([p.waitForURL(/segundo-paso/), f.locator("button").last().click()]);
      await quieto(p, 800);
      await p.screenshot({ path: nombre("segundo-paso"), fullPage: true });
      // Un código nuevo: el de la activación ya se gastó.
      await p.waitForTimeout((30 - (Math.floor(Date.now() / 1000) % 30) + 1) * 1000);
      await p.fill("#segundo_paso_form input[name='segundo[codigo]']", totp(clave));
      await Promise.all([p.waitForURL((u) => !u.pathname.includes("segundo-paso")), p.locator("#segundo_paso_form button").click()]);

      await p.goto(`${BASE}/configuracion/seguridad`);
      await conectado(p);
      await quieto(p, 800);
      await p.screenshot({ path: nombre("seguridad-activo"), fullPage: true });
      await p.waitForTimeout((30 - (Math.floor(Date.now() / 1000) % 30) + 1) * 1000);
      await p.fill("#totp_desactivar input", totp(clave));
      await p.locator("#totp_desactivar button").click();
      await p.waitForSelector("text=Segundo factor desactivado");
      await p.screenshot({ path: nombre("seguridad-desactivado"), fullPage: true });
    }

    if (que === "baja" && modo === "light") {
      // Pedir el borrado (se ve la tira en /configuracion y en /mapa) y cancelarlo.
      await p.goto(`${BASE}/configuracion/datos`);
      await conectado(p);
      await p.fill("#baja_form input", process.env.MAPO_CORREO);
      await p.locator("#baja_form button").click();
      // En Datos la tira no se ve (ahí está el aviso completo).
      await p.getByRole("button", { name: "No borrar mi cuenta" }).waitFor();
      await quieto(p, 800);
      await p.screenshot({ path: nombre("baja-pedida"), fullPage: true });
      await p.goto(`${BASE}/mapa`);
      await conectado(p);
      await quieto(p, 6000);
      await p.screenshot({ path: nombre("baja-mapa") });
      await p.goto(`${BASE}/configuracion/datos`);
      await conectado(p);
      await p.getByRole("button", { name: "No borrar mi cuenta" }).click();
      await p.waitForSelector("#baja_form");
    }

    if (que === "equipos") {
      await p.goto(`${BASE}/teams`);
      await conectado(p);
      // Con una sesión, para ver el desplegable con algo adentro.
      if (await p.getByText("Sin sesiones todavía.").count()) {
        await p.getByRole("link", { name: "Abre una" }).first().click();
        await conectado(p);
        await p.fill("#sesion_form input", "Recorrido de prueba");
        await p.locator("#sesion_form button").click();
        await p.waitForURL(/sesiones/);
        await p.goto(`${BASE}/teams`);
        await conectado(p);
      }
      for (const d of await p.locator("details.equipo-desplegable").all()) await d.evaluate((e) => (e.open = true));
      await quieto(p, 1500);
      await p.screenshot({ path: nombre("equipos"), fullPage: true });
    }

    await p.close();
  });

  await browser.close();
  console.log("listo:", dir);
})();
