import { Controller } from "@hotwired/stimulus"

// Add / Edit spending (spendings/_form): How much is checked as it's typed. Below 0, 0, or the top
// (max) and up: a red line under the field (messages, the same words the server uses), the field
// red and aria-invalid, and Save turned off. Empty: Save off, and the line only once something has
// been typed in the field (so a new form doesn't open on an error).
export default class extends Controller {
  static targets = ["amount", "error", "submit"]
  static values = { messages: Object, max: Number }

  connect() {
    // A form the server sent back with a line already shows it
    this.touched = this.amountTarget.value !== "" || !this.errorTarget.hidden
    this.check()
  }

  typed() {
    this.touched = true
    this.check()
  }

  check() {
    const problem = this.problem()
    const shown = problem && problem !== "waiting" ? problem : null
    this.errorTarget.textContent = shown ? this.messagesValue[shown] : ""
    this.errorTarget.hidden = !shown
    this.amountTarget.setAttribute("aria-invalid", shown ? "true" : "false")
    this.amountTarget.classList.toggle("border-red-600", !!shown)
    this.amountTarget.classList.toggle("bg-red-50", !!shown)
    this.amountTarget.classList.toggle("border-gray-400", !shown)
    this.amountTarget.classList.toggle("bg-white", !shown)
    this.submitTarget.disabled = !!problem
  }

  // null when it's fine; "waiting" for an empty field nobody has typed in yet
  problem() {
    const field = this.amountTarget
    const raw = field.value.trim()
    // A number field reports "" for half-typed text like "-", and says so with badInput
    if (raw === "") return field.validity.badInput || this.touched ? "empty_amount" : "waiting"
    const amount = Number(raw)
    if (Number.isNaN(amount)) return "empty_amount"
    if (amount < 0) return "negative"
    if (amount === 0) return "empty_amount"
    if (amount >= this.maxValue) return "too_large"
    return null
  }
}
