require "test_helper"

# Ledger settings: the overview (a tile per section, what it holds; a line each on a phone) and the menu on
# each section's page, in groups that each member can fold, kept on the account
class SettingsGroupsTest < ActionDispatch::IntegrationTest
  setup do
    @home = households(:home)
  end

  def sign_in_en(user) = sign_in_as(user.tap { it.update!(locale: "en") })

  def menu = "nav[aria-label='Ledger settings sections'].md\\:flex"

  test "every group starts open, in order, with Danger zone below a line" do
    sign_in_en users(:alex)
    get general_household_settings_path(@home)
    assert_response :success
    assert_equal [ "Ledger", "Bills", "Company accounts", "Data" ], css_select("#{menu} [data-testid=settings-group] span:first-child").map(&:text)
    assert_select "#{menu} button[aria-expanded=true]", 4
    assert_select "#{menu} #settings-items-bills-menu:not(.hidden) a", text: "Auto-pay"
    assert_select "#{menu} #settings-items-accounts-menu a", text: "Gas"
    assert_select "#{menu} hr + a", text: "Danger Zone"
  end

  test "a folded group stays folded on the next visit, for that member only" do
    alex = users(:alex)
    sign_in_en alex
    patch settings_group_path("bills", folded: 1)
    assert_response :no_content
    patch settings_group_path("data", folded: 1)
    patch settings_group_path("nonsense", folded: 1)
    assert_equal %w[bills data], alex.reload.settings_folded

    get general_household_settings_path(@home)
    assert_select "#{menu} #settings-group-bills-menu[aria-expanded=false]"
    assert_select "#{menu} #settings-items-bills-menu.hidden"
    assert_select "#{menu} #settings-group-bills-menu span", text: "5"
    assert_select "#{menu} #settings-group-ledger-menu[aria-expanded=true]"
    get household_settings_path(@home)
    assert_select "nav.md\\:hidden #settings-items-bills-list.hidden", 1, "the phone list folds the same way"

    patch settings_group_path("bills", folded: 0)
    assert_equal %w[data], alex.reload.settings_folded
    patch settings_group_path("data", folded: 1)
    assert_equal %w[data], alex.reload.settings_folded, "folding twice keeps one entry"
    assert_equal [], users(:google_only).reload.settings_folded
  end

  test "the group holding the page you're on shows open even when folded" do
    alex = users(:alex)
    alex.fold_settings_group!("bills", true)
    sign_in_en alex
    get household_autopays_path(@home)
    assert_select "#{menu} #settings-group-bills-menu[aria-expanded=true]"
    assert_select "#{menu} #settings-items-bills-menu:not(.hidden) a[aria-current=page]", text: "Auto-pay"
    assert_equal %w[bills], alex.reload.settings_folded, "the saved choice stays"
  end

  test "a viewer sees no group they can't open anything in" do
    sign_in_en users(:google_only)
    get general_household_settings_path(@home)
    assert_response :success
    assert_select "#{menu} #settings-group-accounts-menu", 0
    assert_select "#{menu} hr", 0
  end

  test "the overview: the ledger, then a tile per section saying what it holds, General first; one line each on a phone" do
    sign_in_en users(:alex)
    get household_settings_path(@home)
    assert_response :success
    assert_select "[data-testid=settings-hero]", /#{@home.name}.*TWD.*Owner/m
    assert_select "[data-testid=settings-tiles] [data-testid=settings-tile]:first-of-type[href=?]", general_household_settings_path(@home), text: /General.*TWD/m
    assert_select "[data-testid=settings-tile][data-item=members]", /\d+ (person|people)/
    assert_select "[data-testid=settings-tile][data-item=categories]", /\d+ categor/
    assert_select "[data-testid=settings-tile][data-item=water_account]", /Not linked/
    assert_select "[data-testid=settings-tile][data-item=danger]", /Delete this ledger/
    assert_select "nav.md\\:hidden #settings-items-ledger-list li:first-child a[href=?][data-testid=settings-row]", general_household_settings_path(@home), text: /General.*TWD/m
    assert_select "form[action=?]", household_settings_path(@home), 0, "the form is on General's page"
    assert_select "nav.md\\:flex", 0, "no menu on the overview"
    assert_select "div.container a", text: "‹ Back to Dashboard"
    assert_select "div.container.max-md\\:hidden", 0, "Back to Dashboard shows on a phone here"

    get general_household_settings_path(@home)
    assert_response :success
    assert_select "h1", /General/
    assert_select "div.container.max-md\\:hidden a", text: "‹ Back to Dashboard"
    assert_select "p.md\\:hidden a[href=?]", household_settings_path(@home), text: /Ledger Settings/
    assert_select "#{menu} a[aria-current=page]", text: "General"
    assert_select "#{menu} a[data-testid=settings-all][href=?]", household_settings_path(@home), text: "‹ All settings"

    patch household_settings_path(@home), params: { household: { name: "Our Place", default_currency: "TWD", reminder_lead_days: 5 } }
    assert_redirected_to general_household_settings_path(@home)
    patch household_settings_path(@home), params: { household: { name: "", default_currency: "TWD", reminder_lead_days: 5 } }
    assert_response :unprocessable_content
    assert_select "#{menu} a[aria-current=page]", text: "General"
  end

  test "a viewer's overview has only the tiles they can open" do
    sign_in_en users(:google_only)
    get household_settings_path(@home)
    assert_select "[data-testid=settings-hero]", /Viewer/
    assert_select "[data-testid=settings-tile][data-item=gas_account]", 0
    assert_select "[data-testid=settings-tile][data-item=danger]", 0
    assert_select "[data-testid=settings-tile][data-item=activity]"
  end

  test "other settings pages hide Back to Dashboard on a phone" do
    sign_in_en users(:alex)
    get activity_household_settings_path(@home)
    assert_select "div.container.max-md\\:hidden a", text: "‹ Back to Dashboard"
    assert_select "p.md\\:hidden a[href=?]", household_settings_path(@home)
  end

  test "hover: soft amber in light mode, page tint with gold words in dark; never the near-white dark heading" do
    sign_in_en users(:alex)
    hover = SettingsGroupsHelper::SETTINGS_HOVER
    get general_household_settings_path(@home)
    assert_select "#{menu} a[href=?][class~='hover:bg-amber-50'][class~='dark:hover:bg-mauve-200'][class~='dark:hover:text-amber-700']", household_members_path(@home)
    assert_select "#settings-group-bills-menu[class~='dark:hover:text-amber-700']"
    assert_select "[class~='dark:hover:bg-gray-800']", 0, "gray-800 turns near-white in dark mode"
    get household_settings_path(@home)
    assert_select "[data-testid=settings-tile][data-item=members][class~='hover:shadow-[3px_3px_0_var(--card-line)]']"
    assert_equal 3, hover.split.size
  end
end
