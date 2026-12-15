import { loadScript } from "controllers/bill_scan/image"

// A bill photo's text, read on the device with Tesseract (繁體中文 + English, under /vendor, loaded only
// when a photo has no barcodes). The photo is never uploaded.
const TESSERACT = "/vendor/tesseract-5.1.1"
let ocrLoading = null

// Started loading already (this page visit): the next read is quicker
export const ocrStarted = () => ocrLoading !== null

// One reader per page visit, kept for the next photo
export function ocrWorker() {
  ocrLoading ??= loadScript(`${TESSERACT}/tesseract.min.js`, "Tesseract").then((Tesseract) => Tesseract.createWorker(["chi_tra", "eng"], 1, {
    workerPath: `${TESSERACT}/worker.min.js`, corePath: `${TESSERACT}/core`, langPath: `${TESSERACT}/lang`, workerBlobURL: false, gzip: true
  })).catch((error) => { ocrLoading = null; throw error })
  return ocrLoading
}

// Tesseract's words in the PDF's shape, [{ s, x, y, w, h }], so Records::BillPdfParser reads them the
// same way: every word of a line gets the line's place and letter height (a photo taken at a slight
// angle still reads as lines), and the page is scaled so a line is about 10 high, as in a PDF (pt)
export function photoWords(data) {
  const median = (values) => values.sort((a, b) => a - b)[Math.floor(values.length / 2)]
  const lines = (data?.lines || []).map((line) => {
    const words = (line.words || []).filter((word) => word.confidence >= 30 && word.text?.trim())
    if (!words.length) return null
    const h = median(words.map((word) => word.bbox.y1 - word.bbox.y0))
    const middle = median(words.map((word) => (word.bbox.y0 + word.bbox.y1) / 2))
    return { words, h, y: middle - h / 2 }
  }).filter((line) => line && line.h > 0)
  if (!lines.length) return []
  const scale = 10 / median(lines.map((line) => line.h))
  const round = (v) => Math.round(v * scale * 10) / 10
  return lines.flatMap((line) => line.words.map((word) => ({
    s: word.text.trim(), x: round(word.bbox.x0), y: round(line.y), w: round(word.bbox.x1 - word.bbox.x0), h: round(line.h)
  })))
}
