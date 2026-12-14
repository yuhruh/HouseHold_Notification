import { Controller } from "@hotwired/stimulus"

// Record form "Amount paid": Not paid yet clears the payment, Paid in full copies the amount due
// (and follows it), Partly paid takes an amount up to the amount due. Choosing a payment fills an
// empty paid date with today. The card discount and a partial amount are marked red with a warning
// when below 0, over the amount due, or with more decimals than the currency has, and the form's save
// buttons are disabled until it's fixed. Whole-number currencies (TWD) take amounts without cents:
// switching to one rounds the amounts and steps the fields by 1; others (USD) go to cents.
//
// The receipt, always there once a payment is chosen: Amount due − Card discount (optional, blank is 0)
// = You paid. Paid in full shows the amount due less the discount; Partly paid types the amount into
// You paid and shows what's left. A discount appearing (0 → more), going back to 0, and a new payment
// method while there is one are announced (paid-amount:opened / closed / method) for its "Kind" line,
// which shows only while there's a discount.
export default class extends Controller {
  static targets = ["due", "paid", "paidField", "paidOn", "choice", "warning", "currency",
    "discountBox", "discount", "discountWarning", "kindRow", "receiptDue", "receiptPaid", "receiptLeft", "receiptLeftAmount"]
  static values = { whole: Array, currency: String, symbols: Object, messages: Object }

  connect() {
    this.hadDiscount = this.discountAmount > 0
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
    const discountProblem = this.hasDiscountTarget ? this.problem(this.discountTarget, !isNaN(due) && discount > due) : null
    // One message at a time: a discount that's wrong is fixed first
    this.paidProblem = !discountProblem && this.selected === "partial" ? this.problem(this.paidTarget, !isNaN(due) && !isNaN(paid) && paid + discount > due) : null
    this.mark(this.paidTarget, this.warningTarget, this.paidProblem)
    if (this.hasDiscountTarget) this.mark(this.discountTarget, this.discountWarningTarget, discountProblem)
    this.element.closest("form").querySelectorAll("input[type=submit], button[type=submit]").forEach((button) => { button.disabled = !!(this.paidProblem || discountProblem) })
    this.toggleKind()
    this.renderReceipt()
  }

  // What's wrong with an amount box, as typed: "range" (below 0, or over the amount due), "decimals" (finer
  // than the currency allows: whole TWD, cents for USD, the browser's own step check), or null. Blank is 0
  problem(field, over) {
    if (field.value === "") return null
    if (parseFloat(field.value) < 0 || over) return "range"
    if (field.validity.stepMismatch) return "decimals"
    return null
  }

  show(changed) {
    const choice = this.selected
    this.paidFieldTarget.hidden = choice !== "partial"
    if (this.hasReceiptPaidTarget) this.receiptPaidTarget.hidden = choice === "partial"
    if (this.hasDiscountBoxTarget) this.discountBoxTarget.hidden = choice === "none"
    this.paidTarget.max = this.fullAmount
    if (changed) {
      if (choice === "none") {
        this.paidTarget.value = ""
        this.paidOnTarget.value = ""
        if (this.hasDiscountTarget) this.discountTarget.value = ""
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

  methodChanged() {
    if (this.hasKindRowTarget && !this.kindRowTarget.hidden) this.dispatch("method", { detail: this.method })
  }

  // "Kind" shows while there's a discount; announced when one appears (to fill in the method's last kind)
  // and when it goes back to 0 (no discount, no kind)
  toggleKind() {
    if (!this.hasKindRowTarget) return
    const has = this.discountAmount > 0
    this.kindRowTarget.hidden = !has
    if (has === this.hadDiscount) return
    this.hadDiscount = has
    if (has) this.dispatch("opened", { detail: this.method })
    else this.dispatch("closed")
  }

  // The chosen payment method: its id and name
  get method() {
    const select = this.element.querySelector("select[name='record[payment_method_id]']")
    const option = select?.selectedOptions[0]
    return { id: select?.value || "", name: option?.textContent.trim() || "" }
  }

  renderReceipt() {
    if (!this.hasReceiptDueTarget) return
    const due = parseFloat(this.dueTarget.value)
    const paid = parseFloat(this.paidTarget.value)
    this.receiptDueTarget.textContent = this.format(due)
    this.receiptPaidTarget.textContent = this.format(this.selected === "partial" ? paid : parseFloat(this.fullAmount)) // "–" without an amount due
    const left = due - this.discountAmount - (isNaN(paid) ? 0 : paid)
    this.receiptLeftTarget.hidden = this.selected !== "partial" || isNaN(due) || !(left > 0) || !!this.paidProblem // nothing left to pay beside a red You paid
    this.receiptLeftAmountTarget.textContent = this.format(left)
  }

  // A problem marks the box red with its message: the page's own (between 0 and the amount due), or the
  // currency's decimals message
  mark(field, warning, problem) {
    const bad = !!problem
    warning.dataset.rangeMessage ??= warning.textContent
    warning.textContent = problem === "decimals" ? this.decimalsMessage : warning.dataset.rangeMessage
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

  get decimalsMessage() {
    return (this.messagesValue[this.isWhole ? "whole" : "cents"] || "").replace("%{currency}", this.currencyCode)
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
