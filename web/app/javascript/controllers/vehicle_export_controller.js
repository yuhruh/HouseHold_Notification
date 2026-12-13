import { Controller } from "@hotwired/stimulus"

// Vehicles › Export…: the button opens the sheet (vehicles/export) instead of its page. As boxes are
// ticked, the line above Download says what the CSV will hold ("Analysis + 7 fill-ups · 3 vehicles ·
// 2026"), from each vehicle's fill-ups in each of the dates (counts) and the words of the line. With
// nothing to download, Download is off and the line says why. The file downloads on its own, so the
// sheet closes once Download is tapped.
export default class extends Controller {
  static targets = ["dialog", "what", "vehicle", "dates", "line", "download"]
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

  // A tap on the shade around the sheet closes it
  backdrop(event) {
    if (event.target === this.dialogTarget) this.close()
  }

  update() {
    if (!this.hasLineTarget) return
    const w = this.wordsValue
    const what = this.whatTargets.filter((box) => box.checked).map((box) => box.value)
    const vehicles = this.vehicleTargets.filter((box) => box.checked)
    const dates = (this.datesTargets.find((radio) => radio.checked) || {}).value || "this_year"
    const count = vehicles.reduce((sum, box) => sum + ((this.countsValue[box.value] || {})[dates] || 0), 0)

    let line = null
    if (what.length === 0) line = w.tick_what
    else if (vehicles.length === 0) line = w.tick_vehicle
    else if (count === 0) line = w.nothing
    this.downloadTarget.disabled = line !== null
    if (line !== null) {
      this.lineTarget.textContent = line
      return
    }

    const plural = (forms) => (count === 1 ? forms.one : forms.other).replace("%{count}", count)
    const part = what.length === 2 ? plural(w.both) : what[0] === "fill_ups" ? plural(w.fill_ups) : w.analysis
    const who = vehicles.length === 1
      ? w.vehicles.one.replace("%{name}", vehicles[0].dataset.name)
      : w.vehicles.other.replace("%{count}", vehicles.length)
    this.lineTarget.replaceChildren()
    const bold = document.createElement("b")
    bold.textContent = part
    this.lineTarget.append(bold, ` · ${who} · ${w.dates[dates]} · CSV`)
  }

  downloaded() {
    setTimeout(() => this.close(), 300)
  }
}
