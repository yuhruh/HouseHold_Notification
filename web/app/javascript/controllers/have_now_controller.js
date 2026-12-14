import { Controller } from "@hotwired/stimulus"

// New item's "How many do you have now?" (supplies/_form): it starts empty and, until the person
// types in it, follows "How many you bought" under "I already bought these", in blue with a line
// saying so. A 0 is then saved only when someone types 0.
export default class extends Controller {
  static targets = ["level", "note"]
  static FOLLOWING = ["border-blue-800", "bg-blue-50", "text-blue-900"]

  connect() {
    this.following = this.levelTarget.value === ""
  }

  bought(event) {
    if (!this.following) return
    this.levelTarget.value = event.target.value
    this.show(event.target.value !== "")
  }

  typed() {
    this.following = this.levelTarget.value === ""
    this.show(false)
  }

  show(on) {
    this.levelTarget.classList.toggle("border-gray-400", !on)
    this.constructor.FOLLOWING.forEach((name) => this.levelTarget.classList.toggle(name, on))
    if (this.hasNoteTarget) this.noteTarget.hidden = !on
  }
}
