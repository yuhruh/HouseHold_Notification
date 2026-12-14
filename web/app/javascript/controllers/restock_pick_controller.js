import { Controller } from "@hotwired/stimulus"

// Restock's "Bought before" chips (supplies/purchases/new): tapping one fills in that product as it
// was bought last time: its name, how many, the price as paid (in its currency), the store, and,
// through pack-size, its pack size. Typing another name lets go of the chip; what was filled stays.
export default class extends Controller {
  static targets = ["chip"]

  pick(event) {
    const chip = event.currentTarget
    const data = chip.dataset
    this.set("product_name", data.product)
    this.set("quantity", data.quantity)
    this.set("paid_currency", data.currency, "change")
    this.set("total_price", data.price)
    this.set("store", data.store)
    this.chipTargets.forEach((each) => each.setAttribute("aria-pressed", each === chip ? "true" : "false"))
  }

  typed(event) {
    const name = event.target.value.trim().replace(/\s+/g, " ")
    this.chipTargets.forEach((each) => each.setAttribute("aria-pressed", each.dataset.product === name ? "true" : "false"))
  }

  // Sets one field and tells the form's other controllers, as typing would (pack size, price lines)
  set(name, value, type = "input") {
    const field = this.element.querySelector(`[name="supply_purchase[${name}]"]`)
    if (!field || value === undefined) return
    if (field.tagName === "SELECT" && ![...field.options].some((option) => option.value === value)) return
    field.value = value
    field.dispatchEvent(new Event(type, { bubbles: true }))
  }
}
