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
    if (!this.hasPanelTarget) return
    if (!this.element.open) return this.uncenter()
    if (this.fitValue && window.matchMedia("(min-width: 1024px)").matches) this.fit()
    else this.panelTarget.scrollIntoView({ block: "nearest", behavior: this.reducedMotion ? "instant" : "smooth" })
  }

  // The menu ends 16px above the window's bottom (or the tab bar, while it shows). With less room than all
  // of it needs (up to 80% of the window), the page scrolls up only as far as the row can go while staying
  // under the pinned filters and column headings ([data-pinned]). Still short of it, the menu opens as a
  // dialog in the middle of the window over a dimmed page instead (data-centered on the <details>: the
  // classes keyed to it place it), so its pinned Save never sits over the number. Only a menu taller than
  // that scrolls inside
  fit() {
    const card = this.panelTarget.firstElementChild
    if (!card) return
    this.uncenter()
    card.style.maxHeight = ""
    const need = Math.min(card.scrollHeight, Math.round(window.innerHeight * 0.8))
    const bar = document.getElementById("tab-bar")
    const floor = () => {
      const box = bar?.getBoundingClientRect()
      return box && box.height ? box.top : window.innerHeight
    }
    const room = () => floor() - card.getBoundingClientRect().top - 16
    if (room() < need) {
      const row = this.element.closest("li")
      const pinned = document.querySelector("[data-pinned]")
      const spare = row && pinned ? row.getBoundingClientRect().top - pinned.getBoundingClientRect().bottom : 0
      const by = Math.min(need - room(), Math.max(spare, 0))
      if (by > 0) window.scrollBy({ top: by, behavior: "instant" })
    }
    if (room() < need) {
      this.element.dataset.centered = ""
      card.style.maxHeight = `${Math.round(window.innerHeight * 0.8)}px`
    } else {
      card.style.maxHeight = `${room()}px`
    }
    card.style.overflowY = "auto"
  }

  // A click on the dim around the centred menu (the panel itself, not the card in it) closes it
  backdrop(event) {
    if (this.element.hasAttribute("data-centered") && event.target === this.panelTarget) this.hide()
  }

  uncenter() {
    delete this.element.dataset.centered
  }

  disconnect() {
    document.removeEventListener("click", this.close)
    document.removeEventListener("keydown", this.close)
  }
}
