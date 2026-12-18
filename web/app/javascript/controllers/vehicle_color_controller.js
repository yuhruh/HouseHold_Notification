import { Controller } from "@hotwired/stimulus"

// Add a vehicle / Edit (vehicles/_form): tapping a color, a body style (Hatchback / Sedan) or Car / Scooter
// redraws the chosen Kind button's picture (the other keeps today's), both body style tiles (each its own
// shape, in the color) and the preview under the swatches, "Red Altis". A color keeps the style and a style
// keeps the color. Body style hides for a scooter. Without JavaScript the pictures show what's saved and
// the form still saves
export default class extends Controller {
  static targets = ["picture", "preview", "name", "styles", "stylePicture"]
  static values = { pictures: Object, kinds: Object, template: String }

  connect() { this.update() }

  update() {
    const kind = this.checked("kind") || "car"
    const colorInput = this.element.querySelector("input[name='vehicle[color]']:checked")
    const color = colorInput?.value || ""
    const style = this.checked("body_style") || "hatchback"
    const shape = (k) => k === "scooter" ? "scooter" : style
    this.pictureTargets.forEach((picture) => {
      picture.src = this.picturesValue[shape(picture.dataset.kind)][picture.dataset.kind === kind ? color : ""]
    })
    this.stylePictureTargets.forEach((picture) => { picture.src = this.picturesValue[picture.dataset.style][color] })
    if (this.hasStylesTarget) this.stylesTarget.hidden = kind === "scooter"
    if (this.hasPreviewTarget) this.previewTarget.src = this.picturesValue[shape(kind)][color]
    if (this.hasNameTarget) {
      const name = this.field("nickname") || this.field("model") || this.kindsValue[kind]
      this.nameTarget.textContent = color ? this.templateValue.replace("%{color}", colorInput.dataset.name).replace("%{name}", name) : name
    }
  }

  checked(attribute) { return this.element.querySelector(`input[name='vehicle[${attribute}]']:checked`)?.value }

  field(attribute) { return this.element.querySelector(`[name='vehicle[${attribute}]']`)?.value.trim() }
}
