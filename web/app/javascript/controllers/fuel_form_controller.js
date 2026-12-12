import { Controller } from "@hotwired/stimulus"

// Log a fill-up: works out, as you type, what was paid (pump total − discount, rounded like the server
// does in FillUp), this tank's km/L and cost per km (from the last full tank, top-ups since counted in),
// and the price per litre after the discount against the last fill-up of the same fuel (▲ / ▼ / same).
// It also questions an odometer below the last reading, a gap of more than 2,000 km (and then offers
// "I missed logging one"), and more litres than the tank holds. The server's numbers win on save.
export default class extends Controller {
  static targets = ["vehicle", "odometer", "odometerNote", "odometerWarn", "fuel", "litres", "price", "litresWarn", "mode", "discount", "discountUnit",
                    "full", "missed", "missedRow", "paid", "paidEdited", "paidOut", "breakdown", "kml", "costKm", "change", "topUpNote"]
  static values = { vehicles: Object, prices: Object, decimals: Number, symbol: String, texts: Object, fuels: Object }

  connect() {
    this.update()
  }

  // Another vehicle: its usual fuel, unless the fuel was picked already
  vehicleChanged() {
    const data = this.vehicle
    if (data?.fuel) this.fuelTargets.forEach((el) => { el.checked = el.value === data.fuel })
    this.update()
  }

  // Typing the receipt's own total keeps it; clearing it goes back to the worked-out one
  paidTyped() {
    this.paidEditedTarget.value = this.paidTarget.value === "" ? "0" : "1"
    this.update()
  }

  get vehicle() {
    const el = this.vehicleTargets.find((t) => t.type !== "radio" || t.checked)
    return el ? this.vehiclesValue[el.value] : null
  }

  get mode() {
    return this.modeTargets.find((t) => t.checked)?.value || "per_litre"
  }

  get fuel() {
    return this.fuelTargets.find((t) => t.checked)?.value
  }

  number(el) {
    const n = parseFloat(el.value)
    return Number.isFinite(n) ? n : null
  }

  round(n) {
    const f = 10 ** this.decimalsValue
    return Math.round(n * f) / f
  }

  money(n) {
    return `${this.symbolValue}${n.toLocaleString(undefined, { minimumFractionDigits: this.decimalsValue, maximumFractionDigits: this.decimalsValue })}`
  }

  say(template, values) {
    return Object.entries(values).reduce((text, [k, v]) => text.replaceAll(`%{${k}}`, v), template || "")
  }

  update() {
    const vehicle = this.vehicle || {}
    const odometer = this.number(this.odometerTarget)
    const litres = this.number(this.litresTarget)
    const price = this.number(this.priceTarget)
    const discount = this.number(this.discountTarget) || 0
    const full = this.fullTarget.checked

    this.discountUnitTarget.textContent = this.mode === "total" ? this.discountUnitTarget.dataset.total : this.discountUnitTarget.dataset.perLitre

    // Odometer: "Last 42,180 km · +386 km", and the checks
    const last = vehicle.last
    let note = ""
    let warn = ""
    if (last != null) {
      note = this.say(this.textsValue.last_odometer, { km: last.toLocaleString() })
      if (odometer != null && odometer > last) note += ` · ${this.say(this.textsValue.since_last, { km: (odometer - last).toLocaleString() })}`
      if (odometer != null && odometer < last) warn = this.say(this.textsValue.odometer_lower, { km: last.toLocaleString() })
      else if (odometer != null && odometer - last > 2000) warn = this.textsValue.big_gap
    }
    this.odometerNoteTarget.textContent = note
    this.odometerWarnTarget.textContent = warn
    this.odometerWarnTarget.hidden = !warn
    const gap = odometer != null && last != null && odometer - last > 2000
    this.missedRowTarget.classList.toggle("hidden", !(gap || this.missedTarget.checked))

    const tooMany = litres != null && vehicle.tank && litres > vehicle.tank * 1.05
    this.litresWarnTarget.textContent = tooMany ? this.say(this.textsValue.too_many_litres, { litres: vehicle.tank }) : ""
    this.litresWarnTarget.hidden = !tooMany

    // Paid
    const ready = litres != null && litres > 0 && price != null
    const pump = ready ? this.round(litres * price) : null
    const off = ready ? this.round(this.mode === "per_litre" ? discount * litres : discount) : 0
    const typed = this.paidEditedTarget.value === "1" ? this.number(this.paidTarget) : null
    const paid = typed != null ? typed : (pump != null ? Math.max(pump - off, 0) : null)
    this.paidOutTarget.textContent = paid != null ? this.money(paid) : "–"
    this.breakdownTarget.textContent = pump != null && off > 0 && typed == null ? this.say(this.textsValue.breakdown, { pump: this.money(pump), discount: this.money(off) }) : ""

    // This tank: km since the last full tank, litres of this fill-up and the top-ups since it
    let kml = "–"
    let costKm = "–"
    const measured = full && !this.missedTarget.checked && vehicle.full != null && odometer != null && odometer > vehicle.full && litres
    if (measured) {
      const km = odometer - vehicle.full
      const allLitres = litres + (vehicle.since || 0)
      kml = `${(km / allLitres).toFixed(1)} km/L`
      if (paid != null) costKm = `${this.symbolValue}${((paid + (vehicle.since_paid || 0)) / km).toFixed(2)}`
    }
    this.kmlTarget.textContent = kml
    this.costKmTarget.textContent = costKm
    this.topUpNoteTarget.hidden = full

    // Price per litre after the discount, against the last fill-up of this fuel
    const before = this.pricesValue[this.fuel]
    this.changeTarget.replaceChildren()
    if (paid != null && litres) {
      const now = paid / litres
      const b = document.createElement("b")
      b.textContent = `${this.symbolValue}${now.toFixed(1)}/L`
      this.changeTarget.append(b)
      if (before) {
        const delta = Math.round((now - before.paid) * 10) / 10
        const tag = document.createElement("span")
        tag.className = "ml-2 rounded-full border-[1.5px] px-1.5 text-xs font-bold " +
          (Math.abs(delta) < 0.1 ? "border-gray-500 bg-gray-100 text-gray-700" : delta > 0 ? "border-orange-700 bg-orange-50 text-orange-900" : "border-blue-700 bg-blue-50 text-blue-900")
        tag.textContent = Math.abs(delta) < 0.1 ? this.textsValue.same : `${delta > 0 ? "▲" : "▼"} ${Math.abs(delta).toFixed(1)}`
        const was = document.createElement("span")
        was.className = "ml-2 text-xs text-gray-600"
        was.textContent = this.say(this.textsValue.price_vs_last, { fuel: this.fuelsValue[this.fuel] || this.fuel, price: `${this.symbolValue}${before.paid.toFixed(1)}` })
        this.changeTarget.append(tag, was)
      }
    }
  }
}
