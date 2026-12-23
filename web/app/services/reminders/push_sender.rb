module Reminders
  # Sends a Web Push digest to every device of the member (PRD §6). Each device gets a
  # delivery_attempts row: accepted (201, waiting for the device's receipt), rejected (404/410:
  # the subscription is deleted) or error. Any accepted → awaiting_receipt; none → failed.
  class PushSender
    TTL = Push::Device::TTL

    def self.call(delivery) = new(delivery).call

    def initialize(delivery)
      @delivery = delivery
      @user = delivery.user
    end

    def call
      subscriptions = @user.push_subscriptions.to_a
      return fail!(no_device_reason, @user.push_refused_at ? "refused" : "no_device") if subscriptions.empty?

      payload = Reminders::PushPayload.for(@delivery)
      accepted = subscriptions.count { |subscription| send_to(subscription, payload) }
      if accepted.positive?
        # dispatched_at is this send's time (a resend too): the 24h wait for the phone's receipt counts from it
        @delivery.update!(status: "awaiting_receipt", dispatched_at: Time.current, attempts: @delivery.attempts + 1, error: nil)
      else
        fail!(@delivery.delivery_attempts.order(:id).last&.error || "rejected by every device", "rejected")
      end
    end

    private

    def send_to(subscription, payload) = Push::Device.deliver(subscription, payload, attempts: @delivery.delivery_attempts)

    # "no device has notifications enabled", or, when they tried and the server turned it down, that it
    # wasn't their settings
    def no_device_reason
      return I18n.t("reminders.push.no_device", locale: :en) unless @user.push_refused_at

      I18n.t("reminders.push.refused", locale: :en, device: @user.push_refused_device,
        date: I18n.l(@user.push_refused_at.in_time_zone(@user.time_zone.presence || "Asia/Taipei").to_date, format: "%b %-d", locale: :en))
    end

    def fail!(error, reason)
      @delivery.update!(status: "failed", failed_at: Time.current, error:, reason:, owner_notified_at: nil,
        dispatched_at: @delivery.dispatched_at || Time.current, attempts: @delivery.attempts + 1)
    end
  end
end
