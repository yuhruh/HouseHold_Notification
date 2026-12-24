import { Controller } from "@hotwired/stimulus"

// Ledger home starter cards (households/_cards): ✕ turns one off for this member and leaves a line
// with Undo until the page is left; Undo turns it back on. Kept on the account (DashboardCardsController)
export default class extends Controller {
  static targets = [ "starter" ]
  static values = { url: String }

  hide({ params: { part } }) { this.set(part, true) }
  undo({ params: { part } }) { this.set(part, false) }

  set(part, hidden) {
    const starter = this.starterTargets.find((el) => el.dataset.part === part)
    if (!starter) return
    starter.querySelector("[data-role=card]").hidden = hidden
    starter.querySelector("[data-role=undo]").hidden = !hidden
    const token = document.querySelector("meta[name=csrf-token]")?.content
    const url = `${this.urlValue.replace("KEY", encodeURIComponent(part))}?hidden=${hidden ? 1 : 0}`
    fetch(url, { method: "PATCH", headers: { "X-CSRF-Token": token }, keepalive: true }).catch(() => {})
  }
}
