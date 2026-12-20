import { Controller } from "@hotwired/stimulus"

// Spending › Export: the button opens the sheet (spendings/_export) instead of its page. As a pick is
// made (All, a year, From… to…) the line above Download says how many spendings the CSV will hold, from
// each month's count. None: Download is off and the line says so. The file downloads on its own, so
// the sheet closes and a ✓ line on the page says what was saved.
export default class extends Controller {
  static targets = ["dialog", "pick", "range", "line", "download", "done"]
  static values = { counts: Object, words: Object }

  connect() {
    this.update()
  }

  open(event) {
    if (!this.hasDialogTarget) return
    event.preventDefault()
    this.update()
    this.dialogTarget.showModal()
  }

  close() {
    if (this.hasDialogTarget) this.dialogTarget.close()
  }

  backdrop(event) {
    if (event.target === this.dialogTarget) this.close()
  }

  update() {
    if (!this.hasLineTarget) return
    const pick = this.pickTargets.find((radio) => radio.checked)
    const value = pick ? pick.value : "all"
    if (this.hasRangeTarget) this.rangeTarget.hidden = value !== "range"
    const months = Object.keys(this.countsValue)
    let chosen = months
    let label = pick ? pick.dataset.label : ""
    if (/^\d{4}$/.test(value)) chosen = months.filter((m) => m.startsWith(value))
    if (value === "range") {
      const from = this.element.querySelector("[name=from]")
      const to = this.element.querySelector("[name=to]")
      const [a, b] = [from.value, to.value].sort()
      chosen = months.filter((m) => m >= a && m <= b)
      label = `${from.selectedOptions[0].text} – ${to.selectedOptions[0].text}`
    }
    this.count = chosen.reduce((sum, m) => sum + this.countsValue[m], 0)
    this.label = label
    this.downloadTarget.disabled = this.count === 0
    this.lineTarget.replaceChildren()
    if (this.count === 0) {
      this.lineTarget.textContent = this.wordsValue.nothing
      return
    }
    const bold = document.createElement("b")
    bold.textContent = this.plural(this.wordsValue.count)
    this.lineTarget.append(bold, ` · ${label} · CSV`)
  }

  downloaded() {
    setTimeout(() => this.close(), 300)
    if (!this.hasDoneTarget) return
    this.doneTarget.textContent = `✓ ${this.plural(this.wordsValue.done).replace("%{what}", this.label)}`
    this.doneTarget.hidden = false
  }

  plural(forms) {
    return (this.count === 1 ? forms.one : forms.other).replace("%{count}", this.count.toLocaleString())
  }
}
