import { Controller } from "@hotwired/stimulus"

// Used 1 bottle asks first (supplies/actions): sending its form opens "Used 1 bottle? 8 → 7 left ✕ ✓ Save"
// in place of the buttons (and of Details beside them: data-hide-while-asking). ✓ Save sends the form and
// the line stays, with ✓ Save turned into "Saving…" and both buttons off, until the answer replaces the
// row (so the tap never looks undone, and can't count twice). If saving fails, the line stays with ✓ Save
// back on and "Couldn't save" said. ✕ or Escape puts the buttons back. Without JavaScript Used 1 saves at once
export default class extends Controller {
  static targets = ["buttons", "panel", "yes"]
  static values = { saving: String, failed: String }

  ask(event) {
    if (this.confirmed) {
      this.confirmed = false
      return
    }
    event.preventDefault()
    this.form = event.target
    this.toggle(true)
    this.yesTarget.focus()
  }

  yes() {
    if (this.busy) return
    this.confirmed = true
    this.saving(true)
    this.form.addEventListener("turbo:submit-end", (event) => this.ended(event), { once: true })
    this.form.requestSubmit()
  }

  cancel() {
    if (this.busy) return
    this.toggle(false)
    this.form?.querySelector("button")?.focus()
  }

  // The answer normally replaces this row, card or Forecast card, taking the line with it. If it failed,
  // or a moment later this is still on the page, the line gets its buttons back
  ended(event) {
    if (!event.detail.success) return this.failed()
    setTimeout(() => {
      if (!this.element.isConnected || !this.busy) return
      this.saving(false)
      this.toggle(false)
    }, 1000)
  }

  failed() {
    this.saving(false)
    if (this.hasFailedValue && this.failedValue) this.yesTarget.textContent = this.failedValue
    this.yesTarget.focus()
  }

  saving(on) {
    this.busy = on
    this.panelTarget.querySelectorAll("button").forEach((button) => { button.disabled = on })
    if (on) {
      this.label ??= this.yesTarget.innerHTML
      this.yesTarget.setAttribute("aria-busy", "true")
      const spinner = document.createElement("span")
      spinner.className = "used-ask-spinner"
      spinner.setAttribute("aria-hidden", "true")
      this.yesTarget.replaceChildren(spinner, this.savingValue || "…")
    } else {
      this.yesTarget.removeAttribute("aria-busy")
      if (this.label !== undefined) this.yesTarget.innerHTML = this.label
    }
  }

  // While it asks, the list leaves this item as it is (supplies-order skips an item holding data-asking)
  toggle(asking) {
    const beside = [ ...this.element.parentElement.children ].filter((element) => element.matches("[data-hide-while-asking]"))
    beside.forEach((element) => { element.hidden = asking })
    this.buttonsTarget.hidden = asking
    this.panelTarget.hidden = !asking
    if (asking) this.element.dataset.asking = ""
    else delete this.element.dataset.asking
  }
}
