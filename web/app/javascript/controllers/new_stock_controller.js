import { Controller } from "@hotwired/stimulus"

// New item's stock (supplies/_new_stock): "Just bought" or "Already had some". Only the side chosen
// is sent: the other's fields are disabled. Just bought says what there will be ("You'll have 6");
// "Used some already?" swaps that line for a box asking what's left now.
export default class extends Controller {
  static targets = ["bought", "had", "quantity", "result", "count", "left"]

  connect() {
    this.apply()
    this.render()
  }

  choose() { this.apply() }

  usedSome() {
    this.resultTarget.hidden = true
    this.leftTarget.hidden = false
    this.enable(this.leftTarget, true)
    this.leftTarget.querySelector("input")?.focus()
  }

  render() {
    const quantity = this.quantityTarget.value.trim()
    this.countTarget.textContent = quantity
    if (this.leftTarget.hidden) this.resultTarget.hidden = quantity === ""
  }

  apply() {
    const had = this.element.querySelector("input[name=stock_source]:checked")?.value === "had"
    this.boughtTarget.hidden = had
    this.hadTarget.hidden = !had
    this.enable(this.boughtTarget, !had)
    this.enable(this.hadTarget, had)
  }

  // Turns a part's fields on or off. Fields inside something hidden within it stay off: the left-now
  // box until it's opened, a pack size row the unit doesn't use, the paid panel while closed. The made-date
  // box under Expires isn't one of them: its fields have no name, and it opens without telling us
  enable(scope, on) {
    scope.querySelectorAll("input, select, textarea").forEach((field) => {
      if (field.closest("[data-expiry-calc-box]")) return void (field.disabled = !on)
      const hidden = field.parentElement.closest("[hidden]")
      field.disabled = !on || Boolean(hidden && hidden !== scope && scope.contains(hidden))
    })
  }
}
