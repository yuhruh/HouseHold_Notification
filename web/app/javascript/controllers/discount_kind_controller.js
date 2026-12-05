import { Controller } from "@hotwired/stimulus"

// Record Payment › card discount › "Kind" (optional), one line: LINE Points, Pi 幣, 全支付…
// Typing a discount, or picking a payment method while there is one, fills in that method's kind from its
// last bill with a discount ("LINE Points · like last time", with Change). Change shows the kinds used
// before as a row of chips you swipe: tap one to pick it, tap the picked one again for no kind. + Other…
// types a new one.
// The text field is the value sent; without JavaScript it's all that shows, with the kinds as suggestions
export default class extends Controller {
  static targets = ["field", "filled", "filledName", "filledWhy", "chips", "chip", "otherRow", "otherButton"]
  static values = { byMethod: Object, why: String }

  connect() {
    this.auto = false
    this.otherButtonTargets.forEach((el) => { el.hidden = false })
    this.show(this.value ? "filled" : "chips")
  }

  // The discount opened or the payment method changed: fill in the method's last kind, unless one was
  // picked or typed here
  fill(event) {
    if (this.value && !this.auto) return
    const method = event.detail || {}
    const kind = this.byMethodValue[method.id]
    if (kind) {
      this.set(kind, true, this.whyValue.replace("%{method}", method.name))
      this.show("filled")
    } else {
      this.set("", false)
      this.show("chips")
    }
  }

  clear() {
    this.set("", false)
    this.show("chips")
  }

  change() {
    this.show("chips")
  }

  pick(event) {
    const kind = event.params.kind
    this.set(this.value === kind ? "" : kind, false)
    this.show("chips")
  }

  other() {
    this.before = this.value
    this.set("", false)
    this.show("other")
    this.fieldTarget.focus()
  }

  ok() {
    const kind = this.fieldTarget.value.trim().replace(/\s+/g, " ")
    this.set(kind, false)
    this.show(kind ? "filled" : "chips")
  }

  cancel() {
    this.set(this.before || "", false)
    this.show("chips")
  }

  set(kind, auto, why = "") {
    this.fieldTarget.value = kind
    this.auto = auto
    this.why = why
  }

  show(mode) {
    this.filledTarget.hidden = mode !== "filled"
    this.chipsTarget.hidden = mode !== "chips"
    this.otherRowTarget.hidden = mode !== "other"
    this.filledNameTarget.textContent = this.value
    this.filledWhyTarget.textContent = this.auto && this.why ? `· ${this.why}` : ""
    this.chipTargets.forEach((chip) => chip.setAttribute("aria-pressed", String(chip.dataset.discountKindKindParam === this.value)))
  }

  get value() {
    return this.fieldTarget.value.trim()
  }
}
