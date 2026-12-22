import { Controller } from "@hotwired/stimulus"

// Public pages only (VisitTracking): adds up the seconds the page is in view, and each time it's hidden
// or left sends them, with the browser's time zone, to the server (PageVisitsController). The server
// keeps the largest number it gets, so sending more than once is fine.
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
