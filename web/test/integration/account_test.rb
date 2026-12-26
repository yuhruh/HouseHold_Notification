require "test_helper"

class AccountTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:alex) }

  test "profile, locale and time zone update" do
    patch account_path, params: { user: { display_name: "Alex H", locale: "en", time_zone: "Europe/London", reminder_hour: 9 } }
    assert_redirected_to account_section_path(:profile)
    user = users(:alex).reload
    assert_equal [ "Alex H", "en", "Europe/London", 9 ], [ user.display_name, user.locale, user.time_zone, user.reminder_hour ]
  end

  test "invalid input re-renders with inline errors" do
    patch account_path, params: { user: { time_zone: "Mars/Base" } }
    assert_response :unprocessable_content
    assert_select "ul.bg-red-50 li"
    assert_select "select#user_time_zone option[selected][value='Asia/Taipei']", 1, "the saved zone, not the rejected one"
  end

  test "time zone is read-only until the pencil, then a dropdown grouped by region" do
    get account_section_path(:profile)
    assert_select "[data-edit-toggle-target=view] input[readonly][value='Asia/Taipei']"
    assert_select "[data-edit-toggle-target=view] button[aria-label=?]", "更改時區"
    assert_select "[data-edit-toggle-target=edit][hidden] select#user_time_zone" do
      assert_select "optgroup[label=Asia] option[selected][value='Asia/Taipei']"
      assert_select "optgroup[label=Europe] option[value='Europe/London']"
      assert_select "optgroup[label=其他] option[value=UTC]"
    end
    assert_select "datalist", 0
  end

  test "email change needs the current password, notifies the old address and switches only after confirmation" do
    patch account_email_path, params: { email_address: "new@example.com", current_password: "wrong" }
    assert_nil users(:alex).reload.unconfirmed_email

    assert_enqueued_emails(2) do
      patch account_email_path, params: { email_address: "new@example.com", current_password: "password123" }
    end
    user = users(:alex).reload
    assert_equal "alex@example.com", user.email_address
    assert_equal "new@example.com", user.unconfirmed_email
    assert_enqueued_email_with AuthMailer, :email_change_notice, params: { user:, locale: "zh-TW", old_email: "alex@example.com" }

    get email_confirmation_path(user.generate_token_for(:email_confirmation))
    assert_equal "new@example.com", user.reload.email_address
  end

  test "a Google-only user's email change needs re-auth" do
    sign_out
    sign_in_as users(:google_only)
    patch account_email_path, params: { email_address: "new@example.com" }
    assert_redirected_to reauthentication_path
  end

  test "password change needs the current password and signs out other sessions" do
    other = users(:alex).sessions.create!
    patch account_password_path, params: { current_password: "wrong", password: "newpassword1", password_confirmation: "newpassword1" }
    assert Session.exists?(other.id)

    patch account_password_path, params: { current_password: "password123", password: "newpassword1", password_confirmation: "newpassword1" }
    assert_redirected_to account_section_path(:password)
    assert_not Session.exists?(other.id)
    assert users(:alex).reload.authenticate_password("newpassword1")
  end

  test "a 6th password change attempt within 10 minutes is rate-limited, even with the right password" do
    other = users(:alex).sessions.create!
    5.times { patch account_password_path, params: { current_password: "wrong", password: "newpassword1", password_confirmation: "newpassword1" } }

    patch account_password_path, params: { current_password: "password123", password: "newpassword1", password_confirmation: "newpassword1" }
    assert_redirected_to account_section_path(:password)
    assert_equal I18n.t("auth.rate_limited"), flash[:alert]
    assert Session.exists?(other.id)
    assert users(:alex).reload.authenticate_password("password123")
  end

  test "sign out other sessions keeps this one" do
    other = users(:alex).sessions.create!
    delete account_sessions_path
    assert_not Session.exists?(other.id)
    get account_path
    assert_response :success
  end

  test "signed-in devices: the overview says how many, their page lists them" do
    get account_path
    assert_select "[data-testid=settings-tile][data-item=sessions]", /1 台裝置/
    get account_section_path(:sessions)
    assert_select "#sessions li", 1
    assert_select "form[action=?]", account_sessions_path
  end

  test "Google can't be disconnected when it's the last sign-in method" do
    sign_out
    sign_in_as users(:google_only)
    reauthenticate!
    delete account_google_identity_path
    assert users(:google_only).reload.google_identity
  end

  test "Google can be disconnected after re-auth when a password exists" do
    users(:alex).identities.create!(provider: "google_oauth2", uid: "alex-g")
    delete account_google_identity_path
    assert_redirected_to reauthentication_path
    reauthenticate!
    delete account_google_identity_path
    assert_nil users(:alex).reload.google_identity
  end

  test "the overview: you in a card, then a tile per section saying what it holds; each opens its own page with the menu" do
    users(:alex).update!(locale: "en")
    get account_path
    assert_response :success
    assert_select "[data-testid=settings-hero]", /alex@example.com/
    assert_equal %w[profile theme email password sign_in sessions ledgers notifications devices danger],
      css_select("[data-testid=settings-tiles] [data-testid=settings-tile]").map { it["data-item"] }
    assert_select "[data-testid=settings-tile][data-item=profile]", /reminders \d\d:00/
    assert_select "[data-testid=settings-tile][data-item=email]", /alex@example.com/
    assert_select "[data-testid=settings-tile][data-item=danger][href=?]", account_deletion_path
    assert_select "nav.md\\:hidden [data-testid=settings-row]", 9

    AccountsController::SECTIONS.each do |section|
      get account_section_path(section)
      assert_response :success
      assert_select "nav.md\\:flex a[aria-current=page][href=?]", account_section_path(section)
      assert_select "nav.md\\:flex a[data-testid=settings-all][href=?]", account_path
      assert_select "p.md\\:hidden a[href=?]", account_path, text: "‹ My Account"
    end
    get "/account/nonsense"
    assert_response :not_found
  end

  test "the notifications page's lock-screen switch comes back to it" do
    patch account_path, params: { section: "notifications", user: { push_show_amounts: "0" } }
    assert_redirected_to account_section_path(:notifications)
    assert_not users(:alex).reload.push_show_amounts
  end
end
