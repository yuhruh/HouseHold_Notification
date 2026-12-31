import { Controller } from "@hotwired/stimulus"

// The ✓ line after Used (supplies/used_line): goes after 8 seconds, and says so first (used-line:gone),
// so the list can move the item to its new place (supplies-order#lineGone). The row, card or Forecast
// card it's in stops being green and showing "8 → 7" with it (data-used-flash, supply_used_flash)
export default class extends Controller {
  connect() {
    this.timer = setTimeout(() => this.done(), 8000)
  }
  disconnect() { clearTimeout(this.timer) }

  done() {
    this.dispatch("gone")
    this.element.closest("[data-used-flash]")?.removeAttribute("data-used-flash")
    this.element.remove()
  }
}
