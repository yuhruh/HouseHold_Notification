# The sections of Ledger Settings and My Account, in their groups, for shared/_settings_shell: each item is
# [key, icon, name, path, summary]. A summary is a Proc saying what the section holds, run only on the
# overview (so a section's own page makes no extra queries). Owner-only sections are left out for
# everyone else, as on their pages
module SettingsSectionsHelper
  def ledger_settings_groups(household)
    owner = policy(household).manage?
    writer = policy(household).write?
    s = ->(key, **opts) { t("household_settings.summary.#{key}", **opts) }
    [
      [ "ledger", t("household_settings.layout.groups.ledger"), [
        [ :general, "settings.png", t("household_settings.layout.general"), general_household_settings_path(household),
          -> { t("household_settings.layout.general_summary", name: household.name, currency: household.default_currency, count: household.reminder_lead_days) } ],
        [ :members, "members.png", t("households.show.members"), household_members_path(household),
          -> { s.(:members, count: household.memberships.count) } ] ] ],
      [ "bills", t("household_settings.layout.groups.bills"), [
        [ :recurring_templates, "recurring.png", t("households.show.templates"), household_recurring_templates_path(household),
          -> { s.(:recurring, count: household.recurring_templates.count) } ],
        [ :autopay, "paid.png", t("autopays.index.title"), household_autopays_path(household),
          -> { s.(:autopay, count: household.categories.active.where(autopay: true).count) } ],
        [ :categories, "categories.png", t("households.show.categories"), household_categories_path(household),
          -> { s.(:categories, count: household.categories.active.count) } ],
        [ :payment_methods, "payment.png", t("households.show.payment_methods"), household_payment_methods_path(household), nil ],
        ([ :reminder_deliveries, "reminder_delivery.png", t("reminder_deliveries.index.title"), household_reminder_deliveries_path(household), nil ] if owner) ].compact ],
      [ "accounts", t("household_settings.layout.groups.accounts"), [
        ([ :gas_account, "gas_account.png", t("household_settings.layout.gas"), household_gas_account_path(household), -> { utility_summary(household.gas_account) } ] if owner),
        ([ :electricity_account, "electricity.png", t("household_settings.layout.electricity"), household_electricity_account_path(household), -> { utility_summary(household.electricity_account) } ] if writer),
        ([ :water_account, "water.png", t("household_settings.layout.water"), household_water_account_path(household), -> { utility_summary(household.water_account) } ] if writer) ].compact ],
      [ "data", t("household_settings.layout.groups.data"), [
        ([ :backup, "google_connect.png", t("household_settings.drive_backup.title"), backup_household_settings_path(household), -> { backup_summary(household.drive_backup) } ] if owner && DriveBackup.available?),
        [ :activity, "details.png", t("household_settings.show.activity"), activity_household_settings_path(household),
          -> { (at = SecurityEvent.where(household_id: household.id).maximum(:created_at)) && s.(:activity_last, time: time_ago_in_words(at)) } ] ].compact ]
    ].reject { |_, _, items| items.empty? }
  end

  def ledger_settings_danger(household)
    return unless policy(household).manage?
    [ :danger, "delete.png", t("accounts.show.danger_zone"), danger_household_settings_path(household), -> { t("household_settings.summary.danger") } ]
  end

  def account_settings_groups(user)
    s = ->(key, **opts) { t("accounts.summary.#{key}", **opts) }
    a = ->(key) { t("accounts.show.#{key}") }
    path = ->(section) { account_section_path(section) }
    [
      [ "you", t("accounts.groups.you"), [
        [ :profile, "account.png", a.(:profile), path.(:profile),
          -> { s.(:profile, name: user.display_name.presence || s.(:no_name), language: account_language(user), time: format("%02d:00", user.reminder_hour)) } ],
        [ :theme, "theme.png", a.(:theme), path.(:theme),
          -> { s.(:theme, theme: t("layouts.header.themes.#{current_theme}"), palette: t("supply_palettes.switch.#{supply_palette}")) } ] ] ],
      [ "security", t("accounts.groups.security"), [
        [ :email, "email.png", a.(:email), path.(:email), -> { user.email_address } ],
        [ :password, "password.png", a.(:password), path.(:password), -> { s.(user.password_set? ? :password_set : :password_none) } ],
        [ :sign_in, "sign_in_method.png", a.(:sign_in_methods), path.(:sign_in),
          -> { [ (s.(:method_google) if user.google_identity), (s.(:method_password) if user.password_set?) ].compact.join(" · ") } ],
        [ :sessions, "signed_in_devices.png", a.(:sessions), path.(:sessions), -> { s.(:sessions, count: user.sessions.active.count) } ] ] ],
      [ "alerts", t("accounts.groups.alerts"), [
        [ :ledgers, "ledger.png", a.(:households), path.(:ledgers), -> { s.(:ledgers, names: user.households.order(:name).pluck(:name).join(" · ")) } ],
        [ :notifications, "notification.png", a.(:notifications), path.(:notifications), -> { s.(:notifications, time: format("%02d:00", user.reminder_hour)) } ],
        [ :devices, "devices.png", a.(:devices), path.(:devices), -> { s.(:devices, count: user.push_subscriptions.count) } ] ] ]
    ]
  end

  def account_settings_danger
    [ :danger, "delete.png", t("accounts.show.danger_zone"), account_deletion_path, -> { t("accounts.summary.danger") } ]
  end

  private
    def utility_summary(account)
      return t("household_settings.summary.not_linked") unless account&.enabled?
      return t("household_settings.summary.linked") unless account.last_bill_on
      t("household_settings.summary.linked_bill", date: l(account.last_bill_on, format: :short))
    end

    def backup_summary(backup)
      return t("household_settings.summary.backup_off") unless backup
      return t("household_settings.summary.backup_connected") unless backup.last_backup_at
      t("household_settings.summary.backup_last", time: time_ago_in_words(backup.last_backup_at))
    end

    def account_language(user)
      { "zh-TW" => "繁體中文", "en" => "English" }.fetch(user.locale.to_s) { t("accounts.show.locale_auto") }
    end
end
