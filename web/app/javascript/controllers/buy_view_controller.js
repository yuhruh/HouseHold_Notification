import { Controller } from "@hotwired/stimulus"

// Where to buy, several brands at several stores: By brand or By store. The choice is remembered on
// this device for every item (localStorage); without storage it opens By brand each time.
const KEY = "whereToBuyView"

export default class extends Controller {
  static targets = ["button", "panel"]

  connect() {
    let saved = null
    try { saved = localStorage.getItem(KEY) } catch (_) {}
    if (saved === "brand" || saved === "store") this.show(saved)
  }

  pick(event) {
    this.show(event.params.view)
    try { localStorage.setItem(KEY, event.params.view) } catch (_) {}
  }

  show(view) {
    this.panelTargets.forEach((panel) => { panel.hidden = panel.dataset.view !== view })
    this.buttonTargets.forEach((button) => {
      const on = button.dataset.view === view
      button.setAttribute("aria-pressed", on)
      button.classList.toggle("bg-blue-200", on)
      button.classList.toggle("bg-white", !on)
    })
  }
}
