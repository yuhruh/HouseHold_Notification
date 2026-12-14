import { Controller } from "@hotwired/stimulus"

// Vehicles › Fill-ups: one button opens every folded month, or folds them all when every one is open.
// Its words follow the months as they are opened and folded one by one. Hidden without JavaScript
export default class extends Controller {
  static targets = ["button"]
  static values = { open: String, fold: String }

  connect() {
    this.sync = this.update.bind(this)
    this.element.addEventListener("toggle", this.sync, true)
    if (this.hasButtonTarget) this.buttonTarget.hidden = false
    this.update()
  }

  disconnect() {
    this.element.removeEventListener("toggle", this.sync, true)
  }

  toggle() {
    const open = this.months.some(month => !month.open)
    this.months.forEach(month => { month.open = open })
    this.update()
  }

  update() {
    if (!this.hasButtonTarget) return
    this.buttonTarget.textContent = this.months.every(month => month.open) ? this.foldValue : this.openValue
  }

  get months() {
    return [...this.element.querySelectorAll("details[data-month]")]
  }
}
