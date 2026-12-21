module PaymentMethodsHelper
  # Yours: the only ones you see in Settings and pick from in any "Paid with" menu
  def my_payment_methods = Current.household.payment_methods.of(Current.user)

  # A method as you may see it: its name and last digits if it's yours, "Alex's method" if not, nil for none
  def paid_with(method) = method&.label_for(Current.user)

  # "12 bills, 3 spendings and 1 fill-up": what a method is used on, from PaymentMethod.uses_by_id. Other
  # members' spending is private: only that there is some, with no number
  def payment_method_uses(uses)
    parts = PaymentMethod::USES.filter_map { |use| t("payment_methods.index.uses.#{use}", count: uses[use]) if uses[use].to_i.positive? }
    parts << t("payment_methods.index.uses.others_spendings") if uses[:others_spendings]
    parts.to_sentence(**t("payment_methods.index.uses_join").symbolize_keys)
  end

  # data-* for the element around a Payment Method menu and its "+ New payment method…" fields: the
  # active methods you have by name (lower case), for "You already have …"
  def new_payment_method_data
    existing = my_payment_methods.active.to_h { |pm| [ pm.name.squish.downcase, pm.label ] }
    { controller: "new-payment-method", new_payment_method_existing_value: existing.to_json,
      new_payment_method_same_value: t("payment_methods.inline.already_have", name: "%{name}") }
  end

  # The menu's choice: "new" while a method typed in under it is waiting to be saved
  def payment_method_choice(model) = @new_payment_method&.new_record? ? InlinePaymentMethod::NEW : model.payment_method_id

  # 從備註指定付款方式: existing methods, "＋ new: <suggestion>", or skip
  def note_keyword_options(plan, keyword)
    methods = my_payment_methods.active.order(:name)
    suggestion = plan.suggestion(keyword.keyword)
    options = []
    unless methods.any? { |pm| pm.name == suggestion[:name] }
      options << [ t("payment_methods.from_notes.new_method", name: suggestion[:name], kind: t("payment_methods.kinds.#{suggestion[:kind]}")),
                   "new:#{suggestion[:kind]}:#{suggestion[:name]}" ]
    end
    options += methods.map { |pm| [ pm.label, "pm:#{pm.id}" ] }
    options << [ t("payment_methods.from_notes.skip"), PaymentMethods::FromNotes::SKIP ]
    options_for_select(options, keyword.choice)
  end
end
