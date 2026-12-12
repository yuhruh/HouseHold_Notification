import { Controller } from "@hotwired/stimulus"

// Plan a purchase (supplies/plans/_card): the answer follows the fields as you type. Only the
// result frame is reloaded, so the fields keep their focus.
// − and + change How many by one; typing in a field asks again after a short pause. "Buy 10
// instead" also writes 10 into the field, so the field shows the number the answer is for.
// "Buy 12 anyway" is only on the one request it's clicked for: the next change asks afresh.
export default class extends Controller {
  static targets = ["form", "quantity"]

  disconnect() {
    clearTimeout(this.timer)
  }

  step(event) {
    const now = parseInt(this.quantityTarget.value, 10) || 1
    this.quantityTarget.value = Math.min(Math.max(now + Number(event.params.by), 1), 9999)
    this.ask(0)
  }

  changed() {
    this.ask(300)
  }

  take(event) {
    this.quantityTarget.value = event.params.quantity
  }

  ask(wait) {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.formTarget.requestSubmit(), wait)
  }
}
