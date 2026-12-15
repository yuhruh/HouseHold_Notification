import { Controller } from "@hotwired/stimulus"

// Restock (supplies/purchases/new): what, how many and the price.
// - A product chip fills in that product as it was bought last time: its name, how many, the price as
//   paid (in its currency), the store, and, through pack-size, its pack size. "+ Other" opens the name
//   box for a product not bought before; typing another name lets go of the chip.
// - − and + change how many; the line under them says what there will be ("18 now + 5 = 23 packs").
// - "Not 18?" opens what was left before this purchase (the app's estimate), which the line follows.
// - Bought in packs, boxes or bags, how many is asked in what this product comes in ("Quantity
//   (boxes)", following pack-size's "It comes in"). Counted in packs, a product in another word adds
//   up word by word: "17 packs + 1 box now + 1 box = 17 packs + 2 boxes". Counted in pieces, "= 40
//   pieces" says what they are, and with no size yet More opens on "It comes in", which Save needs.
export default class extends Controller {
  static targets = ["chip", "other", "name", "product", "quantity", "result", "notNow", "before", "left", "quantityLabel", "pieces", "more"]
  // packed: counted in pieces but bought in packs, so what's added is packs × the pack size.
  // stock: counted in packs, what each word has now ({ pack: 17, box: 1 })
  static values = { texts: Object, packed: Boolean, stock: Object }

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
    const whole = (field) => (field && /^\d+$/.test(field.value.trim()) ? parseInt(field.value, 10) : 0)
    const texts = this.textsValue
    const word = this.field("pack_name")?.value
    if (word && texts.words?.[word] && this.hasQuantityLabelTarget) {
      this.quantityLabelTarget.textContent = texts.quantity.replace("%{unit}", texts.words[word].plural)
    }
    const now = whole(this.leftTarget)
    const bought = whole(this.quantityTarget)
    const sizeField = this.field("pack_size")
    const size = whole(sizeField)
    const added = this.packedValue ? bought * (size || 1) : bought
    if (this.hasPiecesTarget) this.piecesTarget.textContent = size ? texts.pieces.replace("%{count}", this.count(added)) : ""
    if (this.packedValue && sizeField && !size && this.hasMoreTarget) this.moreTarget.open = true
    const mixed = this.mixed(now, word, bought)
    this.resultTarget.textContent = mixed || texts.line.replace("%{now}", now).replace("%{added}", added).replace("%{total}", this.count(now + added))
  }

  // Counted in packs with another word in it, now or in what's bought: each word added up. Nil
  // otherwise, or once "Not 18?" has changed what there was
  mixed(now, word, bought) {
    const stock = this.stockValue
    const words = this.textsValue.words
    if (this.packedValue || !words?.[word] || Object.values(stock).reduce((sum, n) => sum + n, 0) !== now) return null
    const after = { ...stock, [word]: (stock[word] || 0) + bought }
    if (Object.keys(after).every((each) => each === this.textsValue.unit || !after[each])) return null
    return this.textsValue.line.replace("%{now}", this.words(stock) || this.count(0)).replace("%{added}", this.word(word, bought)).replace("%{total}", this.words(after))
  }

  count(n) { return (n === 1 ? this.textsValue.one : this.textsValue.other).replace("%{count}", n) }

  word(word, n) { const forms = this.textsValue.words[word]; return (n === 1 ? forms.one : forms.other).replace("%{count}", n) }

  // { pack: 17, box: 1 } as "17 packs + 1 box", the item's own word first
  words(byWord) {
    const order = [this.textsValue.unit, ...Object.keys(this.textsValue.words)]
    return Object.keys(byWord).filter((each) => byWord[each] > 0)
      .sort((a, b) => order.indexOf(a) - order.indexOf(b))
      .map((each) => this.word(each, byWord[each])).join(" + ")
  }

  field(name) { return this.element.querySelector(`[name="supply_purchase[${name}]"]`) }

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
