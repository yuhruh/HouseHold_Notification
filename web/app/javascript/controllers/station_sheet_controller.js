import { Controller } from "@hotwired/stimulus"

// + Other station… on Log a fill-up: a sheet to search 中油's stations (name, road, district), list the
// ones near you, or pick another brand and type the station's name. 中油's list comes once from the
// server, compact ([code, name, area, lat, lng, self-service]), and is kept for the visit; the distance
// is worked out here, so where you are never leaves the phone (location is asked only on 📍).
// The pick is sent as station-sheet:picked { name, brand, code, self_service } and the sheet closes.
let cached = null

export default class extends Controller {
  static targets = ["dialog", "query", "list", "status", "brandButton", "brandForm", "brandName", "useButton", "nameError"]
  static values = { url: String }

  open() {
    this.dialogTarget.showModal()
    this.queryTarget.focus()
    this.load()
  }

  close() {
    this.dialogTarget.close()
  }

  ignore(event) {
    event.preventDefault()
  }

  async load() {
    if (cached) return cached
    this.say("loading")
    try {
      const response = await fetch(this.urlValue, { headers: { Accept: "application/json" } })
      cached = response.ok ? await response.json() : []
    } catch {
      cached = []
    }
    this.say("")
    this.search()
    return cached
  }

  search() {
    const words = this.queryTarget.value.trim().replace(/^中油\s*/, "").toLowerCase().split(/\s+/).filter(Boolean)
    if (!cached) return
    let found
    if (words.length) {
      found = cached.filter((s) => words.every((w) => `${s[1]} ${s[2]}`.toLowerCase().includes(w)))
      if (this.here) found = this.byDistance(found)
      this.say(found.length ? "" : "noResults")
    } else {
      found = this.here ? this.byDistance(cached) : []
    }
    this.render(found.slice(0, 30))
  }

  near() {
    if (!navigator.geolocation) return this.say("noLocation")
    this.say("locating")
    navigator.geolocation.getCurrentPosition(
      (position) => {
        this.here = [position.coords.latitude, position.coords.longitude]
        this.say("")
        this.load().then(() => this.search())
      },
      () => this.say("noLocation"),
      { maximumAge: 300000, timeout: 10000 }
    )
  }

  byDistance(list) {
    return list.map((s) => [this.km(s), s]).sort((a, b) => a[0] - b[0]).map(([km, s]) => Object.assign([...s], { km }))
  }

  // Straight-line distance (haversine)
  km(s) {
    const [lat1, lng1] = this.here
    const rad = Math.PI / 180
    const dLat = (s[3] - lat1) * rad
    const dLng = (s[4] - lng1) * rad
    const a = Math.sin(dLat / 2) ** 2 + Math.cos(lat1 * rad) * Math.cos(s[3] * rad) * Math.sin(dLng / 2) ** 2
    return 12742 * Math.asin(Math.sqrt(a))
  }

  render(list) {
    this.listTarget.replaceChildren(...list.map((s) => {
      const li = document.createElement("li")
      const button = document.createElement("button")
      button.type = "button"
      button.className = "flex min-h-12 w-full cursor-pointer items-center gap-2 py-2 text-left"
      button.dataset.action = "station-sheet#pick"
      button.dataset.station = JSON.stringify({ name: `中油 ${s[1]}`, brand: "cpc", code: s[0], self_service: s[5] === 1 })
      const text = document.createElement("span")
      text.className = "min-w-0 flex-1"
      const name = document.createElement("b")
      name.className = "block truncate"
      name.textContent = `中油 ${s[1]}`
      const area = document.createElement("span")
      area.className = "block truncate text-xs text-gray-600"
      area.textContent = s[2]
      text.append(name, area)
      button.append(text)
      if (s[5] === 1) {
        const tag = document.createElement("span")
        tag.className = "rounded-full bg-green-100 px-1.5 text-[11px] font-extrabold text-green-800"
        tag.textContent = this.listTarget.dataset.selfService
        button.append(tag)
      }
      if (s.km != null) {
        const km = document.createElement("span")
        km.className = "w-14 text-right text-xs text-gray-600"
        km.textContent = s.km < 1 ? `${Math.round(s.km * 1000)} m` : `${s.km.toFixed(1)} km`
        button.append(km)
      }
      li.append(button)
      return li
    }))
  }

  pick(event) {
    this.send(JSON.parse(event.currentTarget.dataset.station))
  }

  // A brand chip: "Use 台亞" at once, the station's name optional. Other has no name to fall back on,
  // so its button stays off and a red line says so until a name is typed
  pickBrand(event) {
    this.brand = event.params
    this.brandButtonTargets.forEach((b) => b.setAttribute("aria-pressed", String(b === event.currentTarget)))
    const form = this.brandFormTarget.dataset
    this.brandFormTarget.hidden = false
    this.brandNameTarget.placeholder = this.brand.name ? form.optional : form.required
    this.useButtonTarget.textContent = this.brand.name ? form.use.replace("%{brand}", this.brand.name) : form.useThis
    this.brandTyped()
    this.brandNameTarget.focus()
  }

  brandTyped() {
    const missing = !this.brand?.name && this.typedName === ""
    this.useButtonTarget.disabled = missing
    this.nameErrorTarget.hidden = !missing
    this.brandNameTarget.classList.toggle("border-red-600", missing)
  }

  get typedName() {
    return this.brandNameTarget.value.trim().replace(/\s+/g, " ")
  }

  // "內湖站" under 福懋 → "福懋 內湖站"; nothing typed → "福懋"
  useBrand(event) {
    event.preventDefault()
    if (!this.brand) return
    const typed = this.typedName
    const prefix = this.brand.name
    if (!typed && !prefix) return this.brandTyped()
    const name = !typed ? prefix : (prefix && !typed.startsWith(prefix) ? `${prefix} ${typed}` : typed)
    this.send({ name: name.slice(0, 60), brand: this.brand.brand, code: "", self_service: false })
  }

  send(detail) {
    this.dispatch("picked", { detail })
    this.close()
  }

  say(key) {
    const text = key ? this.statusTarget.dataset[key] : ""
    this.statusTarget.textContent = text || ""
  }
}
