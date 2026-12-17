# The Spending tab's amounts and kind colours
module SpendingsHelper
  # In the household's currency: NT$8,240
  def spending_money(amount) = money(amount, Current.household.default_currency)

  # A phone's calendar cell is narrow: 815, then 1.2k from a thousand up
  def spending_short(amount)
    amount >= 1000 ? "#{number_with_precision(amount / 1000.0, precision: 1)}k" : number_with_delimiter(amount.round)
  end

  # A kind's colour as a solid swatch class (grey when it has none), in the person's supply palette
  def spending_kind_solid(kind) = supply_color_tone(kind&.color)[:solid]

  def spending_kind_dot(kind, size: "h-2.5 w-2.5") = supply_color_dot(kind&.color, size:)

  # "NT$600 more than November" / "less" / "Same as November"; nothing when last month had none
  def spending_change(month)
    return if month.last_total.zero?
    name = l(month.month.prev_month, format: :spending_month_name)
    change = month.change
    return t("spendings.index.same_as", month: name) if change.zero?
    t("spendings.index.#{change.positive? ? 'more_than' : 'less_than'}", amount: spending_money(change.abs), month: name)
  end
end
