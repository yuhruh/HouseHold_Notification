# Once a day per household, after the owner's reminder hour (PRD §6): one summary of every failed
# delivery the owner hasn't been told about: in-app always, and by push / email when enabled
# unless that channel is what failed. The notice keeps which reminders it's about, so the inbox shows
# where each stands now (Not confirmed → Resent → ✓ Arrived), with its steps and Resend. Also pings the delivery-health heartbeat (DELIVERY_HEALTH_HEARTBEAT_URL): success when
# nothing failed since the last summary, /fail when something did. Enqueued after each reminder run.
class OwnerFailureSummaryJob < ApplicationJob
  queue_as :default

  def perform
    Household.includes(:owner).find_each { |household| summarize(household) }
  end

  private

  def summarize(household)
    owner = household.owner or return
    Time.use_zone(owner.time_zone) do
      now = Time.current
      today = now.to_date
      return if now.hour < owner.reminder_hour
      return if household.last_failure_summary_on && household.last_failure_summary_on >= today

      failed = ReminderDelivery.failed.where(household:, owner_notified_at: nil).includes(:user).order(:id).to_a
      Household.transaction do
        notify(household, owner, failed) if failed.any?
        ReminderDelivery.where(id: failed.map(&:id)).update_all(owner_notified_at: now)
        household.update_columns(last_failure_summary_on: today)
      end
      Heartbeat.ping(ENV["DELIVERY_HEALTH_HEARTBEAT_URL"], failed.any? ? "/fail" : "")
    end
  end

  def notify(household, owner, failed)
    I18n.with_locale(owner.locale.presence || I18n.default_locale) do
      lines = failed.map { |d| story = ReminderDelivery::Story.new(d); I18n.t("reminder_deliveries.summary.line", who: story.who, sentence: story.sentence) }
      title = I18n.t(failed.all?(&:web_push?) ? "reminder_deliveries.summary.title_push" : "reminder_deliveries.summary.title", household: household.name, count: failed.size)
      url = Rails.application.routes.url_helpers.household_reminder_deliveries_path(household)
      # The inbox words it live from reminder_delivery_ids; body is the words at this time (push / email, old notices)
      Notification.create!(household:, user: owner, kind: "delivery_failed", title:, body: lines.join("\n"), url:, reminder_delivery_ids: failed.map(&:id))
      pref = NotificationPreference.for(household.owner_membership)
      WebPushNotifier.notify(owner, title:, body: lines.join("\n"), url:) if pref.web_push && failed.none?(&:web_push?)
      return if failed.any?(&:email?) || owner.email_address.blank? || !pref.email

      OwnerSummaryMailer.with(household:, owner:, title:, lines:).summary.deliver_later
    end
  end
end
