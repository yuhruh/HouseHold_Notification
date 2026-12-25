import { Controller } from "@hotwired/stimulus"

// Public pages only (VisitTracking): reports back as soon as the page opens (0 seconds and the browser's
// time zone), so the visit and its country are kept even if the browser is closed right after. Then
// it adds up the seconds the page is in view and sends them each time it's hidden or left
// (PageVisitsController). The server keeps the largest number it gets, so sending more than once is fine.
export default class extends Controller {
  static values = { url: String, visit: String }

  connect() {
    this.seconds = 0
    this.shownAt = document.visibilityState === "visible" ? Date.now() : null
    this.onVisibility = () => {
      if (document.visibilityState === "hidden") {
        this.pause()
        this.send()
      } else {
        this.shownAt = Date.now()
      }
    }
    document.addEventListener("visibilitychange", this.onVisibility)
    this.send()
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.onVisibility)
    this.pause()
    this.send()
  }

  pause() {
    if (this.shownAt) this.seconds += (Date.now() - this.shownAt) / 1000
    this.shownAt = null
  }

  send() {
    if (!navigator.sendBeacon) return
    const body = new FormData()
    body.append("visit", this.visitValue)
    body.append("seconds", Math.round(this.seconds))
    body.append("tz", Intl.DateTimeFormat().resolvedOptions().timeZone || "")
    navigator.sendBeacon(this.urlValue, body)
  }
}
