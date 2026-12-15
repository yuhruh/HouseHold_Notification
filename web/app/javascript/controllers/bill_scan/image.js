// A canvas of an image or video frame for the bill readers (bill_scan_controller): scaled down to
// `maxEdge` when given, or a horizontal strip of `height` from y
export function frame(source, width, height, maxEdge = 1600, y = null) {
  const canvas = document.createElement("canvas")
  const context = canvas.getContext("2d", { willReadFrequently: true })
  if (y !== null) {
    canvas.width = width
    canvas.height = height
    context.drawImage(source, 0, y, width, height, 0, 0, width, height)
  } else {
    const scale = maxEdge ? Math.min(1, maxEdge / Math.max(width, height)) : 1
    canvas.width = Math.round(width * scale)
    canvas.height = Math.round(height * scale)
    context.drawImage(source, 0, 0, canvas.width, canvas.height)
  }
  return canvas
}

// A script under /vendor, added to the page once; resolves with the global it defines
export function loadScript(src, global) {
  if (window[global]) return Promise.resolve(window[global])
  return new Promise((resolve, reject) => {
    const script = document.createElement("script")
    script.src = src
    script.onload = () => resolve(window[global])
    script.onerror = () => { script.remove(); reject(new Error(`${global} didn't load`)) }
    document.head.append(script)
  })
}
