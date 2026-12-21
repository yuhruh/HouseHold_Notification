import { Controller } from "@hotwired/stimulus"

// Edit item's unit lists (Counted in; "It comes in … of [unit]"): adds "＋ New unit…" at the end of
// the list (only with JavaScript: the box saves through supply_units#create). Picking it opens a small
// box under the list: the word for one and for many (Chinese: one word), and how it will read. Add
// saves it for the whole household, puts it in every unit list on the page and picks it in this one;
// a word that is already there comes back as that one. Cancel or Escape puts the list back as it was.
// The box's fields have no names, so the item form never sends them.
export default class extends Controller {
  static targets = ["select", "box", "one", "other", "preview", "error", "add"]
  static values = { url: String, label: String, preview: String, plural: Boolean, inside: Boolean }

  connect() {
    if (!this.selectTarget.querySelector("option[value='__new__']")) {
      this.selectTarget.add(new Option(this.labelValue, "__new__"))
    }
    this.previous = this.selectTarget.value
    this.selectTarget.addEventListener("change", this.picked)
  }

  disconnect() {
    this.selectTarget.removeEventListener("change", this.picked)
  }

  picked = () => {
    if (this.selectTarget.value !== "__new__") {
      this.previous = this.selectTarget.value
      return
    }
    // Back to what it was; the list's other listeners hear that too
    this.selectTarget.value = this.previous
    this.selectTarget.dispatchEvent(new Event("change", { bubbles: true }))
    this.open()
  }

  open() {
    this.boxTarget.hidden = false
    this.errorTarget.hidden = true
    this.oneTarget.value = ""
    if (this.hasOtherTarget) { this.otherTarget.value = ""; delete this.otherTarget.dataset.typed }
    this.show()
    this.oneTarget.focus()
  }

  cancel() {
    this.boxTarget.hidden = true
    this.selectTarget.focus()
  }

  key(event) {
    if (event.key === "Escape") { event.preventDefault(); this.cancel() }
    if (event.key === "Enter") { event.preventDefault(); this.add() }
  }

  // English: "Many" follows "One" until it is typed in itself
  typedOne() {
    if (this.hasOtherTarget && !this.otherTarget.dataset.typed) this.otherTarget.value = this.guess(this.oneTarget.value.trim())
    this.show()
  }

  typedOther() {
    this.otherTarget.dataset.typed = "1"
    this.show()
  }

  guess(word) {
    if (!word || !this.pluralValue) return word
    if (/(s|x|z|ch|sh)$/i.test(word)) return `${word}es`
    if (/[^aeiou]y$/i.test(word)) return `${word.slice(0, -1)}ies`
    return `${word}s`
  }

  show() {
    const one = this.oneTarget.value.trim()
    const other = this.hasOtherTarget ? this.otherTarget.value.trim() || one : one
    this.previewTarget.hidden = !one
    this.previewTarget.textContent = this.previewValue.replaceAll("%{one}", one).replaceAll("%{other}", other)
    this.addTarget.disabled = !one
  }

  async add() {
    const one = this.oneTarget.value.trim()
    if (!one) return
    this.addTarget.disabled = true
    try {
      const response = await fetch(this.urlValue, {
        method: "POST",
        headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
        body: JSON.stringify({ one, other: this.hasOtherTarget ? this.otherTarget.value.trim() : "", inside: this.insideValue })
      })
      const unit = await response.json()
      if (!response.ok) return this.fail(unit.error)
      this.put(unit)
      this.boxTarget.hidden = true
      this.selectTarget.value = unit.key
      this.previous = unit.key
      this.selectTarget.dispatchEvent(new Event("change", { bubbles: true }))
      this.selectTarget.focus()
    } catch {
      this.fail(this.element.dataset.newUnitOffline)
    } finally {
      this.addTarget.disabled = false
    }
  }

  // Every unit list on the page gets a unit the household just added (before its "＋ New unit…")
  put(unit) {
    document.querySelectorAll("select[data-unit-list]").forEach((list) => {
      if (list.querySelector(`option[value="${CSS.escape(unit.key)}"]`)) return
      list.add(new Option(unit.label, unit.key), list.querySelector("option[value='__new__']"))
    })
  }

  fail(message) {
    this.errorTarget.textContent = message
    this.errorTarget.hidden = false
  }
}
