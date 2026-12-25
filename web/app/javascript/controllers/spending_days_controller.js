import { Controller } from "@hotwired/stimulus"

// Spending's month: a tap on a date shows that day at once. Every pickable day of the month comes with
// the page as a <template> (spendings/_day_body), so the tap swaps it into the day panel with no trip
// to the server; the blue ring moves, links that carry the day follow it, and the address changes in
// place (Back leaves Spending instead of stepping through days). On a phone or tablet the panel is a
// short sheet under the calendar: on a tap that would leave it low on the screen, the page glides up
// once so the calendar sits under the top bar, and the sheet gets the room left under it, its rows
// scrolling inside. A click with a modifier key still opens the day's link as usual
export default class extends Controller {
  static targets = ["calendar", "panel", "template"]

  pick(event) {
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey || event.button > 0) return
    const link = event.currentTarget
    const day = link.dataset.spendingDay
    const template = this.templateTargets.find((t) => t.dataset.day === day)
    if (!template) return
    event.preventDefault()

    this.panelTargets.forEach((panel) => {
      panel.querySelector("[data-spending-days-body]").replaceChildren(template.content.cloneNode(true))
      panel.dataset.spendingDay = day
      panel.hidden = false
    })
    this.calendarTarget.querySelectorAll("a[data-spending-day]").forEach((cell) => {
      const on = cell === link
      cell.classList.toggle("ring-3", on)
      cell.classList.toggle("ring-blue-600", on)
      if (on) cell.setAttribute("aria-current", "date")
      else cell.removeAttribute("aria-current")
    })
    this.carryDay(day)
    history.replaceState(history.state, "", link.getAttribute("href"))
    if (!window.matchMedia("(min-width: 64rem)").matches) this.fit()
  }

  // Links that keep the chosen day (Add spending, a kind, ✕ on the kind) take the new one
  carryDay(day) {
    this.element.closest("turbo-frame, body").querySelectorAll("a[href*='day='], a[data-spending-add]").forEach((a) => {
      if (this.calendarTarget.contains(a) || a.closest("[data-spending-days-body]")) return
      const url = new URL(a.href, location.href)
      if (!url.searchParams.has("day") && !("spendingAdd" in a.dataset)) return
      url.searchParams.set("day", day)
      a.setAttribute("href", url.pathname + url.search)
    })
  }

  fit() {
    const panel = this.panelTargets.find((p) => p.offsetParent !== null)
    if (!panel) return
    const top = document.querySelector("header")?.getBoundingClientRect().bottom ?? 0
    const tabs = document.getElementById("tab-bar")
    // The tab bar is fixed, so it has no offsetParent: it shows when it has a box
    const bottom = tabs && tabs.getClientRects().length ? tabs.getBoundingClientRect().top : window.innerHeight
    const panelTop = panel.getBoundingClientRect().top
    // Glide only when less than ~160 px of the sheet would show
    let shift = panelTop > bottom - 160 ? Math.max(0, this.calendarTarget.getBoundingClientRect().top - top - 8) : 0
    shift = Math.min(shift, document.documentElement.scrollHeight - window.innerHeight - window.scrollY)
    panel.style.setProperty("--spending-day-max", `${Math.max(bottom - (panelTop - shift) - 8, 160)}px`)
    if (shift > 0) {
      const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches
      window.scrollBy({ top: shift, behavior: still ? "auto" : "smooth" })
    }
  }
}
