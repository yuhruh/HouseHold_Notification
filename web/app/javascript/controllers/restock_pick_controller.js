import { Controller } from "@hotwired/stimulus"

// Restock (supplies/purchases/new): what, how many and the price.
// - A product chip fills in that product as it was bought last time: its name, how many, the price as
//   paid (in its currency), the store, and, through pack-size, its pack size. "+ Other" opens the name
//   box for a product not bought before; typing another name lets go of the chip.
// - − and + change how many; the line under them says what there will be ("18 now + 5 = 23 packs").
// - "Not 18?" opens what was left before this purchase (the app's estimate), which the line follows.
export default class extends Controller {
  static targets = ["chip", "other", "name", "product", "quantity", "result", "notNow", "before", "left"]
  // packed: counted in pieces but bought in packs, so what's added is packs × the pack size
  static values = { texts: Object, packed: Boolean }

  connect() { this.render() }

  pick(event) {
    const chip = event.currentTarget
    const data = chip.dataset
    this.set("product_name", data.product)
    this.set("quantity", data.quantity)
    this.set("paid_currency", data.currency, "change")
    this.set("total_price", data.price)
    this.set("store", data.store)
    this.press(chip)
    if (this.hasNameTarget && this.hasOtherTarget) this.nameTarget.hidden = true
  }

  other() {
    this.press(this.otherTarget)
    this.nameTarget.hidden = false
    this.set("product_name", "")
    this.productTarget.focus()
  }

  typed(event) {
    const name = event.target.value.trim().replace(/\s+/g, " ")
    const chip = this.chipTargets.find((each) => each.dataset.product === name)
    if (chip) this.press(chip)
    else if (this.hasOtherTarget) this.press(this.otherTarget)
  }

  fewer() { this.step(-1) }
  more() { this.step(1) }

  step(by) {
    const field = this.quantityTarget
    field.value = Math.max(1, (parseInt(field.value, 10) || 0) + by)
    field.dispatchEvent(new Event("input", { bubbles: true }))
  }

  openBefore() {
    this.beforeTarget.hidden = false
    this.notNowTarget.hidden = true
    this.leftTarget.focus()
    this.leftTarget.select()
  }

  // "18 now + 5 = 23 packs"; in pieces, 2 packs of 4: "18 now + 8 = 26 pieces"
  render() {
    if (!this.hasResultTarget) return
    const whole = (field) => (/^\d+$/.test(field.value.trim()) ? parseInt(field.value, 10) : 0)
    const now = whole(this.leftTarget)
    const size = this.element.querySelector('[name="supply_purchase[pack_size]"]')
    const added = whole(this.quantityTarget) * (this.packedValue && size ? whole(size) || 1 : 1)
    const total = now + added
    const count = (total === 1 ? this.textsValue.one : this.textsValue.other).replace("%{count}", total)
    this.resultTarget.textContent = this.textsValue.line.replace("%{now}", now).replace("%{added}", added).replace("%{total}", count)
  }

  press(chosen) {
    ;[...this.chipTargets, ...this.otherTargets].forEach((each) => each.setAttribute("aria-pressed", each === chosen ? "true" : "false"))
  }

  // Sets one field and tells the form's other controllers, as typing would (pack size, price lines, the line)
  set(name, value, type = "input") {
    const field = this.element.querySelector(`[name="supply_purchase[${name}]"]`)
    if (!field || value === undefined) return
    if (field.tagName === "SELECT" && ![...field.options].some((option) => option.value === value)) return
    field.value = value
    field.dispatchEvent(new Event(type, { bubbles: true }))
  }
}
