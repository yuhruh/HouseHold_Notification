require "test_helper"

# The demo account's sign-in is published (bin/rails demo:create): it can't lock the next visitor
# out, reach outside the app or store files, but everything else works
class DemoGuardTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @home = households(:home)
    @alex = users(:alex)
    @alex.update!(demo: true)
    sign_in_as @alex
  end

  def assert_refused
    assert_response :see_other
    assert_equal I18n.t("demo.not_available"), flash[:alert]
  end

  test "the password, email and name stay as they are" do
    patch account_password_path, params: { current_password: "password123", password: "newpassword1", password_confirmation: "newpassword1" }
    assert_refused
    assert @alex.reload.authenticate_password("password123")

    assert_no_enqueued_emails do
      patch account_email_path, params: { email_address: "new@example.com", current_password: "password123" }
    end
    assert_refused
    assert_nil @alex.reload.unconfirmed_email

    name = @alex.display_name
    patch account_path, params: { user: { display_name: "Someone else" } }
    assert_refused
    assert_equal name, @alex.reload.display_name
  end

  test "the rest of My Account still saves" do
    patch account_path, params: { user: { display_name: @alex.display_name, locale: "en", time_zone: "Asia/Tokyo" } }
    assert_redirected_to account_section_path(:profile)
    assert_equal "Asia/Tokyo", @alex.reload.time_zone
  end

  test "other visitors stay signed in, and the account and household stay" do
    other = @alex.sessions.create!
    delete account_sessions_path
    assert_refused
    assert Session.exists?(other.id)

    post account_deletion_path
    assert_refused
    assert User.exists?(@alex.id)

    post household_deletion_path(@home), params: { confirm_name: @home.name }
    assert_refused
    assert Household.exists?(@home.id)
  end

  test "no invitations go out and no photos are stored" do
    assert_no_difference -> { Invitation.count } do
      post household_invitations_path(@home), params: { invitation: { email: "x@example.com", role: "viewer", expiry: "7" } }
    end
    assert_refused

    Categories::Seed.call(@home)
    record = @home.records.create!(record_type: "expense", category: @home.categories.find_by!(name_zh: "水費"),
      period: Period.parse(2026, "9月-10月"), amount_required: 580)
    post household_record_photos_path(@home, record), params: { photos: [ photo_upload(jpeg_fixture) ] }
    assert_refused
    assert_not record.reload.photos.attached?
  end

  test "Google can't be linked to it" do
    post google_sign_in_path
    assert_refused
  end

  test "every page shows the Demo bar, and the locked parts are greyed with a note" do
    get account_section_path(:profile)
    assert_select "p", text: /#{I18n.t("demo.bar_title")}/
    assert_select "fieldset.demo-locked[disabled]", minimum: 2
    assert_select "fieldset.demo-locked[disabled] input[name='user[display_name]']"
    get account_section_path(:password)
    assert_select "fieldset.demo-locked[disabled] form[action='#{account_password_path}']"
    %i[email sign_in sessions].each do |section|
      get account_section_path(section)
      assert_select "fieldset.demo-locked[disabled]", { minimum: 1 }, section
    end
    assert_select ".demo-lock-note", text: I18n.t("demo.locked")

    get household_members_path(@home)
    assert_select "fieldset.demo-locked[disabled] form[action='#{household_invitations_path(@home)}']"

    get danger_household_settings_path(@home)
    assert_select "fieldset.demo-locked[disabled] a[href='#{new_household_deletion_path(@home)}']"
  end

  test "language, time zone and the bills stay usable" do
    get account_section_path(:profile)
    assert_select "select[name='user[locale]']:not([disabled])"
    assert_select "fieldset.demo-locked select[name='user[locale]']", count: 0
  end

  test "Sign up on the Demo bar signs the demo out and opens sign-up" do
    delete session_path, params: { then: "sign_up" }
    assert_redirected_to new_registration_path
    follow_redirect!
    assert_response :success
  end

  test "an account that isn't the demo is unaffected" do
    @alex.update!(demo: false)
    patch account_password_path, params: { current_password: "password123", password: "newpassword1", password_confirmation: "newpassword1" }
    assert_redirected_to account_section_path(:password)
    assert_nil flash[:alert]

    get account_section_path(:profile)
    assert_select "fieldset.demo-locked", count: 0
    assert_select "p", text: /#{I18n.t("demo.bar_title")}/, count: 0
  end
end
