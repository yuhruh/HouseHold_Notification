import { Controller } from "@hotwired/stimulus"

// Record form "Amount paid": Not paid yet clears the payment, Paid in full copies the amount due
// (and follows it), Partly paid takes an amount up to the amount due. Choosing a payment fills an
// empty paid date with today. A partial amount over the amount due is marked red with a warning,
// and the form's save buttons are disabled until it's fixed. Whole-number currencies (TWD) take
// amounts without cents: switching to one rounds the amounts and steps the fields by 1.
//
// Card discount or bonus (optional): "+ Card discount or bonus?" opens a small receipt, Amount due
// − Card discount = You paid. Paid in full then pays the amount due less the discount; Partly paid
// shows what's left. ✕ (or leaving it blank) makes the discount 0 again. Opening, closing and a new
// payment method are announced (paid-amount:opened / closed / method) for its "What kind?" line.
export default class extends Controller {
  static targets = ["due", "paid", "paidField", "paidOn", "choice", "warning", "currency",
    "discountBox", "discountLink", "discountClose", "discount", "discountWarning", "receipt", "receiptDue",
    "receiptTotal", "receiptPaid", "receiptLeft", "receiptLeftAmount"]
  static values = { whole: Array, currency: String, symbols: Object }

  connect() {
    if (this.hasDiscountTarget) {
      this.discountCloseTarget.hidden = false
      this.receiptTotalTargets.forEach((el) => { el.hidden = false })
      this.toggleReceipt(this.discountTarget.value !== "" && parseFloat(this.discountTarget.value) !== 0)
    }
    this.show(false)
  }

  currency() {
    const whole = this.isWhole
    for (const field of [this.dueTarget, this.paidTarget, ...this.discountTargets]) {
      field.step = whole ? "1" : "0.01"
      if (whole && field.value !== "") field.value = Math.round(parseFloat(field.value))
    }
    this.sync()
  }

  choose() {
    this.show(true)
  }

  sync() {
    if (this.selected === "full") this.paidTarget.value = this.fullAmount
    this.paidTarget.max = this.fullAmount
    this.check()
  }

  check() {
    const due = parseFloat(this.dueTarget.value)
    const paid = parseFloat(this.paidTarget.value)
    const discount = this.discountAmount
    const discountOver = !isNaN(due) && discount > due
    const over = !discountOver && this.selected === "partial" && !isNaN(due) && !isNaN(paid) && paid + discount > due
    this.mark(this.paidTarget, this.warningTarget, over)
    if (this.hasDiscountTarget) this.mark(this.discountTarget, this.discountWarningTarget, discountOver)
    this.element.closest("form").querySelectorAll("input[type=submit], button[type=submit]").forEach((button) => { button.disabled = over || discountOver })
    this.renderReceipt()
  }

  show(changed) {
    const choice = this.selected
    this.paidFieldTarget.hidden = choice !== "partial"
    if (this.hasDiscountBoxTarget) this.discountBoxTarget.hidden = choice === "none"
    this.paidTarget.max = this.fullAmount
    if (changed) {
      if (choice === "none") {
        this.paidTarget.value = ""
        this.paidOnTarget.value = ""
        if (this.hasDiscountTarget) this.closeDiscount()
      } else {
        if (choice === "full") this.paidTarget.value = this.fullAmount
        if (choice === "partial") {
          if (this.paidTarget.value === String(this.fullAmount)) this.paidTarget.value = ""
          this.paidTarget.focus()
        }
        if (this.paidOnTarget.value === "") this.paidOnTarget.value = new Date().toLocaleDateString("en-CA")
      }
    }
    this.check()
  }

  openDiscount() {
    this.toggleReceipt(true)
    this.discountTarget.focus()
    this.dispatch("opened", { detail: this.method })
  }

  closeDiscount() {
    this.discountTarget.value = ""
    this.toggleReceipt(false)
    this.sync()
    this.dispatch("closed")
    if (this.selected !== "none") this.discountLinkTarget.focus()
  }

  methodChanged() {
    if (this.hasReceiptTarget && !this.receiptTarget.hidden) this.dispatch("method", { detail: this.method })
  }

  // The chosen payment method: its id and name
  get method() {
    const select = this.element.querySelector("select[name='record[payment_method_id]']")
    const option = select?.selectedOptions[0]
    return { id: select?.value || "", name: option?.textContent.trim() || "" }
  }

  toggleReceipt(open) {
    this.receiptTarget.hidden = !open
    this.discountLinkTarget.hidden = open
  }

  renderReceipt() {
    if (!this.hasReceiptTarget) return
    const due = parseFloat(this.dueTarget.value)
    const paid = parseFloat(this.paidTarget.value)
    this.receiptDueTarget.textContent = this.format(due)
    this.receiptPaidTarget.textContent = this.format(this.selected === "partial" ? paid : this.fullAmount)
    const left = due - this.discountAmount - (isNaN(paid) ? 0 : paid)
    this.receiptLeftTarget.hidden = this.selected !== "partial" || isNaN(due) || !(left > 0)
    this.receiptLeftAmountTarget.textContent = this.format(left)
  }

  mark(field, warning, bad) {
    warning.hidden = !bad
    field.classList.toggle("border-red-600", bad)
    field.classList.toggle("ring-2", bad)
    field.classList.toggle("ring-red-600", bad)
    field.classList.toggle("border-gray-400", !bad)
    if (bad) field.setAttribute("aria-invalid", "true")
    else field.removeAttribute("aria-invalid")
  }

  // Paid in full: the amount due less the card discount (never below 0); blank without an amount due
  get fullAmount() {
    const due = parseFloat(this.dueTarget.value)
    if (isNaN(due)) return this.dueTarget.value
    const amount = Math.max(due - this.discountAmount, 0)
    return this.isWhole ? Math.round(amount) : Math.round(amount * 100) / 100
  }

  get discountAmount() {
    if (!this.hasDiscountTarget) return 0
    const discount = parseFloat(this.discountTarget.value)
    return isNaN(discount) || discount < 0 ? 0 : discount
  }

  get currencyCode() {
    return this.hasCurrencyTarget ? this.currencyTarget.value : this.currencyValue
  }

  get isWhole() {
    return this.wholeValue.includes(this.currencyCode)
  }

  format(amount) {
    if (isNaN(amount)) return "–"
    const digits = this.isWhole ? 0 : 2
    const symbol = this.symbolsValue[this.currencyCode] || ""
    return symbol + amount.toLocaleString("en-US", { minimumFractionDigits: digits, maximumFractionDigits: digits })
  }

  get selected() {
    return this.choiceTargets.find((radio) => radio.checked)?.value
  }
}
