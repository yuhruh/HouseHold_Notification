import { Controller } from "@hotwired/stimulus"

// "It comes in [a box ▾] of [40] [pieces]" on a purchase or an old price (supplies/_pack_size_field).
// - On the item forms Counted in can change: the row shows only for a pack, box or bag (labels has
//   those) and is left out of Save otherwise; what it comes in follows Counted in until it's picked.
// - Each product keeps its own: typing or picking a product bought before (sizes: { "Brand A": [4,
//   "piece"] }, names: { "Brand A": "box" }, "" for no brand, which the item's own name also is) fills
//   both in; a new product clears a size filled that way, never one the person typed, and what it
//   comes in goes back to the item's word.
// - Changing what it comes in tells the form (a change event), so Restock's "Quantity (boxes)" follows.
export default class extends Controller {
  static targets = ["unit", "row", "product", "size", "inner", "name"]
  static values = { labels: Object, sizes: Object, names: Object, word: String, itemName: String, prefilled: Boolean }

  connect() {
    this.filled = this.prefilledValue
    this.toggle()
  }

  // The purchase part of Edit item is reloaded on its own when another product is chosen
  rowTargetConnected() { this.toggle() }

  // A purchase that says what it came in keeps it; one that doesn't follows Counted in
  nameTargetConnected(select) {
    this.picked = select.dataset.chosen === "true"
    this.toggle()
  }

  toggle() {
    if (!this.hasUnitTarget) return
    const shown = Boolean(this.labelsValue[this.unitTarget.value])
    this.rowTargets.forEach((row) => {
      row.hidden = !shown
      // A row on a side of the form that isn't in use (New item's other stock side) stays off
      const away = Boolean(row.parentElement?.closest("[hidden]"))
      row.querySelectorAll("input, select").forEach((field) => { field.disabled = !shown || away })
    })
    if (shown && !this.picked) this.setName(this.unitTarget.value)
  }

  fill() {
    if (!this.hasProductTarget) return
    const name = this.productTarget.value.trim().replace(/\s+/g, " ")
    const key = name === this.itemNameValue ? "" : name
    const known = this.sizesValue[key]
    if (this.hasSizeTarget) {
      if (known) {
        this.sizeTarget.value = known[0]
        if (this.hasInnerTarget) this.innerTarget.value = known[1]
        this.filled = true
      } else if (this.filled) {
        this.sizeTarget.value = ""
        this.filled = false
      }
      this.sizeTarget.dispatchEvent(new Event("change", { bubbles: true }))
    }
    // A product bought before comes in what it came in then, whatever was picked for the last one
    if (known || this.namesValue[key]) this.setName(this.namesValue[key] || this.wordValue)
    else if (!this.picked) this.setName(this.wordValue)
  }

  typed() { this.filled = false }

  named() { this.picked = true }

  // Every "It comes in [a box ▾]" on the form follows (New item has one on each stock side)
  setName(word) {
    if (!word) return
    this.nameTargets.forEach((name) => {
      if (name.value === word || ![...name.options].some((option) => option.value === word)) return
      name.value = word
      name.dispatchEvent(new Event("change", { bubbles: true }))
    })
    this.picked = false
  }
}
