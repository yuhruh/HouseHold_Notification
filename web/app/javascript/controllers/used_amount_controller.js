import { Controller } from "@hotwired/stimulus"

// "Which one did you use?" with several brands: the 1 · 2 · 3 · Other row on top sets how many each
// brand's button takes. Its −1 reads −3, its form sends amount 3, and a line showing fewer than that
// turns off. Other opens a box for any number; until it holds a whole number from 1 up, every line is
// off. Without JavaScript the row stays hidden and each button takes 1 (supplies/used_amount_row)
export default class extends Controller {
  static targets = ["row", "chip", "otherWrap", "input", "choice", "mark"]

  connect() {
    this.rowTarget.hidden = false
    this.set(1)
  }

  pick(event) {
    this.otherWrapTarget.hidden = true
    this.press(event.currentTarget)
    this.set(Number(event.currentTarget.dataset.amount))
  }

  other(event) {
    this.press(event.currentTarget)
    this.otherWrapTarget.hidden = false
    this.inputTarget.focus()
    this.typed()
  }

  // Digits typed on a Chinese keyboard ("３") count too, as on the server
  typed() {
    const raw = this.inputTarget.value.trim().replace(/[０-９]/g, (digit) => String.fromCharCode(digit.charCodeAt(0) - 0xfee0))
    this.set(/^\d+$/.test(raw) && Number(raw) > 0 ? Number(raw) : null)
  }

  // `amount` null: no number yet, every line off
  set(amount) {
    this.choiceTargets.forEach((button) => {
      button.form.querySelector("input[name=amount]").value = amount ?? 1
      button.disabled = amount === null || (amount > 1 && Number(button.dataset.left) < amount)
      button.setAttribute("aria-label", amount > 1 ? button.dataset.labelMany.replace("__N__", amount) : button.dataset.labelOne)
    })
    this.markTargets.forEach((mark) => { mark.textContent = `−${amount ?? "?"}` })
  }

  press(chip) {
    this.chipTargets.forEach((each) => each.setAttribute("aria-pressed", each === chip))
  }
}
