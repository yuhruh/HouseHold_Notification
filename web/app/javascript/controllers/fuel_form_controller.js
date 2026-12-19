import { Controller } from "@hotwired/stimulus"

// Log a fill-up. You type what you paid and the odometer. Where and Fuel come set from last time; the
// card under them works out, each line tagged with where it came from:
//   price per litre: 中油's list price for the fuel (a 中油 station), else the price you typed at that
//     station last time, else 中油's price tagged "check"
//   discount: the last fill-up's at that station; a 中油 self-service station not used before starts
//     at its self-service discount, tagged "check"
//   litres: per litre, Paid ÷ (price − discount); on the total, (Paid + discount) ÷ price
// ✎ opens a line: a price or discount you change is yours ("you") and stays when the station or fuel
// changes. Typing the litres (off the pump) works out the price instead. Then this tank's km/L and cost
// per km (from the last full tank, top-ups since counted in), and the price per litre after the
// discount against the last fill-up of the same fuel. It also questions an odometer below the last
// reading, a gap of more than 2,000 km (then offers "I missed logging one") and more litres than the
// tank holds. Editing or from a scan, the saved numbers stay until you change one. The server works out
// the litres the same way when JavaScript is off.

export default class extends Controller {
  static targets = ["vehicle", "odometer", "odometerNote", "odometerWarn", "fuel", "paid", "litres", "price", "priceSource",
                    "priceRow", "priceLabel", "priceTag", "priceNote", "priceOut", "postedOut", "mode", "discount", "discountKind", "discountUnit",
                    "discountRow", "discountTag", "discountNote", "discountOut", "litresRow", "litresTag", "litresHow", "litresOut", "litresWarn",
                    "station", "brand", "code", "stationButton", "stationTemplate", "stationFields", "where",
                    "fuelTag", "fuelWarn", "fuelWarnText", "keepFuel", "backFuel", "makeUsual", "makeUsualText", "full", "missed", "missedRow", "kml", "costKm", "change", "topUpNote"]
  static values = { vehicles: Object, prices: Object, decimals: Number, symbol: String, texts: Object, fuels: Object,
                    list: Object, stations: Object, solve: String, selfOff: Object }

  connect() {
    // "litres": worked out from Paid; "price": worked out from typed litres; "": as saved, until something changes
    // Editing or from a scan, the saved price and discount are kept: another station or fuel doesn't replace them
    this.solve = this.solveValue
    this.saved = this.solve === ""
    this.own = { price: this.saved, discount: this.saved }
    const pressed = this.stationButtonTargets.find((b) => b.getAttribute("aria-pressed") === "true")
    this.selfService = pressed ? JSON.parse(pressed.dataset.station).self_service : false
    // The buttons and the sheet set the station; its fields are only for typing without JavaScript
    this.stationFieldsTarget.hidden = true
    this.showStation({ name: this.stationTarget.value, brand: this.brandTarget.value, code: this.codeTarget.value })
    this.askFuel()
    this.discountFromSelf = this.discountTagTarget.dataset.kind === "check"
    this.priceNoteText = this.priceNoteTarget.textContent
    this.recompute()
    this.shown = this.outputs()
  }

  // ── What you type ──

  paidTyped() {
    if (this.solve === "") this.solve = "litres"
    this.recompute()
  }

  priceTyped() {
    this.own.price = true
    if (this.solve === "price" || this.solve === "") this.solve = "litres"
    this.priceSourceTarget.value = "typed"
    this.tag(this.priceTagTarget, "you")
    this.priceNoteText = ""
    this.recompute()
  }

  // Litres off the pump: the price is worked out from them; emptied, the litres are worked out again
  litresTyped() {
    if (this.litresTarget.value === "") {
      this.solve = "litres"
      this.priceTarget.value = this.priceTarget.dataset.before || this.priceTarget.value
    } else {
      if (this.solve !== "price") this.priceTarget.dataset.before = this.priceTarget.value
      this.solve = "price"
    }
    this.recompute()
  }

  discountTyped() {
    this.own.discount = true
    this.discountFromSelf = false
    this.tag(this.discountTagTarget, "you")
    if (this.solve === "") this.solve = "litres"
    this.recompute()
  }

  pickDiscount(event) {
    const discount = JSON.parse(event.currentTarget.dataset.discount)
    this.setDiscount(discount)
    this.discountTyped()
    this.discountRowTarget.open = false
  }

  discountNone() {
    this.setDiscount(null)
    this.discountTyped()
    this.discountRowTarget.open = false
  }

  // ── Where and Fuel ──

  // A Where button, or a station from the sheet (its event's detail): a sheet pick that isn't a button
  // yet becomes the first one, pressed
  pickStation(event) {
    const data = event.type === "station-sheet:picked" ? event.detail : JSON.parse(event.currentTarget.dataset.station)
    this.stationTarget.value = data.name
    this.brandTarget.value = data.brand || ""
    this.codeTarget.value = data.code || ""
    this.selfService = !!data.self_service
    this.stationChanged()
    if (event.type === "station-sheet:picked") this.showStation(data, true)
  }

  stationChanged() {
    // A new station brings its own discount; one you changed lasted until now (editing: the saved one stays)
    if (!this.saved) this.own.discount = false
    this.element.querySelector("[data-station-last]")?.remove()
    if (!this.own.discount) this.applyDiscount()
    if (!this.own.price && this.solve !== "price") this.applyPrice()
    if (this.solve === "") this.solve = "litres"
    this.recompute()
    this.pressStation()
  }

  pressStation() {
    const key = this.key(this.stationTarget.value)
    this.stationButtonTargets.forEach((b) => b.setAttribute("aria-pressed", String(this.key(JSON.parse(b.dataset.station).name) === key)))
  }

  // The station as a Where button: added first when it isn't one (4 at most: the last, least used, goes)
  showStation(data, flash = false) {
    if (!data.name) return
    const key = this.key(data.name)
    let button = this.stationButtonTargets.find((b) => this.key(JSON.parse(b.dataset.station).name) === key)
    if (!button) {
      button = this.stationTemplateTarget.content.firstElementChild.cloneNode(true)
      const brand = data.brand || "other"
      button.querySelectorAll("[data-badge]").forEach((badge) => { if (badge.dataset.badge === brand) badge.hidden = false; else badge.remove() })
      button.querySelector("[data-name]").textContent = data.name
      button.querySelector("[data-note]").textContent = this.discountTarget.value ? this.discountOutTarget.textContent : this.textsValue.no_discount
      button.dataset.station = JSON.stringify({ name: data.name, brand: data.brand, code: data.code, self_service: !!data.self_service })
      this.whereTarget.prepend(button)
      const buttons = this.whereTarget.querySelectorAll("[data-station]")
      if (buttons.length > 4) buttons[buttons.length - 1].remove()
    }
    this.pressStation()
    if (flash) {
      button.classList.add("ring-4", "ring-yellow-300")
      setTimeout(() => button.classList.remove("ring-4", "ring-yellow-300"), 900)
    }
  }

  fuelChanged() {
    if (!this.own.discount && this.discountFromSelf) this.applyDiscount()
    if (!this.own.price && this.solve !== "price") this.applyPrice()
    if (this.solve === "") this.solve = "litres"
    this.fuelKept = false
    this.askFuel()
    this.recompute()
  }

  // Another vehicle: its usual fuel
  vehicleChanged() {
    const data = this.vehicle
    if (data?.fuel) this.fuelTargets.forEach((el) => { el.checked = el.value === data.fuel })
    this.fuelChanged()
  }

  // Not the vehicle's usual fuel: the chip turns amber and a line asks, naming both (a new fill-up only)
  askFuel() {
    if (!this.hasFuelWarnTarget) return
    const usual = this.vehicle?.fuel
    const name = (fuel) => this.fuelsValue[fuel] || fuel
    if (this.hasFuelTagTarget) this.fuelTagTarget.textContent = usual ? this.say(this.textsValue.usual_fuel, { fuel: name(usual) }) : ""
    const off = !!usual && !!this.fuel && this.fuel !== usual
    this.element.querySelectorAll("[data-fuel-chip]").forEach((chip) => chip.toggleAttribute("data-off-usual", off))
    this.fuelWarnTarget.hidden = !off || this.fuelKept
    if (!off) this.makeUsualTarget.checked = false
    if (!off) return
    const values = { vehicle: this.vehicle.name || "", usual: name(usual), fuel: name(this.fuel) }
    this.fuelWarnTextTarget.textContent = this.say(this.textsValue.fuel_ask, values)
    this.keepFuelTarget.textContent = this.say(this.textsValue.fuel_keep, values)
    this.backFuelTarget.textContent = this.say(this.textsValue.fuel_back, values)
    this.makeUsualTextTarget.textContent = this.say(this.textsValue.fuel_make_usual, values)
  }

  keepFuel() {
    this.fuelKept = true
    this.fuelWarnTarget.hidden = true
  }

  usualFuel() {
    this.fuelTargets.forEach((el) => { el.checked = el.value === this.vehicle?.fuel })
    this.fuelChanged()
  }

  applyPrice() {
    const fuel = this.fuel
    const brand = this.brandTarget.value
    const typed = brand !== "cpc" ? this.stationsValue[this.key(this.stationTarget.value)]?.prices?.[fuel] : null
    const list = this.listValue[fuel]
    let kind = null
    if (typed) {
      this.priceTarget.value = typed
      this.priceSourceTarget.value = "typed"
      kind = "last"
    } else if (list) {
      this.priceTarget.value = list
      this.priceSourceTarget.value = "list"
      kind = brand === "cpc" ? "list" : "check"
    } else {
      this.priceTarget.value = ""
      this.priceSourceTarget.value = "typed"
      this.priceRowTarget.open = true
    }
    this.tag(this.priceTagTarget, kind)
    this.priceNoteText = this.say(this.textsValue.price_notes?.[kind || "none"], { brand: this.textsValue.brand_names?.[brand] || this.stationTarget.value })
  }

  applyDiscount() {
    const known = this.stationsValue[this.key(this.stationTarget.value)]
    this.discountFromSelf = false
    if (known?.discount) {
      this.setDiscount(known.discount)
      this.tag(this.discountTagTarget, "last")
    } else if (!known && this.brandTarget.value === "cpc" && this.selfService) {
      this.setDiscount({ mode: "per_litre", value: this.selfOffValue[this.fuel] || 0.8, kind: this.textsValue.self_service_kind })
      this.tag(this.discountTagTarget, "check")
      this.discountFromSelf = true
    } else {
      this.setDiscount(null)
      this.tag(this.discountTagTarget, null)
    }
  }

  setDiscount(discount) {
    this.modeTargets.forEach((el) => { el.checked = el.value === (discount?.mode || "per_litre") })
    this.discountTarget.value = discount ? discount.value : ""
    this.discountKindTarget.value = discount?.kind || ""
  }

  // ── The worked-out card ──

  recompute() {
    const paid = this.number(this.paidTarget)
    const discount = this.number(this.discountTarget) || 0
    const perLitre = this.mode === "per_litre" ? discount : 0
    const onTotal = this.mode === "total" ? discount : 0
    let how = ""
    if (this.solve === "litres") {
      const price = this.number(this.priceTarget)
      if (paid && price && price > perLitre) {
        this.litresTarget.value = (Math.round(((paid + onTotal) / (price - perLitre)) * 100) / 100).toFixed(2)
        how = onTotal ? `(${paid.toLocaleString()} + ${onTotal}) ÷ ${price}` : (perLitre ? `${paid.toLocaleString()} ÷ (${price} − ${perLitre})` : `${paid.toLocaleString()} ÷ ${price}`)
      } else {
        this.litresTarget.value = ""
      }
    } else if (this.solve === "price") {
      const litres = this.number(this.litresTarget)
      if (paid && litres) {
        this.priceTarget.value = (Math.round(((paid + onTotal) / litres + perLitre) * 100) / 100).toFixed(2)
        this.priceSourceTarget.value = "typed"
      }
    }

    const price = this.number(this.priceTarget)
    const litres = this.number(this.litresTarget)
    const fuelName = this.fuelsValue[this.fuel] || this.fuel || ""
    this.priceLabelTarget.textContent = this.say(this.textsValue.price_line, { fuel: fuelName })
    if (this.solve === "price") {
      this.tag(this.priceTagTarget, "worked")
      this.priceNoteText = this.textsValue.price_notes?.worked || ""
    }
    // A discount: the posted price stays, struck through, above what a litre cost after it
    const after = price == null || !discount ? null : (perLitre ? price - perLitre : (paid && litres ? paid / litres : null))
    this.postedOutTarget.hidden = after == null
    this.postedOutTarget.textContent = after == null ? "" : this.perLitre(price, false)
    this.priceOutTarget.textContent = price == null ? "–" : `${this.perLitre(after ?? price)}/L`
    this.priceNoteTarget.textContent = after == null ? this.priceNoteText
      : this.say(this.textsValue.price_after, { price: this.perLitre(price, false), off: perLitre ? this.perLitre(perLitre) : this.money(onTotal) })
    this.discountUnitTarget.textContent = this.mode === "total" ? this.discountUnitTarget.dataset.total : this.discountUnitTarget.dataset.perLitre
    this.discountOutTarget.textContent = discount
      ? (this.mode === "total" ? `−${this.money(discount)}` : `−${this.symbolValue}${discount}/L`)
      : this.textsValue.no_discount
    this.discountNoteTarget.textContent = this.discountKindTarget.value
    this.litresOutTarget.textContent = litres != null ? `${litres.toFixed(2).replace(/\.?0+$/, "")} L` : "–"
    this.litresHowTarget.textContent = how
    this.litresTagTarget.hidden = this.solve === ""
    this.tag(this.litresTagTarget, this.solve === "price" ? "you" : (this.solve === "litres" ? "worked" : null))
    this.flashChanged()
    this.update()
  }

  // NT$32.7: a price per litre, to 2 decimals at most
  perLitre(n, unit = false) {
    return `${this.symbolValue}${(Math.round(n * 100) / 100).toString()}${unit ? "/L" : ""}`
  }

  outputs() {
    return { price: this.priceOutTarget.textContent, discount: this.discountOutTarget.textContent, litres: this.litresOutTarget.textContent }
  }

  // The lines a change touched light up for a moment
  flashChanged() {
    if (!this.shown) return
    const now = this.outputs()
    const rows = { price: this.priceRowTarget, discount: this.discountRowTarget, litres: this.litresRowTarget }
    Object.entries(now).forEach(([key, text]) => {
      if (text === this.shown[key]) return
      const summary = rows[key].querySelector("summary")
      summary.classList.add("bg-yellow-100", "transition-colors")
      setTimeout(() => summary.classList.remove("bg-yellow-100"), 900)
    })
    this.shown = now
  }

  tag(el, kind) {
    el.dataset.kind = kind || ""
    el.textContent = kind ? (this.textsValue.tags?.[kind] || kind) : ""
  }

  key(name) {
    return (name || "").trim().replace(/\s+/g, " ").toLowerCase()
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
    const full = !["false", "0"].includes(this.fullTarget.value)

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

    const paid = this.number(this.paidTarget)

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
