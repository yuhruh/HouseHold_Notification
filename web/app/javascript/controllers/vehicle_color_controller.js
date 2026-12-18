import { Controller } from "@hotwired/stimulus"

// Add a vehicle / Edit (vehicles/_form): tapping a color, a body style (Hatchback, Sedan, SUV, Pickup, RV)
// or Car / Scooter redraws the chosen Kind button's picture (the other keeps today's), every body style tile
// (each its own shape, in the color), the pips under the style row and the preview under the swatches,
// "Red Altis". A color keeps the style and a style keeps the color. Body style hides for a scooter. The
// style row scrolls sideways; on open it shows the chosen tile. Without JavaScript the pictures show what's
// saved and the form still saves
export default class extends Controller {
  static targets = ["picture", "preview", "name", "styles", "stylePicture", "styleRow", "pip"]
  static values = { pictures: Object, kinds: Object, template: String }

  connect() {
    this.update()
    this.showChosenStyle()
  }

  // Scroll the style row (not the page) so the chosen tile is in view, e.g. Edit of a saved RV
  showChosenStyle() {
    if (!this.hasStyleRowTarget) return
    const tile = this.styleRowTarget.querySelector("input:checked")?.closest("label")
    if (tile) this.styleRowTarget.scrollLeft = tile.offsetLeft - this.styleRowTarget.offsetLeft - 4
  }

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
    this.pipTargets.forEach((pip) => pip.toggleAttribute("data-on", pip.dataset.style === style))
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
