import { Controller } from "@hotwired/stimulus"

// Spending › Find: the results follow what you type, after a short pause (typed), or straight away for a
// filter picked (submit). While a Chinese or Japanese word is still being composed, wait for it.
export default class extends Controller {
  static targets = ["words"]

  typed(event) {
    if (event.isComposing) return
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.submit(), 350)
  }

  submit() {
    clearTimeout(this.timer)
    this.element.requestSubmit()
  }

  disconnect() {
    clearTimeout(this.timer)
  }
}
