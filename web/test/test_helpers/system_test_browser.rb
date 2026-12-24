# Rails names a Selenium driver :selenium whatever its screen size, and Capybara keeps one browser per
# driver name, so every system test class shared the first class's window: a 1400×900 test could run
# at phone width, where Edit and Restock open as pages, not dialogs, and fail depending on test order.
# Each browser and screen size gets its own driver name, so each class gets the size it asks for.
#
# Chrome also runs with reduced motion: a menu that scrolls itself into view does so at once, not
# smoothly, so a tap right after opening lands where the button is (dropdown_controller#reveal)
module SystemTestBrowser
  def driven_by(driver, using: :chrome, screen_size: [ 1400, 1400 ], options: {}, &capabilities)
    self.system_screen_size = screen_size
    options = { name: :"#{driver}_#{using}_#{screen_size.join("x")}" }.merge(options)
    chrome = using.to_s.include?("chrome")
    super(driver, using:, screen_size:, options:) do |browser_options|
      browser_options.add_argument("--force-prefers-reduced-motion") if chrome
      capabilities&.call(browser_options)
    end
  end
end

ActionDispatch::SystemTestCase.singleton_class.prepend(SystemTestBrowser)

# A test that resizes the window or emulates a phone (to check a narrow width) leaves it so for the
# next test in the same browser: each test starts at its class's own size, with no emulation
ActionDispatch::SystemTestCase.class_eval do
  class_attribute :system_screen_size

  setup do
    browser = page.driver.try(:browser)
    if system_screen_size && browser.respond_to?(:manage)
      browser.execute_cdp("Emulation.clearDeviceMetricsOverride") if browser.respond_to?(:execute_cdp)
      browser.manage.window.resize_to(*system_screen_size)
    end
  end
end
