import { Controller } from "@hotwired/stimulus"

// Ledger settings menu (household_settings/_layout): a group heading folds or opens its sections. Every
// copy of that group on the page (the desktop menu and the phone list) follows, and it's kept on the
// account (SettingsGroupsController), so the menu opens the same way next time on any device
export default class extends Controller {
  static targets = [ "heading", "items", "count", "chevron" ]
  static values = { url: String }

  toggle({ params: { key }, currentTarget }) {
    const open = currentTarget.getAttribute("aria-expanded") !== "true"
    const mine = (targets) => targets.filter((el) => el.dataset.key === key)
    mine(this.headingTargets).forEach((el) => el.setAttribute("aria-expanded", open))
    mine(this.itemsTargets).forEach((el) => el.classList.toggle("hidden", !open))
    mine(this.countTargets).forEach((el) => el.classList.toggle("hidden", open))
    mine(this.chevronTargets).forEach((el) => el.classList.toggle("-rotate-90", !open))
    const token = document.querySelector("meta[name=csrf-token]")?.content
    const url = `${this.urlValue.replace("KEY", encodeURIComponent(key))}?folded=${open ? 0 : 1}`
    fetch(url, { method: "PATCH", headers: { "X-CSRF-Token": token }, keepalive: true }).catch(() => {})
  }
}
