import { Controller } from "@hotwired/stimulus"

// Log a fill-up. Litres, Price per litre and Total: any two typed and the third is worked out (its card
// dashed, tagged auto, with how); typing in the auto card makes it yours and the oldest typed one is worked
// out instead. Then, as you type: what was paid (pump total − discount, rounded like the server does in
// FillUp), this tank's km/L and cost per km (from the last full tank, top-ups since counted in), and the
// price per litre after the discount against the last fill-up of the same fuel (▲ / ▼ / same). Picking a
// station (and Self-service) fills in the discount of the last fill-up there, tinted, for you to check,
// unless you typed one. It also questions an odometer below the last reading, a gap of more than
// 2,000 km (and then offers "I missed logging one"), and more litres than the tank holds. The server's
// numbers win on save.
const AMOUNTS = ["litres", "price", "total"]

export default class extends Controller {
  static targets = ["vehicle", "odometer", "odometerNote", "odometerWarn", "fuel", "litres", "price", "total", "card", "autoTag", "how", "litresWarn",
                    "mode", "discount", "discountKind", "discountUnit", "discountBox", "stationNote", "stationNoteText", "station", "selfService",
                    "full", "missed", "missedRow", "paid", "paidEdited", "paidOut", "pumpRow", "pumpOut", "offRow", "offLabel", "offOut",
                    "kml", "costKm", "change", "topUpNote"]
  static values = { vehicles: Object, prices: Object, decimals: Number, symbol: String, texts: Object, fuels: Object, stations: Object }

  connect() {
    // What's filled in already counts as typed (an edit, a scan); with litres and price, the total is the worked-out one
    this.typed = ["litres", "price", "total"].filter((key) => this.input(key).value !== "")
    if (this.typed.length === 3) this.typed = ["litres", "price"]
    this.auto = null
    this.ownDiscount = this.discountTarget.value !== "" && !this.discountBoxTarget.hasAttribute("data-auto")
    this.workOut()
    this.update()
  }

  input(key) {
    return { litres: this.litresTarget, price: this.priceTarget, total: this.totalTarget }[key]
  }

  // A card typed in: it moves to the end of the typed ones; emptied, it isn't typed any more. Emptying
  // the worked-out card (to type your own) leaves it empty and yours, nothing else changes yet
  amountTyped(event) {
    const key = event.target.dataset.amount
    if (key === this.auto && event.target.value === "") {
      this.auto = null
      this.markCards("")
      return
    }
    this.typed = this.typed.filter((k) => k !== key)
    if (event.target.value !== "") this.typed.push(key)
    this.typed = this.typed.slice(-2)
    this.workOut()
  }

  // The card not among the last two typed is worked out from them
  workOut() {
    const [a, b] = this.typed
    const missing = this.typed.length === 2 ? AMOUNTS.find((k) => !this.typed.includes(k)) : null
    if (this.auto && this.auto !== missing && !this.typed.includes(this.auto)) this.input(this.auto).value = ""
    this.auto = missing
    let how = ""
    if (missing) {
      const n = (k) => this.number(this.input(k))
      const litres = n("litres"), price = n("price"), total = n("total")
      let value = null
      if (missing === "total" && litres != null && price != null) {
        value = this.round(litres * price)
        how = `${litres} × ${price}`
      } else if (missing === "litres" && total != null && price) {
        value = Math.round((total / price) * 100) / 100
        how = `${total.toLocaleString()} ÷ ${price}`
      } else if (missing === "price" && total != null && litres) {
        value = Math.round((total / litres) * 100) / 100
        how = `${total.toLocaleString()} ÷ ${litres}`
      }
      this.input(missing).value = value == null ? "" : (missing === "total" ? value.toFixed(this.decimalsValue) : value.toFixed(2))
      if (value == null) how = ""
    }
    this.markCards(how)
  }

  markCards(how) {
    this.cardTargets.forEach((card) => {
      const key = card.dataset.amount
      const auto = key === this.auto && this.input(key).value !== ""
      card.toggleAttribute("data-auto", auto)
      card.querySelector("[data-fuel-form-target=autoTag]").hidden = !auto
      const note = card.querySelector("[data-fuel-form-target=how]")
      note.textContent = auto ? how : (key === "total" ? this.textsValue.before_discount : "")
    })
  }

  // Another station, or self-service on or off: the last fill-up's discount there, unless you typed one
  stationChanged() {
    if (this.ownDiscount) return
    const name = this.stationTarget.value.trim().replace(/\s+/g, " ")
    const found = name ? this.stationsValue[`${name.toLowerCase()}|${this.selfServiceTarget.checked ? 1 : 0}`] : null
    if (found && found.value) {
      this.modeTargets.forEach((el) => { el.checked = el.value === found.mode })
      this.discountTarget.value = found.value
      this.discountKindTarget.value = found.kind || ""
      this.stationNoteTextTarget.textContent = this.say(this.textsValue.from_station, { station: [name, this.selfServiceTarget.checked ? this.textsValue.self_service : null].filter(Boolean).join(" · ") })
      this.markStationDiscount(true)
    } else if (this.discountBoxTarget.hasAttribute("data-auto")) {
      this.discountTarget.value = ""
      this.discountKindTarget.value = ""
      this.markStationDiscount(false)
    }
    this.update()
  }

  markStationDiscount(on) {
    this.discountBoxTarget.toggleAttribute("data-auto", on)
    this.stationNoteTarget.hidden = !on
  }

  // Typed a discount (or its way, or where it's from): it's yours now
  discountTyped() {
    this.ownDiscount = true
    this.markStationDiscount(false)
  }

  discountRight() {
    this.discountTyped()
  }

  discountNone() {
    this.discountTarget.value = ""
    this.discountKindTarget.value = ""
    this.discountTyped()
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
    const full = !["false", "0"].includes(this.fullTarget.value)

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
    this.pumpRowTarget.hidden = pump == null
    this.pumpOutTarget.textContent = pump != null ? this.money(pump) : ""
    const showOff = pump != null && off > 0 && typed == null
    this.offRowTarget.hidden = !showOff
    if (showOff) {
      const kind = this.discountKindTarget.value.trim()
      const each = this.mode === "per_litre" ? ` ${this.symbolValue}${discount}/L` : ""
      this.offLabelTarget.textContent = `− ${kind || this.discountUnitTarget.dataset.label || ""}${each}`.replace(/\s+/g, " ")
      this.offOutTarget.textContent = `−${this.money(off)}`
    }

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
