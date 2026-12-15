# Capybara 3.40 clears the browser's storage between system tests with the DevTools command
# Storage.clearDataForOrigin and origin "*". Chrome 158 and later refuse "*" ("* is not a valid URL"),
# so every system test errored in teardown. The command is skipped; Capybara still resets the session,
# and each test signs in again, so nothing carries over.
#
# Capybara fixed it on master (teamcapybara/capybara#2868, Dec 2 2026) after 3.40.0. The skip applies
# only to 3.40.0: on a newer Capybara it stays off and asks for this file to be deleted.
require "capybara/selenium/driver"
require "capybara/selenium/driver_specializations/chrome_driver"

module ChromeStorageReset
  def execute_cdp(command, **params)
    return if command == "Storage.clearDataForOrigin" && params[:origin] == "*"
    super
  end
end

if Capybara::VERSION == "3.40.0"
  Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeStorageReset)
else
  warn "Capybara #{Capybara::VERSION} clears Chrome's storage itself: delete #{__FILE__} and its require in test/test_helper.rb"
end
