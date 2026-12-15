// A bill PDF's text, read on the device with pdf.js (loaded only then, from `base` under /vendor)
let pdfLoading = null

function pdfjs(base) {
  pdfLoading ??= import(`${base}pdf.min.mjs`).then((pdfjs) => {
    pdfjs.GlobalWorkerOptions.workerSrc = `${base}pdf.worker.min.mjs`
    return pdfjs
  }).catch((error) => { pdfLoading = null; throw error })
  return pdfLoading
}

// The text pieces of the first 3 pages with where each sits: [{ s, x, y (from the top), w, h }].
// A locked PDF calls askPassword(name, wrong), which resolves with the password, or null to give up
// (the read then fails); opened() is called once the PDF is open
export async function pdfWords(file, { base, askPassword, opened }) {
  const pdf = await pdfjs(base)
  const task = pdf.getDocument({ data: await file.arrayBuffer(), cMapUrl: `${base}cmaps/`, cMapPacked: true, isEvalSupported: false })
  task.onPassword = (update, reason) => {
    askPassword(file.name, reason === pdf.PasswordResponses.INCORRECT_PASSWORD)
      .then((answer) => (answer === null ? task.destroy() : update(answer)))
  }
  const doc = await task.promise
  opened()
  const words = []
  for (let n = 1; n <= Math.min(doc.numPages, 3); n++) {
    const page = await doc.getPage(n)
    const view = page.getViewport({ scale: 1 })
    for (const item of (await page.getTextContent()).items) {
      if (!item.str?.trim()) continue
      const [x, y] = view.convertToViewportPoint(item.transform[4], item.transform[5])
      const round = (v) => Math.round(v * 10) / 10
      words.push({ s: item.str, x: round(x), y: round(y - item.height + (n - 1) * 10000), w: round(item.width), h: round(item.height) })
    }
  }
  doc.destroy()
  return words
}
