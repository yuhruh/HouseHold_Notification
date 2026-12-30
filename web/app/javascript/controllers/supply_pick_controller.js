import { Controller } from "@hotwired/stimulus"

// "What did you buy?": typing narrows the list; a group with nothing left hides. The folded Archived
// section (fold) opens while there's a search, so a match inside it shows
export default class extends Controller {
  static targets = ["query", "item", "group", "fold"]

  filter() {
    const query = this.queryTarget.value.trim().toLowerCase()
    this.itemTargets.forEach((item) => { item.hidden = query !== "" && !item.dataset.name.includes(query) })
    this.groupTargets.forEach((group) => { group.hidden = !group.querySelector("li:not([hidden])") })
    if (query !== "") this.foldTargets.forEach((fold) => { fold.open = true })
  }
}
