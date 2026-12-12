import { Controller } from "@hotwired/stimulus"

// "Used 1 bottle ▾" (supplies/actions): How many did you use? 2 · 3 · 4 · 6 or Other (a box for any
// number) only pick; Save records it and says how many ("Save: used 3 bottles"). Save is off until there
// is a whole number from 1 up to the last count; more than that turns "N left" red. Without JavaScript
// Save is always on and the server checks the number
export default class extends Controller {
  static targets = ["choice", "input", "save", "left"]
  static values = { level: Number }

  connect() { this.update() }

  pick() {
    this.inputTarget.value = ""
    this.update()
  }

  typed() {
    if (this.inputTarget.value.trim() !== "") this.choiceTargets.forEach((choice) => { choice.checked = false })
    this.update()
  }

  update() {
    const amount = this.amount()
    const tooMany = amount !== null && amount > this.levelValue
    const save = this.saveTarget
    save.disabled = amount === null || tooMany
    save.textContent = save.disabled ? save.dataset.plain : save.dataset.template.replace("__AMOUNT__", this.count(amount))
    this.leftTarget.classList.toggle("text-red-700", tooMany)
    this.leftTarget.classList.toggle("font-bold", tooMany)
  }

  // The number picked or typed (digits typed on a Chinese keyboard, "３", count too, as on the server)
  amount() {
    const picked = this.choiceTargets.find((choice) => choice.checked)
    if (picked) return Number(picked.value)
    const raw = this.inputTarget.value.trim().replace(/[０-９]/g, (digit) => String.fromCharCode(digit.charCodeAt(0) - 0xfee0))
    return /^\d+$/.test(raw) && Number(raw) > 0 ? Number(raw) : null
  }

  count(amount) {
    return amount === 1 ? this.saveTarget.dataset.one : this.saveTarget.dataset.many.replace("__N__", amount)
  }
}
