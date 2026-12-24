module RecordsHelper
  # Unpaid stands out in red; overdue is the strongest (solid red)
  STATUS_CLASSES = { paid: "bg-green-100 text-green-800", overdue: "bg-red-600 text-white",
                     partial: "bg-amber-100 text-amber-900", unpaid: "bg-red-100 text-red-700", autopay: "bg-blue-100 text-blue-900" }.freeze

  # Records list cards that still need paying get a light tint (red when overdue); paid cards stay white.
  # Dark mode: a softer tint (classes are written out in full so Tailwind finds them)
  CARD_CLASSES = { paid: "bg-white", unpaid: "bg-amber-50 dark:bg-amber-50/60",
                   partial: "bg-amber-50 dark:bg-amber-50/60", overdue: "bg-red-50 dark:bg-red-50/60", autopay: "bg-blue-50 dark:bg-blue-50/60" }.freeze

  def record_card_class(record) = CARD_CLASSES[record.status]

  # The orange line on a bill a utility sync added or filled in (Utilities::SyncSource), by its external_ref
  def record_sync_label(record)
    t((Utilities::SyncSource.for_ref(record.external_ref) || Utilities::SyncSource[:gas]).synced_label)
  end

  # A date on Bills › To Pay and Coming Up: "Dec 25", with the year when it isn't this year ("Jan 17, 2027")
  def pending_day(date, today: Current.household&.today || Date.current)
    l(date, format: date.year == today.year ? :pending_day : :pending_day_year)
  end

  # Coming Up › Waiting For The Bill: what fills a waiting bill in, from its template's last sync ref
  def waiting_source_text(ref)
    return t("pending.waiting.none") if ref.nil?

    t((Utilities::SyncSource.for_ref(ref) || Utilities::SyncSource[:gas]).waiting_label)
  end

  # Who an Activity line came from when no person did it: the sync that logged it, or nil
  def record_event_source(event)
    source = Utilities::SyncSource.for_event(event.action)
    t(source.activity_label) if source
  end

  # A record type's name with its picture in front (icons/expense.png, maintenance.png, tax.png), sized to the
  # surrounding text
  def record_type_label(type)
    safe_join([ image_tag("icons/#{type}.png", alt: "", class: "inline h-[1.2em] w-[1.2em] object-contain align-[-0.25em]"), " ", t("records.types.#{type}") ])
  end

  # A paid auto-pay bill says so: "↻ Paid · auto"
  def record_status_badge(record)
    status = record.status
    label = if record.maintenance? then t("records.maintenance_status.#{status}")
    elsif status == :paid && record.autopay? then "↻ #{t("records.status.paid_auto")}"
    else t("records.status.#{status}")
    end
    tag.span(label, class: "whitespace-nowrap rounded px-1.5 py-0.5 text-xs font-medium #{STATUS_CLASSES[status]}")
  end

  # The record page's status line: what state the bill is in and how urgent it is, worked out from
  # the record (amounts, due and paid dates). Returns the headline, the line under it and its look.
  STATUS_LINE_LOOKS = {
    paid: { box: "bg-white", text: "text-green-800", icon: "check" },
    overdue: { box: "bg-red-50 dark:bg-red-50/60", text: "text-red-700", icon: "alert" },
    partial: { box: "bg-amber-50 dark:bg-amber-50/60", text: "text-amber-900", icon: "clock" },
    unpaid: { box: "bg-amber-50 dark:bg-amber-50/60", text: "text-amber-900", icon: "clock" },
    autopay: { box: "bg-blue-50 dark:bg-blue-50/60", text: "text-blue-900", icon: "clock" }
  }.freeze

  def record_status_line(record, today = Date.current)
    scope = "records.show.status_line"
    status = record.status(today:)
    return maintenance_status_line(record, status, today, scope) if record.maintenance?

    left = Reminders::Wording.outstanding(record)
    left_text = left && t("#{scope}.left_to_pay", amount: left)
    due_text = record.due_on ? t("#{scope}.due", date: l(record.due_on)) : t("#{scope}.no_due")
    headline, detail =
      case status
      when :paid
        [ t("#{scope}.paid_on", date: l(record.paid_on)),
          [ paid_with_discount(record), paid_with(record.payment_method) ].compact.join(" · ") ]
      when :overdue
        [ [ Reminders::Wording.relative("bill", record.due_on, today).upcase_first, left_text ].compact.join(" · "),
          t("#{scope}.was_due", date: l(record.due_on)) ]
      when :partial
        [ [ t("#{scope}.partly_paid"), left_text ].compact.join(" · "), due_text ]
      when :autopay
        [ [ t("#{scope}.autopay"), left_text ].compact.join(" · "),
          t("#{scope}.autopay_detail", date: l(record.due_on), expected: l(record.autopay_expected_on)) ]
      else
        [ [ t("#{scope}.not_paid"), (Reminders::Wording.relative("bill", record.due_on, today) if record.due_on) ].compact.join(" · "),
          [ due_text, left_text ].compact.join(" · ") ]
      end
    { headline:, detail: detail.presence, **STATUS_LINE_LOOKS[status] }
  end

  # "NT$450", or with a card discount "NT$450 + NT$100 card discount" (nil when nothing is paid)
  def paid_with_discount(record)
    return unless record.amount_paid
    paid = money(record.amount_paid, record.currency)
    return paid unless record.amount_discount
    discount = money(record.amount_discount, record.currency)
    if record.discount_kind then t("records.show.status_line.paid_with_discount_kind", paid:, discount:, kind: record.discount_kind)
    else t("records.show.status_line.paid_with_discount", paid:, discount:)
    end
  end

  # "NT$100 off" or "NT$100 off · LINE Points" (中文: "LINE Points 折抵 NT$100"), for a record with a discount
  def discount_off(record)
    amount = money(record.amount_discount, record.currency)
    record.discount_kind ? t("records.index.discount_off_kind", amount:, kind: record.discount_kind) : t("records.index.discount_off", amount:)
  end

  # Maintenance is a task, not a bill: done (with what it cost) or not done yet, with its expected cost
  def maintenance_status_line(record, status, today, scope)
    expected = t("#{scope}.expected_cost", amount: money(record.amount_required, record.currency)) if record.amount_required
    due_text = record.due_on ? t("#{scope}.due", date: l(record.due_on)) : t("#{scope}.no_due")
    headline, detail =
      case status
      when :paid
        [ t("#{scope}.done_on", date: l(record.paid_on)),
          [ (t("#{scope}.spent", amount: money(record.amount_paid, record.currency)) if record.amount_paid), paid_with(record.payment_method) ].compact.join(" · ") ]
      when :overdue
        [ Reminders::Wording.relative("bill", record.due_on, today).upcase_first, [ t("#{scope}.was_due", date: l(record.due_on)), expected ].compact.join(" · ") ]
      else
        [ [ t("#{scope}.not_done"), (Reminders::Wording.relative("bill", record.due_on, today) if record.due_on) ].compact.join(" · "),
          [ due_text, expected ].compact.join(" · ") ]
      end
    { headline:, detail: detail.presence, **STATUS_LINE_LOOKS[status] }
  end

  # Maintenance names its amounts, date and note as a task: Expected Cost, Cost, Done On, Note
  MAINTENANCE_LABELS = { "amount_required" => "expected_cost", "amount_paid" => "cost", "paid_on" => "done_on", "payment_note" => "note" }.freeze

  def record_attr_label(record, attr)
    key = MAINTENANCE_LABELS[attr.to_s] if record.maintenance?
    key ? t("records.show.labels.#{key}") : Record.human_attribute_name(attr)
  end

  def category_options(record)
    categories = Current.household.categories.ordered.where(archived_at: nil).or(Current.household.categories.where(id: record.category_id))
    categories.group_by(&:record_type).map do |type, list|
      [ t("records.types.#{type}"), list.map { |c| [ c.detail_required ? "#{c.name} (#{c.detail_label})" : c.name, c.id ] } ]
    end
  end

  # `add`: the last choice is "+ New payment method…" (InlinePaymentMethod), for those who may add one
  # Your active methods, and the one it has now (archived, or another member's: "Alex's method", kept
  # unless you pick one of yours)
  def payment_method_options(record, add: false)
    options = my_payment_methods.active.or(Current.household.payment_methods.where(id: record.payment_method_id))
      .includes(:user).sort_by { [ it.mine?(Current.user) ? 0 : 1, it.name ] }.map { |pm| [ paid_with(pm), pm.id ] }
    add && policy(PaymentMethod).create? ? options << [ t("payment_methods.inline.add"), InlinePaymentMethod::NEW ] : options
  end

  # New records start with the payment method of the household's latest record in the same
  # category (latest paid first): { "category_id" => payment_method_id }, your active methods only
  def last_payment_methods
    active = my_payment_methods.active.pluck(:id).to_set
    Current.household.records.where.not(payment_method_id: nil).order(Arel.sql("paid_on DESC NULLS LAST"), id: :desc)
      .pluck(:category_id, :payment_method_id).each_with_object({}) { |(category, pm), map| map[category.to_s] ||= pm if active.include?(pm) }
  end

  # The discount kinds this household has used (LINE Points, Pi 幣…), most used first, then most recent
  def discount_kinds(limit: 8)
    Current.household.records.where.not(discount_kind: nil).group(:discount_kind)
      .order(Arel.sql("COUNT(*) DESC, MAX(paid_on) DESC NULLS LAST")).limit(limit).pluck(:discount_kind)
  end

  # Each payment method's kind from its latest bill with a discount ("" when that one had no kind), so
  # Record Payment can fill it in: {"payment_method_id" => "LINE Points"}
  def last_discount_kinds
    Current.household.records.where.not(amount_discount: nil).where.not(payment_method_id: nil)
      .order(Arel.sql("paid_on DESC NULLS LAST"), id: :desc).pluck(:payment_method_id, :discount_kind)
      .each_with_object({}) { |(pm, kind), map| map[pm.to_s] = kind.to_s unless map.key?(pm.to_s) }
  end

  # Page numbers to link: the first, the last and two either side of the current one; nil = a gap
  def page_window(page, pages)
    shown = ([ 1, pages ] + ((page - 2)..(page + 2)).to_a).select { |n| n.between?(1, pages) }.uniq.sort
    shown.each_with_object([]) { |n, list| list << nil if list.any? && n > list.last + 1; list << n }
  end

  # Bills › All: the filters in use as [label, url without it], for the tags beside the folded Filters
  # button (the amount filter from the summary has its own tag)
  def filter_chips(filter)
    p = filter.params
    household = Current.household
    labels = {
      q: p[:q] && t("records.index.search_chip", q: p[:q]),
      year: p[:year],
      month: p[:month] && t("date.abbr_month_names")[p[:month].to_i],
      type: p[:type] && t("records.types.#{p[:type]}", default: p[:type]),
      category_id: p[:category_id] && household.categories.find_by(id: p[:category_id])&.name,
      status: p[:status] && t("records.status.#{p[:status]}", default: p[:status]),
      payment_method_id: p[:payment_method_id] && paid_with(household.payment_methods.find_by(id: p[:payment_method_id]))
    }
    labels.compact_blank.map { |key, label| [ label.to_s, household_records_path(household, p.except(key)) ] }
  end

  def month_options = (1..12).map { |m| [ t("date.abbr_month_names")[m], m ] }

  # Amount field value and step: whole numbers for TWD (1536, not 1536.0), cents otherwise
  def amount_value(amount, currency) = Household::WHOLE_CURRENCIES.include?(currency) && amount ? amount.round.to_i : amount
  def amount_step(currency) = Household::WHOLE_CURRENCIES.include?(currency) ? "1" : "0.01"

  # A summary Required / Paid amount that lists the records it adds up (current filters kept)
  def amount_link(row, params, column)
    value = row.public_send(column)
    amount = money(value, row.currency)
    return amount unless value.positive?

    link_to amount, household_records_path(Current.household, params.merge({ amount: column.to_s, type: row.record_type, currency: row.currency }.compact)),
      class: "underline", title: t("records.index.show_#{column}")
  end
end
