import { Controller } from "@hotwired/stimulus"

// "Which one did you use?" after one or more picks (supplies/actions): no clock while it is open. When it
// closes (Done, a tap outside, Escape) the ✓ line for everything picked (its `line` template) goes
// where a plain Used 1's line goes, under the buttons. That line (used-line) then stays 8 seconds, with an
// Undo for all of it, and its going lets the list put itself in order (supplies-order#lineGone)
export default class extends Controller {
  static targets = ["line", "slot"]

  closed(event) {
    if (event.target.open || !this.hasLineTarget || !this.hasSlotTarget) return

    const template = this.lineTarget
    this.slotTarget.replaceChildren(template.content.cloneNode(true))
    template.remove()
  }
}
