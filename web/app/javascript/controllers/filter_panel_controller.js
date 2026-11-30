import { Controller } from "@hotwired/stimulus"

const KEY = "suppliesFiltersOpen"

// Supplies › All on a phone or small window: the Filters button opens the chips in a card. Each chip
// reloads the list, so the card remembers it was open for this browser tab (sessionStorage) and opens
// again, to pick several in a row; the button or Done closes it, and so does leaving Supplies
// (supplies_view_controller). From lg the chips are always out and the button is hidden
export default class extends Controller {
  static targets = ["button", "panel"]

  connect() {
    let open = false
    try { open = sessionStorage.getItem(KEY) === "1" } catch {}
    this.show(open)
  }

  toggle() {
    this.show(this.buttonTarget.getAttribute("aria-expanded") !== "true", true)
  }

  close() {
    this.show(false, true)
    this.buttonTarget.focus()
  }

  show(open, save = false) {
    this.buttonTarget.setAttribute("aria-expanded", String(open))
    this.panelTarget.classList.toggle("max-lg:hidden", !open)
    if (!save) return
    try {
      if (open) sessionStorage.setItem(KEY, "1")
      else sessionStorage.removeItem(KEY)
    } catch {
      // No storage: the card still opens and closes, it just closes again after each pick
    }
  }
}
