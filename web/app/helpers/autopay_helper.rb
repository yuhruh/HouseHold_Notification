# The words on To Pay's auto-pay cards (pending/_autopay)
module AutopayHelper
  # "Pays itself with Sam's card · was due Dec 21 · waiting for 欣桃's notice"
  def autopaying_status(record, today)
    method = record.payment_method || record.category.autopay_payment_method
    from = record.category.paid_notice_from
    [ method ? t("pending.autopay.pays_with", method: paid_with(method)) : t("pending.autopay.pays"),
      t("pending.autopay.was_due", date: pending_day(record.due_on, today:)),
      from ? t("pending.autopay.waiting_for.#{from}") : t("pending.autopay.waiting_for_notice") ].join(" · ")
  end

  # "Paid automatically · 欣桃 confirmed it today", or "… on its due date" for a kind with no notice
  def autopaid_status(how, on, today)
    return t("pending.autopay.paid_on_due_date") if how == "due_date"

    t("pending.autopay.confirmed.#{how}", when: t(on >= today ? "pending.autopay.today" : "pending.autopay.yesterday"))
  end
end
