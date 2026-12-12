import { Controller } from "@hotwired/stimulus"

// The ✓ line after Used (supplies/used_line): goes after 8 seconds, and says so first (used-line:gone),
// so the list can move the item to its new place (supplies-order#lineGone)
export default class extends Controller {
  connect() { this.timer = setTimeout(() => this.done(), 8000) }
  disconnect() { clearTimeout(this.timer) }

  done() {
    this.dispatch("gone")
    this.element.remove()
  }
}
