import { Controller } from "@hotwired/stimulus"

// Supplies › All's "out a while" card (supplies/tidy): as boxes are ticked or unticked, "3 picked" and the
// button's "Archive 3" follow; with none ticked the button reads "Keep all 4" (the unticked ones are kept)
export default class extends Controller {
  static targets = [ "box", "picked", "label" ]
  static values = { picked: String, archive: String, keep: String }

  count() {
    const n = this.boxTargets.filter((box) => box.checked).length
    this.pickedTarget.textContent = this.pickedValue.replace("%{count}", n)
    this.labelTarget.textContent = n === 0 ? this.keepValue : this.archiveValue.replace("%{count}", n)
  }
}
