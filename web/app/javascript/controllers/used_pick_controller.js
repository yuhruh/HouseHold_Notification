import { Controller } from "@hotwired/stimulus"

// The Used menu (supplies/used_pick): how many, typed or with − and +, and for some items first a radio line
// per brand or batch. As you type: "46 → 43 left"; more than the line picked has, when the lines under it
// have the rest, a blue note ("Only 2 in that one: 2 from Apr 08 + 1 from May 11") with "Use 2 instead",
// and `here` set so the server takes the same split (Supplies::Brands#split: what each line had at the last
// count, top one first). More than all of them, a letter, 0 or blank: a red line and Save off, saying just
// "Save". More than this item usually takes at once (more than twice its usual and more than its most):
// an amber note with "Use 1 instead", and Save says "Save: used 6 bottles anyway".
// Counted in pieces, bought in boxes (`size`): Tablets | Boxes. In boxes the number counts boxes, the first
// being the open box's rest (`first`) or, when they say so, a whole new one; no "more than usual" there.
// When? Today · Yesterday · Other day…: Save names the day ("Save: used 1 bottle yesterday"); a day before
// `earliest` (the last count or restock, or 30 days) or after today: a red line under it and Save off
export default class extends Controller {
  static targets = ["line", "input", "here", "error", "after", "note", "noteText", "instead", "save", "warn",
                    "unit", "boxes", "box", "question", "cancel", "when", "day", "dayError"]
  static values = { level: Number, split: String, join: String, instead: String, after: String, whole: String,
                    tooMany: String, save: String, anyway: String, plain: String, one: String, many: String,
                    usual: Number, most: Number, size: Number, first: Number, packOne: String, packMany: String,
                    pieceQuestion: String, packQuestion: String, saving: String, failed: String,
                    today: String, earliest: String, early: String, future: String, pickDay: String,
                    saveYesterday: String, saveOn: String, anywayYesterday: String, anywayOn: String }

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

  usual() {
    this.inputTarget.value = this.usualValue
    this.update()
    this.inputTarget.focus()
  }

  // Tablets | Boxes: the question says which, and the number starts again at 1
  unitChanged() {
    const boxes = this.inBoxes()
    if (this.hasQuestionTarget) this.questionTarget.textContent = boxes ? this.packQuestionValue : this.pieceQuestionValue
    if (this.hasBoxesTarget) this.boxesTarget.hidden = !boxes
    this.inputTarget.value = 1
    this.update()
    // Taller now (which box?): the menu fits itself again, scrolling into view (dropdown#reveal)
    this.element.closest("details")?.dispatchEvent(new Event("toggle"))
  }

  // Other day…: the day field shows (CSS) and takes the focus
  whenChanged() {
    this.update()
    if (this.pickedWhen() === "other" && this.hasDayTarget) this.dayTarget.focus()
  }

  // While it saves: "Saving…" on Save and ✕ off, until the answer replaces the row (or says it failed)
  sending(event) {
    const submitter = event.detail?.formSubmission?.submitter
    if (submitter && submitter !== this.saveTarget) return // "Count what's inside too" goes elsewhere
    this.busy = true
    const save = this.saveTarget
    save.setAttribute("aria-busy", "true")
    const spinner = document.createElement("span")
    spinner.className = "save-spinner"
    spinner.setAttribute("aria-hidden", "true")
    save.replaceChildren(spinner, this.savingValue)
    if (this.hasCancelTarget) this.cancelTarget.disabled = true
  }

  sent(event) {
    if (!this.busy) return
    this.busy = false
    this.saveTarget.removeAttribute("aria-busy")
    if (this.hasCancelTarget) this.cancelTarget.disabled = false
    this.update()
    if (!event.detail.success) {
      this.saveTarget.textContent = this.failedValue
      this.saveTarget.focus()
    }
  }

  update() {
    if (this.busy) return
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

    const unusual = !error && !this.inBoxes() && this.usualValue > 0 && amount > 2 * this.usualValue && amount > this.mostValue
    if (this.hasWarnTarget) this.warnTarget.hidden = !unusual

    this.errorTarget.hidden = !error
    this.errorTarget.textContent = error ?? ""
    this.inputTarget.toggleAttribute("aria-invalid", !!error)
    this.afterTarget.hidden = !!error
    if (!error) this.afterTarget.textContent = this.afterValue.replace("__WAS__", this.levelValue).replace("__LEFT__", this.levelValue - this.pieces(amount))

    const { day, dayError } = this.day()
    if (this.hasDayErrorTarget) {
      this.dayErrorTarget.hidden = !dayError
      this.dayErrorTarget.textContent = dayError ?? ""
      this.dayTarget.toggleAttribute("aria-invalid", !!dayError && this.pickedWhen() === "other")
    }

    const save = this.saveTarget
    save.disabled = !!error || !!dayError || (this.hasLineTarget && !line)
    save.toggleAttribute("data-anyway", unusual)
    if (save.disabled) save.textContent = this.plainValue
    else save.textContent = this.saveText(unusual, day).replace("__AMOUNT__", this.words(amount))
  }

  // "Save: used 1 bottle", "… yesterday", "… on Dec 29", and each with "anyway"
  saveText(unusual, day) {
    if (!day) return unusual ? this.anywayValue : this.saveValue
    if (day === "yesterday") return unusual ? this.anywayYesterdayValue : this.saveYesterdayValue
    return (unusual ? this.anywayOnValue : this.saveOnValue).replace("__DAY__", this.dayWords(day))
  }

  pickedWhen() { return this.whenTargets.find((each) => each.checked)?.value ?? "today" }

  // The day picked: null for today, "yesterday", or a date ("2026-12-29"); and why it can't be, if so
  day() {
    const when = this.pickedWhen()
    if (when === "today" || !this.todayValue) return { day: null, dayError: null }
    const iso = when === "yesterday" ? this.shift(this.todayValue, -1) : this.dayTarget.value
    if (!iso) return { day: null, dayError: this.pickDayValue }
    if (iso > this.todayValue) return { day: null, dayError: this.futureValue }
    if (iso < this.earliestValue) return { day: null, dayError: this.earlyValue }
    if (iso === this.todayValue) return { day: null, dayError: null }
    return { day: iso === this.shift(this.todayValue, -1) ? "yesterday" : iso, dayError: null }
  }

  shift(iso, days) {
    const date = new Date(`${iso}T12:00:00Z`)
    date.setUTCDate(date.getUTCDate() + days)
    return date.toISOString().slice(0, 10)
  }

  // "Dec 29"; in Chinese "12月29日"
  dayWords(iso) {
    const [, month, day] = iso.split("-").map(Number)
    if (document.documentElement.lang.startsWith("zh")) return `${month}月${day}日`
    return new Date(`${iso}T12:00:00Z`).toLocaleDateString("en-US", { month: "short", day: "numeric", timeZone: "UTC" })
  }

  // "1 bottle", "3 bottles"; in boxes "1 box", "2 boxes"
  words(amount) {
    const [one, many] = this.inBoxes() ? [this.packOneValue, this.packManyValue] : [this.oneValue, this.manyValue]
    return amount === 1 ? one : many.replace("__N__", amount)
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

  inBoxes() { return this.unitTargets.some((each) => each.checked && each.value === "pack") }

  // What the first box takes: the open one's rest, or a whole new one when they say so
  firstBox() {
    const picked = this.boxTargets.find((each) => each.checked)
    return picked ? Number(picked.dataset.pieces) : this.firstValue
  }

  // The number as pieces: in boxes the first box, then a whole one each
  pieces(amount) { return this.inBoxes() ? this.firstBox() + (amount - 1) * this.sizeValue : amount }

  picked() { return this.lineTargets.find((each) => each.checked) }
  known(line) { return Number(line.dataset.known) }

  // The most it can be: all there is (or what the lines have between them); in boxes, how many boxes fit
  total() {
    const pieces = this.hasLineTarget ? Math.min(this.levelValue, this.lineTargets.reduce((sum, each) => sum + this.known(each), 0)) : this.levelValue
    if (!this.inBoxes()) return pieces
    const first = this.firstBox()
    return pieces < first ? 0 : 1 + Math.floor((pieces - first) / this.sizeValue)
  }
}
