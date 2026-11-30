// Foto de perfil (sesión 29): la imagen que se elige se recorta cuadrada al
// centro, se reduce a 256 px y se vuelve a codificar en JPEG antes de subir. Así
// no sale del navegador la foto original ni su EXIF (en un celular trae el lugar
// donde se tomó), y pesa unos 20 KB. La sube el upload `foto` de LiveView; el
// servidor revisa que sea JPEG y su tamaño (Mapo.Accounts.Foto).

const LADO = 256
const CALIDAD = 0.85

async function reducir(archivo) {
  // createImageBitmap ya aplica la orientación del EXIF; el lienzo no la copia.
  const imagen = await createImageBitmap(archivo, {imageOrientation: "from-image"})
  const corte = Math.min(imagen.width, imagen.height)
  const lienzo = document.createElement("canvas")
  lienzo.width = lienzo.height = LADO
  const c = lienzo.getContext("2d")
  c.imageSmoothingQuality = "high"
  c.drawImage(imagen, (imagen.width - corte) / 2, (imagen.height - corte) / 2, corte, corte, 0, 0, LADO, LADO)
  imagen.close?.()
  const blob = await new Promise(listo => lienzo.toBlob(listo, "image/jpeg", CALIDAD))
  if (!blob) throw new Error("sin jpeg")
  return new File([blob], "foto.jpg", {type: "image/jpeg"})
}

export const FotoPerfil = {
  mounted() {
    this.el.addEventListener("change", async e => {
      const entrada = e.target.closest("[data-foto]")
      const archivo = entrada?.files?.[0]
      if (!archivo) return
      entrada.value = ""
      try {
        this.upload(this.el.dataset.upload, [await reducir(archivo)])
      } catch {
        // Un formato que el navegador no sabe abrir (HEIC en algunos).
        this.pushEvent("foto_ilegible", {})
      }
    })
  },
}
