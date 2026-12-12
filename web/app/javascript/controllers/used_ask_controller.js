import { Controller } from "@hotwired/stimulus"

// Used 1 bottle asks first (supplies/actions): sending its form opens "Used 1 bottle of Shampoo?
// Cancel · Yes, save" in place of the buttons (and of Details beside them: data-hide-while-asking).
// Yes sends the form; Cancel or Escape puts the buttons back. Without JavaScript Used 1 saves at once
export default class extends Controller {
  static targets = ["buttons", "panel", "yes"]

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
    this.confirmed = true
    this.toggle(false)
    this.form.requestSubmit()
  }

  cancel() {
    this.toggle(false)
    this.form?.querySelector("button")?.focus()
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
