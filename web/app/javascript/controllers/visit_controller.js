import { Controller } from "@hotwired/stimulus"

// Public pages only (VisitTracking): reports back as soon as the page opens (0 seconds and the browser's
// time zone), so the visit and its country are kept even if the browser is closed right after. Then
// it adds up the seconds the page is in view and sends them each time it's hidden or left
// (PageVisitsController). The server keeps the largest number it gets, so sending more than once is fine.
// The first scroll, tap, click or key press sends once more with engaged=1: only a touched page counts
// as a person's, because scanners that run pages in a real browser load them but don't touch them.
const TOUCHES = ["pointerdown", "keydown", "scroll", "wheel", "touchstart"]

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
    this.engaged = false
    this.onTouch = () => {
      if (this.engaged) return
      this.engaged = true
      this.stopListening()
      this.send()
    }
    TOUCHES.forEach(type => window.addEventListener(type, this.onTouch, { passive: true, capture: true }))
    this.send()
  }

  stopListening() {
    TOUCHES.forEach(type => window.removeEventListener(type, this.onTouch, { capture: true }))
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.onVisibility)
    this.stopListening()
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
    if (this.engaged) body.append("engaged", "1")
    navigator.sendBeacon(this.urlValue, body)
  }
}
