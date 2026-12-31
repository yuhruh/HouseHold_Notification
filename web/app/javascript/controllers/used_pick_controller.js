import { Controller } from "@hotwired/stimulus"

// "Which one did you use?" (supplies/used_pick): a radio line per brand or batch, and how many, typed or
// with − and +. As you type: "46 → 43 left"; more than the line picked has, when the lines under it have
// the rest, a blue note ("Only 2 in that one: 2 from Apr 08 + 1 from May 11") with "Use 2 instead", and
// `here` set so the server takes the same split (Supplies::Brands#split: what each line had at the last
// count, top one first). More than all of them, a letter, 0 or blank: a red line and Save off
export default class extends Controller {
  static targets = ["line", "input", "here", "error", "after", "note", "noteText", "instead", "save"]
  static values = { level: Number, split: String, join: String, instead: String, after: String, whole: String,
                    tooMany: String, save: String, one: String, many: String }

  connect() { this.update() }

  step({ params: { by } }) {
    const now = this.amount() ?? 0
    this.inputTarget.value = Math.min(Math.max(now + by, 1), Math.max(this.total(), 1))
    this.update()
  }

  instead() {
    this.inputTarget.value = this.known(this.picked())
    this.update()
    this.inputTarget.focus()
  }

  update() {
    const amount = this.amount()
    const line = this.picked()
    const total = this.total()
    let error = null
    if (amount === null) error = this.wholeValue
    else if (amount > total) error = this.tooManyValue.replaceAll("__N__", total)

    const parts = !error && line && amount > this.known(line) ? this.split(line, amount) : null
    this.hereTarget.value = parts ? this.known(line) : ""
    this.noteTarget.hidden = !parts
    if (parts) {
      this.noteTextTarget.textContent = this.splitValue.replace("__LEFT__", this.known(line)).replace("__PARTS__", parts.join(this.joinValue))
      this.insteadTarget.textContent = this.insteadValue.replace("__N__", this.known(line))
    }

    this.errorTarget.hidden = !error
    this.errorTarget.textContent = error ?? ""
    this.inputTarget.toggleAttribute("aria-invalid", !!error)
    this.afterTarget.hidden = !!error
    if (!error) this.afterTarget.textContent = this.afterValue.replace("__WAS__", this.levelValue).replace("__LEFT__", this.levelValue - amount)

    this.saveTarget.disabled = !!error || !line
    const words = amount === 1 ? this.oneValue : this.manyValue.replace("__N__", amount ?? "")
    this.saveTarget.textContent = this.saveValue.replace("__AMOUNT__", words)
  }

  // Each line's words for its share, the picked one first, then the others top down, each up to what it has
  split(line, amount) {
    let rest = amount - this.known(line)
    const parts = [line.dataset.from.replace("__N__", this.known(line))]
    for (const other of this.lineTargets) {
      if (rest <= 0) break
      if (other === line) continue
      const take = Math.min(this.known(other), rest)
      if (take <= 0) continue
      parts.push(other.dataset.from.replace("__N__", take))
      rest -= take
    }
    return rest > 0 ? null : parts
  }

  // Digits typed on a Chinese keyboard ("３") count too, as on the server
  amount() {
    const raw = this.inputTarget.value.trim().replace(/[０-９]/g, (digit) => String.fromCharCode(digit.charCodeAt(0) - 0xfee0))
    return /^\d+$/.test(raw) && Number(raw) > 0 ? Number(raw) : null
  }

  picked() { return this.lineTargets.find((each) => each.checked) }
  known(line) { return Number(line.dataset.known) }
  total() { return Math.min(this.levelValue, this.lineTargets.reduce((sum, each) => sum + this.known(each), 0)) }
}
