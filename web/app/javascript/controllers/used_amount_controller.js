import { Controller } from "@hotwired/stimulus"

// "Which one did you use?" with several brands: the 1 · 2 · 3 · Other row on top sets how many each
// brand's button takes. Its −1 reads −3 and its form sends amount 3. A line showing fewer than that
// (but some) stays on when the other lines have the rest: "Used 1 here, Used 2 from Oct 21" under
// it, its −1 reads −1, and its form sends `here` (1), so the server takes the same split
// (supplies/counts#used_split); when they don't, it turns off. Other opens a box for any number; until
// it holds a whole number from 1 up, every line is off. Without JavaScript the row stays hidden and
// each button takes 1 (supplies/used_amount_row)
export default class extends Controller {
  static targets = ["row", "chip", "otherWrap", "input", "choice", "mark"]
  static values = { join: { type: String, default: ", " } }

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
      const left = Number(button.dataset.left)
      const short = amount > 1 && left < amount
      const split = short && left > 0 ? this.split(button, left, amount) : null
      button.form.querySelector("input[name=amount]").value = amount ?? 1
      const here = button.form.querySelector("input[name=here]")
      if (here) here.value = split ? left : ""
      button.disabled = amount === null || (short && !split)
      const words = button.querySelector("[data-spill]")
      if (words) {
        words.textContent = split ?? ""
        words.hidden = !split
      }
      const mark = this.markTargets.find((each) => button.contains(each))
      if (mark) mark.textContent = `−${split ? left : amount ?? "?"}`
      button.setAttribute("aria-label", split ? `${button.dataset.who}: ${split}` : amount > 1 ? button.dataset.labelMany.replace("__N__", amount) : button.dataset.labelOne)
    })
  }

  // "Used 1 here, Used 2 from Oct 21": `left` from this line, the rest from the other lines, top one
  // first (as Supplies::Brands#split), or null when they don't have enough
  split(button, left, amount) {
    if (!button.dataset.spillHere) return null
    let rest = amount - left
    const words = [button.dataset.spillHere.replace("__N__", left)]
    for (const other of this.choiceTargets) {
      if (rest <= 0) break
      if (other === button) continue
      const take = Math.min(Number(other.dataset.left), rest)
      if (take <= 0) continue
      words.push(other.dataset.spillFrom.replace("__N__", take))
      rest -= take
    }
    return rest > 0 ? null : words.join(this.joinValue)
  }

  press(chip) {
    this.chipTargets.forEach((each) => each.setAttribute("aria-pressed", each === chip))
  }
}
