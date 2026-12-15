# Capybara 3.40 clears the browser's storage between system tests with the DevTools command
# Storage.clearDataForOrigin and origin "*". Chrome 158 and later refuse "*" ("* is not a valid URL"),
# so every system test errored in teardown. The command is skipped; Capybara still resets the session,
# and each test signs in again, so nothing carries over. Remove when a Capybara release stops sending it.
require "capybara/selenium/driver"
require "capybara/selenium/driver_specializations/chrome_driver"

module ChromeStorageReset
  def execute_cdp(command, **params)
    return if command == "Storage.clearDataForOrigin" && params[:origin] == "*"
    super
  end
end

Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeStorageReset)
