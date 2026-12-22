import { Controller } from "@hotwired/stimulus"

// Closes a <details> menu (languages, the household and your menus, Snooze / Remind Me Later) on a click
// outside it or on Escape; on a phone the header menus' backdrop closes them too (dropdown#hide)
export default class extends Controller {
  static targets = ["panel"]
  // fit: an All row's menu on a computer (Supplies: "Which one did you use?"), under its row with the
  // filters and column headings pinned above. It stays there and fits the window, scrolling inside,
  // instead of scrolling the page, which would push the row and the menu's top under the pinned bar
  // wide: closes this way on a computer only, where the panel floats over the list (Bills › All's Filters);
  // on a phone it's part of the page and stays open
  static values = { fit: Boolean, wide: Boolean }

  connect() {
    this.close = (event) => {
      if (this.wideValue && !window.matchMedia("(min-width: 1024px)").matches) return
      if (event.type === "keydown" ? event.key === "Escape" : !this.element.contains(event.target)) {
        this.element.open = false
      }
    }
    document.addEventListener("click", this.close)
    document.addEventListener("keydown", this.close)
  }

  // The phone's "reduce motion" setting: scroll at once, without the smooth slide
  get reducedMotion() { return window.matchMedia("(prefers-reduced-motion: reduce)").matches }

  hide() {
    this.element.open = false
  }

  // A menu low on the page (Supplies: "Which one did you use?") scrolls into view when it opens
  reveal() {
    if (!this.element.open || !this.hasPanelTarget) return
    if (this.fitValue && window.matchMedia("(min-width: 1024px)").matches) this.fit()
    else this.panelTarget.scrollIntoView({ block: "nearest", behavior: this.reducedMotion ? "instant" : "smooth" })
  }

  // The menu ends 16px above the window's bottom (or the tab bar, while it shows) and scrolls inside.
  // With less than MIN_ROOM there, the page scrolls up only as far as the row can go while staying
  // under the pinned filters and column headings ([data-pinned])
  fit() {
    const card = this.panelTarget.firstElementChild
    if (!card) return
    const MIN_ROOM = 200
    const bar = document.getElementById("tab-bar")
    const floor = () => {
      const box = bar?.getBoundingClientRect()
      return box && box.height ? box.top : window.innerHeight
    }
    const room = () => floor() - card.getBoundingClientRect().top - 16
    if (room() < MIN_ROOM) {
      const row = this.element.closest("li")
      const pinned = document.querySelector("[data-pinned]")
      const spare = row && pinned ? row.getBoundingClientRect().top - pinned.getBoundingClientRect().bottom : 0
      const by = Math.min(MIN_ROOM - room(), Math.max(spare, 0))
      if (by > 0) window.scrollBy({ top: by, behavior: "instant" })
    }
    card.style.maxHeight = `${Math.max(room(), 120)}px`
    card.style.overflowY = "auto"
  }

  disconnect() {
    document.removeEventListener("click", this.close)
    document.removeEventListener("keydown", this.close)
  }
}
