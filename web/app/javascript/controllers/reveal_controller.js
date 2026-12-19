import { Controller } from "@hotwired/stimulus"

// A line kept hidden until asked for (Payment Methods: Delete on a used method says why and offers Archive):
// show opens it and moves to its first button; hide closes it and goes back to what opened it
export default class extends Controller {
  static targets = ["panel", "opener"]

  show() {
    this.panelTarget.hidden = false
    this.panelTarget.querySelector("button, a")?.focus()
  }

  hide() {
    this.panelTarget.hidden = true
    if (this.hasOpenerTarget) this.openerTarget.focus()
  }
}
