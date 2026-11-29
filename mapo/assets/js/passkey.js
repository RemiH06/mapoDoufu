// Passkeys (WebAuthn): entrar y agregar una. El servidor revisa todo (wax_);
// aquí solo se pasa el reto al navegador y la respuesta al servidor. Los
// binarios viajan en base64url.

const b64 = (buf) =>
  btoa(String.fromCharCode(...new Uint8Array(buf)))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "")

const bin = (s) =>
  Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0))

const credenciales = (l) => (l || []).map((c) => ({...c, id: bin(c.id)}))

// Por la tailnet (otro nombre) las passkeys no sirven: ni se ofrecen.
const disponible = (rp) =>
  !!window.PublicKeyCredential &&
  !!rp && (location.hostname === rp || location.hostname.endsWith("." + rp))

const MENSAJES = {
  NotAllowedError: "Se canceló o pasó el tiempo. Vuelve a intentarlo.",
  InvalidStateError: "Este dispositivo ya tiene una passkey de tu cuenta.",
  SecurityError: "Las passkeys no sirven en esta dirección.",
}

function mostrarError(el, e) {
  const p = el.querySelector("[data-passkey-error]")
  if (!p) return
  p.textContent = MENSAJES[e?.name] || "El navegador no pudo usar la passkey."
  p.hidden = false
}

async function firmar(el, mediation, signal) {
  const para = el.dataset.para ? "?para=" + el.dataset.para : ""
  const r = await fetch("/users/passkey/reto" + para, {credentials: "same-origin"})
  if (!r.ok) throw new Error("reto")
  const o = await r.json()

  const cred = await navigator.credentials.get({
    publicKey: {...o, challenge: bin(o.challenge), allowCredentials: credenciales(o.allowCredentials)},
    mediation,
    signal,
  })
  if (!cred) return

  const f = el.querySelector("form[data-passkey-form]")
  const res = cred.response
  const campos = {
    rawId: b64(cred.rawId),
    authenticatorData: b64(res.authenticatorData),
    signature: b64(res.signature),
    clientDataJSON: b64(res.clientDataJSON),
    userHandle: res.userHandle ? b64(res.userHandle) : "",
  }
  for (const [k, v] of Object.entries(campos)) f.querySelector(`[name="passkey[${k}]"]`).value = v
  // El de la página: el formulario puede venir de un render anterior de la LiveView.
  const csrf = document.querySelector("meta[name='csrf-token']")?.content
  if (csrf) f.querySelector("[name='_csrf_token']").value = csrf
  f.submit()
}

// Entrar: el botón y, donde el navegador lo permite, la sugerencia en el campo
// de correo (autocomplete="username webauthn"), que espera en segundo plano.
export function iniciarEntrada(el) {
  if (!disponible(el.dataset.rp)) return
  el.hidden = false

  const esperarSugerencia = async () => {
    if (!el.dataset.sugerir || !(await PublicKeyCredential.isConditionalMediationAvailable?.())) return
    el._abortar = new AbortController()
    try {
      await firmar(el, "conditional", el._abortar.signal)
    } catch (e) {
      if (e?.name !== "AbortError") mostrarError(el, e)
    }
  }

  el.querySelector("[data-passkey-boton]")?.addEventListener("click", async () => {
    el._abortar?.abort()
    el._abortar = null
    try {
      await firmar(el, "optional")
    } catch (e) {
      mostrarError(el, e)
    }
  })

  esperarSugerencia()
}

// Agregar, en Configuración: el reto lo da la LiveView y la respuesta regresa a
// ella. Ella guarda o explica el error.
export const PasskeyNueva = {
  mounted() {
    if (!window.PublicKeyCredential) {
      this.el.querySelector("[data-passkey-sin-soporte]")?.removeAttribute("hidden")
      return
    }
    this.el.addEventListener("click", (ev) => {
      if (ev.target.closest("[data-passkey-agregar]")) this.agregar()
    })
  },

  agregar() {
    this.pushEvent("passkey_empezar", {}, async ({opciones}) => {
      if (!opciones) return
      try {
        const cred = await navigator.credentials.create({
          publicKey: {
            ...opciones,
            challenge: bin(opciones.challenge),
            user: {...opciones.user, id: bin(opciones.user.id)},
            excludeCredentials: credenciales(opciones.excludeCredentials),
          },
        })
        this.pushEvent("passkey_crear", {
          attestationObject: b64(cred.response.attestationObject),
          clientDataJSON: b64(cred.response.clientDataJSON),
          transports: cred.response.getTransports?.() || [],
        })
      } catch (e) {
        this.pushEvent("passkey_fallo", {motivo: e?.name || "otro"})
      }
    })
  },
}

export const Passkey = {
  mounted() { iniciarEntrada(this.el) },
  destroyed() { this.el._abortar?.abort() },
}

// Páginas sin LiveView (el segundo paso).
document.querySelectorAll("[data-passkey-estatico]").forEach(iniciarEntrada)
