# The Spending tab's amounts and kind colours
module SpendingsHelper
  # In the household's currency: NT$8,240
  def spending_money(amount) = money(amount, Current.household.default_currency)

  # The amount without its currency sign, for a calendar cell: 11,277 (12.50 in a currency with cents)
  def spending_number(amount)
    entry = Supplies::Currency[Current.household.default_currency] || Supplies::Currency["TWD"]
    money(amount, Current.household.default_currency).delete_prefix(entry.symbol)
  end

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

  # Find: the words found in text, each in a <mark>; the rest escaped
  def spending_mark(text, words)
    return text if words.blank? || text.blank?
    pattern = Regexp.union(words.map { Regexp.new(Regexp.escape(it), Regexp::IGNORECASE) })
    safe_join(text.to_s.split(/(#{pattern})/).map.with_index { |part, i| i.odd? ? tag.mark(part, class: "rounded-sm bg-amber-200") : part })
  end

  # Find: where it looked. "Searching all your spending · Mar 2016 – today", "Searching 2019",
  # "Searching September 2019", "Searching every September", then any kind, Paid with or amount filter
  def spending_find_scope(search, first_day)
    f = search.filters
    period =
      if f.year && f.month then l(Date.new(f.year, f.month, 1), format: :spending_month)
      elsif f.year then t("spendings.index.pick_year_option", year: f.year)
      elsif f.month then t("spendings.index.find_every_month", month: l(Date.new(2000, f.month, 1), format: :spending_month_name))
      end
    extra = []
    if f.kind_id && (kind = @find_kinds.find { it.id == f.kind_id }) then extra << kind.name end
    if f.payment_method_id && (method = @find_methods.find { it.id == f.payment_method_id }) then extra << method.label end
    if f.min || f.max
      extra << [ (spending_money(f.min) if f.min), (spending_money(f.max) if f.max) ].then { |from, to| from && to ? "#{from}–#{to}" : (from ? t("spendings.index.find_at_least", amount: from) : t("spendings.index.find_at_most", amount: to)) }
    end
    head = if period then t("spendings.index.find_scope_period_html", period:)
    else t("spendings.index.find_scope_all_html", since: first_day ? l(first_day, format: :spending_month) : t("spendings.index.find_scope_nothing"))
    end
    safe_join([ head, *extra ], " · ")
  end

  # Export's sheet: each month's count ({"2019-09" => 58}), and its words, for the line over Download
  def spending_export_data(months)
    words = { count: t("spendings.export.line_count"), done: t("spendings.export.done"), nothing: t("spendings.export.nothing") }
    { spending_export_counts_value: months.to_json, spending_export_words_value: words.to_json }
  end
end
