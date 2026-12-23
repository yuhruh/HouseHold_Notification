# What happened to one failed reminder, in the reader's words (PRD §6): the owner's "may not have arrived"
# notice shows it live, the summary's push / email and Reminder Delivery use its sentence.
#   label  — [:amber | :red | :grey | :green, text]: Not confirmed, Not sent, Resent · waiting, ✓ Arrived…
#   who    — "Sam · Android · Chrome · 21 Dec bills reminder"
#   steps  — [[:ok | :bad | :wait, text, when ("21 Dec 09:05", "by 22 Dec 09:05" or nil), detail or nil], …]: sent, what went wrong, the email
#            copy, the resend and its arrival
#   sentence — the reason in one line, for the summary's push / email and Reminder Delivery
class ReminderDelivery::Story
  attr_reader :delivery

  def initialize(delivery)
    @delivery = delivery
  end

  def push? = delivery.web_push?
  def member = delivery.user.display_name.presence || delivery.user.email_address

  def label
    case delivery.status
    when "failed" then reason == "no_receipt" ? [ :amber, t("label.not_confirmed") ] : [ :red, t("label.not_sent") ]
    when "pending", "awaiting_receipt" then [ :grey, t(push? ? "label.waiting" : "label.resending") ]
    when "sent" then [ :green, t(delivery.resent_at ? "label.arrived_after_resend" : (push? ? "label.arrived_late" : "label.sent")) ]
    else delivery.resolution == "sent_by_email" ? [ :green, t("label.sent_by_email") ] : [ :grey, t("label.nothing_left") ]
    end
  end

  def who
    channel = push? ? devices.presence || t("phone") : t("email")
    [ member, channel, t("reminder", date: day(delivery.run_on)) ].join(" · ")
  end

  def steps
    list = []
    case reason
    when "no_receipt"
      list << [ :ok, t("step.sent"), first_sent, nil ]
      list << [ :bad, t("step.not_confirmed"), (t("by", time: at(first_sent + Reminders::PushSender::TTL)) if first_sent), nil ]
    when "no_device" then list << [ :bad, t("step.no_device"), first_sent, nil ]
    when "refused" then list << [ :bad, t("step.refused", device: delivery.user.push_refused_device.presence || t("phone")), first_sent, nil ]
    when "rejected" then list << [ :bad, t("step.rejected"), first_sent, nil ]
    else list << [ :bad, t("step.email_error"), first_sent, delivery.error.presence ]
    end
    if push? && (copy = email_copy)
      list << (copy.sent? ? [ :ok, t("step.email_copy"), copy.sent_at || copy.dispatched_at, nil ] : [ :bad, t("step.email_copy_failed"), nil, nil ])
    end
    if delivery.resolution == "sent_by_email"
      list << [ :ok, t("step.sent_by_email"), delivery.resent_at, nil ]
    elsif delivery.resolution == "nothing_left"
      list << [ :ok, t("step.nothing_left"), nil, nil ]
    elsif delivery.resent_at
      list << [ resend_state, t("step.resent"), delivery.resent_at, nil ]
    end
    list << [ :ok, t(push? ? "step.arrived" : "step.email_sent"), arrived_at, nil ] if arrived_at
    list.map { |state, text, time, detail| [ state, text, time.is_a?(String) ? time : (at(time) if time), detail ] }
  end

  # The reason as one sentence: "the phone didn't confirm it within a day. The email copy was sent."
  def sentence
    text = case reason
    when "no_receipt" then t("sentence.no_receipt")
    when "no_device" then t("sentence.no_device")
    when "refused" then t("sentence.refused", device: delivery.user.push_refused_device.presence || t("phone"))
    when "rejected" then t("sentence.rejected")
    else t("sentence.email_error", error: delivery.error.presence || "–")
    end
    copy = email_copy if push?
    copy&.sent? ? "#{text} #{t('sentence.email_copy')}" : text
  end

  def resendable? = delivery.failed?
  def resend_available? = push? ? delivery.user.push_subscriptions.exists? : delivery.user.email_address.present?
  def resend_unavailable = t(push? ? "unavailable.push" : "unavailable.email", member:)

  private

  def t(key, **) = I18n.t("reminder_deliveries.story.#{key}", **)
  def day(date) = I18n.l(date, format: :notice_day)
  def at(time) = I18n.l(time, format: :short)

  # Older rows saved only the English text
  def reason
    return delivery.reason if delivery.reason.present?

    case delivery.error.to_s
    when I18n.t("reminders.push.no_receipt", locale: :en) then "no_receipt"
    when I18n.t("reminders.push.no_device", locale: :en) then "no_device"
    when /\Atried to turn them on in / then "refused"
    else push? ? "rejected" : "error"
    end
  end

  def attempts = @attempts ||= delivery.delivery_attempts.sort_by(&:id)
  def first_sent = attempts.first&.attempted_at || delivery.created_at

  def arrived_at
    return unless delivery.sent?

    push? ? attempts.filter_map(&:received_at).max : delivery.sent_at
  end

  def resend_state
    return :ok if delivery.sent?

    delivery.failed? ? :bad : :wait
  end

  def devices
    ids = attempts.filter_map(&:push_subscription_id).uniq
    labels = PushSubscription.where(id: ids).pluck(:device_label).compact_blank
    labels = attempts.filter_map { |a| a.error.to_s[/\A(.+?): /, 1] }.uniq if labels.empty?
    labels.uniq.join(", ")
  end

  # That day's email reminder to the same member, when there was one
  def email_copy
    return @email_copy if defined?(@email_copy)

    @email_copy = ReminderDelivery.find_by(household_id: delivery.household_id, user_id: delivery.user_id, run_on: delivery.run_on,
      addition: delivery.addition, channel: "email")
  end
end
