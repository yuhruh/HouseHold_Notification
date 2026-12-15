import { frame, loadScript } from "controllers/bill_scan/image"

// The bill's Code 39 barcodes (三段式條碼): the browser's own BarcodeDetector where it reads Code 39
// (Android Chrome, Samsung Internet, desktop Chrome), otherwise ZXing, loaded only then (iPhone and
// iPad in any browser, Safari, Firefox). Checked by what the browser can do, not by its name.
const ZXING_URL = "/vendor/zxing-0.21.3.min.js"
let zxingLoading = null

// A function from a canvas to the barcode texts on it
export async function barcodeDecoder() {
  if ("BarcodeDetector" in window) {
    const formats = await window.BarcodeDetector.getSupportedFormats().catch(() => [])
    if (formats.includes("code_39")) {
      const detector = new window.BarcodeDetector({ formats: ["code_39"] })
      return async (canvas) => (await detector.detect(canvas).catch(() => [])).map((code) => code.rawValue)
    }
  }
  zxingLoading ??= loadScript(ZXING_URL, "ZXing").catch((error) => { zxingLoading = null; throw error })
  const ZXing = await zxingLoading
  const hints = new Map([[ZXing.DecodeHintType.POSSIBLE_FORMATS, [ZXing.BarcodeFormat.CODE_39]], [ZXing.DecodeHintType.TRY_HARDER, true]])
  const reader = new ZXing.MultiFormatReader()
  reader.setHints(hints)
  // ZXing returns one barcode per image, so read overlapping horizontal strips, one barcode each
  return async (canvas) => {
    const codes = new Set()
    const strip = Math.max(40, Math.round(canvas.height / 6))
    for (let y = 0; y + strip <= canvas.height; y += Math.round(strip / 2)) {
      const part = frame(canvas, canvas.width, strip, null, y)
      try {
        const bitmap = new ZXing.BinaryBitmap(new ZXing.HybridBinarizer(new ZXing.HTMLCanvasElementLuminanceSource(part)))
        codes.add(reader.decode(bitmap).getText())
      } catch (_) { /* nothing in this strip */ }
      reader.reset()
    }
    return [...codes]
  }
}
