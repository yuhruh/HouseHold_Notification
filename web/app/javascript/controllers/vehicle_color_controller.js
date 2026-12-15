import { Controller } from "@hotwired/stimulus"

// Add a vehicle / Edit (vehicles/_form): tapping a color, or Car / Scooter, redraws the chosen Kind
// button's picture in that color (the other keeps today's) and the preview under the swatches,
// "Red Altis". Without JavaScript the pictures show the saved color and the form still saves
export default class extends Controller {
  static targets = ["picture", "preview", "name"]
  static values = { pictures: Object, kinds: Object, template: String }

  connect() { this.update() }

  update() {
    const kind = this.checked("kind") || "car"
    const colorInput = this.element.querySelector("input[name='vehicle[color]']:checked")
    const color = colorInput?.value || ""
    this.pictureTargets.forEach((picture) => {
      picture.src = this.picturesValue[picture.dataset.kind][picture.dataset.kind === kind ? color : ""]
    })
    if (this.hasPreviewTarget) this.previewTarget.src = this.picturesValue[kind][color]
    if (this.hasNameTarget) {
      const name = this.field("nickname") || this.field("model") || this.kindsValue[kind]
      this.nameTarget.textContent = color ? this.templateValue.replace("%{color}", colorInput.dataset.name).replace("%{name}", name) : name
    }
  }

  checked(attribute) { return this.element.querySelector(`input[name='vehicle[${attribute}]']:checked`)?.value }

  field(attribute) { return this.element.querySelector(`[name='vehicle[${attribute}]']`)?.value.trim() }
}
