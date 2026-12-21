import { Controller } from "@hotwired/stimulus"

// Settings › Payment Methods: a row's ⋯ menu (Edit, Archive, Delete). Closes when Delete opens its
// "why" line, on a click elsewhere, or on Escape
export default class extends Controller {
  connect() {
    this.outside = (event) => { if (!this.element.contains(event.target)) this.close() }
    this.escape = (event) => { if (event.key === "Escape" && this.element.open) { this.close(); this.element.querySelector("summary").focus() } }
    document.addEventListener("click", this.outside)
    document.addEventListener("keydown", this.escape)
  }

  disconnect() {
    document.removeEventListener("click", this.outside)
    document.removeEventListener("keydown", this.escape)
  }

  close() { this.element.open = false }
}
