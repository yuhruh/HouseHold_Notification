import { Controller } from "@hotwired/stimulus"

// Vehicles › Overview: a vehicle card's + Log a fill-up asks once how to log it, Scan e-invoice or Type it in
// (the vehicles/how sheet), and remembers the answer on this device. After that the button goes straight
// to that way; the scan page offers "Type it in instead" and the form "Type it in instead" of a scan, and
// taking either one is remembered too.
const KEY = "fillUpWay"

export default class extends Controller {
  static targets = ["dialog", "name", "scan", "type"]

  open(event) {
    let way = null
    try { way = localStorage.getItem(KEY) } catch (_) {}
    const { vehicle, name } = event.params
    if (way === "scan" || way === "type") {
      event.preventDefault()
      window.Turbo.visit(this.address(way === "scan" ? this.scanTarget.href : this.typeTarget.href, vehicle))
      return
    }
    if (!this.hasDialogTarget) return
    event.preventDefault()
    this.nameTarget.textContent = name
    this.scanTarget.href = this.address(this.scanTarget.href, vehicle)
    this.typeTarget.href = this.address(this.typeTarget.href, vehicle)
    this.dialogTarget.showModal()
  }

  close() {
    this.dialogTarget.close()
  }

  remember(event) {
    try { localStorage.setItem(KEY, event.params.way) } catch (_) {}
  }

  address(href, vehicle) {
    const url = new URL(href, window.location.href)
    url.searchParams.set("vehicle_id", vehicle)
    return url.toString()
  }
}
