import { Controller } from "@hotwired/stimulus"

// Expires worked out from a made date and a shelf life, for packages that print only those (製造日期,
// 保存期限 3 年). "Only a made date on it? Work it out" opens Made on + Lasts (days · months · years) under
// Expires; filling both puts the date in Expires (tinted green) and says how it was worked out. The two
// helper fields have no name, so only Expires is sent. Typing in Expires yourself keeps your date, until
// Made on or Lasts change again. A month or year past the end of a shorter month lands on its last day
// (Jan 31 + 1 month = Feb 28)
export default class extends Controller {
  static targets = ["expires", "opener", "box", "made", "length", "unit", "result"]
  static values = { locale: String, words: Object }

  static AUTO = ["bg-green-50", "border-green-600"]

  // A form that switches off fields under something hidden (New item's stock) has switched these off
  // while the box was closed: turn them back on, or Made on shows no calendar and takes no clicks
  open() {
    this.boxTarget.hidden = false
    this.openerTarget.hidden = true
    this.boxTarget.querySelectorAll("input, select").forEach((field) => { field.disabled = false })
    this.madeTarget.focus()
  }

  work() {
    const made = this.parse(this.madeTarget.value)
    const n = parseInt(this.lengthTarget.value, 10)
    if (!made || !(n > 0) || n > 9999) return this.clear()
    const unit = this.unitTarget.value
    const expires = this.add(made, n, unit)
    this.expiresTarget.value = expires.toISOString().slice(0, 10)
    this.expiresTarget.classList.add(...this.constructor.AUTO)
    const w = this.wordsValue
    const lasts = `${n} ${w[unit][n === 1 ? "one" : "other"]}`
    this.resultTarget.textContent = w.done.replace("%{made}", this.format(made)).replace("%{lasts}", lasts).replace("%{expires}", this.format(expires))
  }

  // Their own date in Expires: it stays, no longer marked as worked out
  typed() {
    this.expiresTarget.classList.remove(...this.constructor.AUTO)
    this.resultTarget.textContent = ""
  }

  clear() {
    this.resultTarget.textContent = ""
  }

  parse(value) {
    const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value || "")
    return m ? new Date(Date.UTC(+m[1], +m[2] - 1, +m[3])) : null
  }

  add(date, n, unit) {
    const y = date.getUTCFullYear(), mo = date.getUTCMonth(), d = date.getUTCDate()
    if (unit === "days") return new Date(Date.UTC(y, mo, d + n))
    const to = mo + (unit === "years" ? n * 12 : n)
    const year = y + Math.floor(to / 12), month = ((to % 12) + 12) % 12
    const last = new Date(Date.UTC(year, month + 1, 0)).getUTCDate()
    return new Date(Date.UTC(year, month, Math.min(d, last)))
  }

  format(date) {
    return new Intl.DateTimeFormat(this.localeValue || undefined, { year: "numeric", month: "short", day: "numeric", timeZone: "UTC" }).format(date)
  }
}
